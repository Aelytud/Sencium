"""Exercise wallpaper audio with generated local files and a simulated Plasma desktop."""
import io
import json
import os
from pathlib import Path
import runpy
import subprocess
import tempfile
import unittest
from unittest.mock import patch

BIN = Path(__file__).resolve().parents[1] / "bin"


class WallpaperAudioTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        base = Path(tmp.name)
        env = patch.dict(os.environ, {key: str(base / key) for key in
                         ("XDG_CONFIG_HOME", "XDG_STATE_HOME", "XDG_CACHE_HOME")})
        env.start()
        self.addCleanup(env.stop)
        self.wp = runpy.run_path(str(BIN / "sencium-wallpaper"))["cmd_audio"].__globals__
        self.ws = runpy.run_path(str(BIN / "sencium-workshop"))["import_item_dir"].__globals__
        self.ws.update(DYNAMIC=base / "Dynamic", PRIVATE=base / "Private",
                       MANIFEST_FILE=base / "manifest.json", emit=lambda event: None)
        self.source = base / "source"
        self.source.mkdir()

    def generate(self, extension="mp4", silent=False):
        codec = "mpeg4" if extension == "avi" else "libx264"
        audio = ["-an"] if silent else ["-f", "lavfi", "-i", "sine=frequency=440", "-c:a", "aac"]
        subprocess.run(["ffmpeg", "-v", "error", "-f", "lavfi", "-i", "testsrc2=s=160x90:r=24",
                        *audio, "-t", "6", "-c:v", codec, str(self.source / ("clip." + extension))],
                       check=True)

    def test_desktop_and_preview(self):
        calls = []
        self.wp["plasma"] = calls.append
        self.assertTrue(self.wp["audio_settings"]()["muted"])
        with patch("sys.stdout", io.StringIO()), patch("sys.stdin", io.StringIO("preview\nlouder\n")):
            self.wp["cmd_audio"](["unmute"])
            self.wp["cmd_audio"](["session"])
        self.assertIn("i === 0 ? 5", calls[-2])
        self.assertIn("i === 0 ? 4", calls[-1])
        self.wp["apply"]({2: "v.mp4", 0: "v.mp4"}, self.wp["VIDEO_PLUGIN"])
        settings = json.loads(calls[-1].split("var settings = ")[1].split(";")[0])
        self.assertEqual(settings["0"]["Volume"], 0.30)
        self.assertEqual(settings["0"]["MuteMode"], 4)
        self.assertEqual(settings["2"]["MuteMode"], 5)

    def video_hash(self, path):
        return subprocess.check_output(["ffmpeg", "-v", "error", "-i", str(path), "-map", "0:v",
                                        "-c", "copy", "-f", "hash", "-"])

    def check_imports(self, loop):
        for strip in (False, True):
            wid = str(100 + int(loop) * 2 + int(strip))
            path, *_ = self.ws["import_item_dir"](wid, self.source, make_loop=loop, strip_audio=strip)
            _, has_audio, seconds = self.ws["probe_video"](path)
            self.assertEqual(has_audio, not strip)
            self.assertAlmostEqual(seconds, 4.5 if loop else 6, delta=0.1)
            self.assertEqual(self.wp["video_info"](path)[1], has_audio)
            if strip:
                before = self.video_hash(path)
                self.ws["restore_audio"](wid, self.source)
                self.assertTrue(self.ws["installed_has_audio"](path))
                self.assertTrue(self.wp["video_info"](path)[1])
                self.assertEqual(before, self.video_hash(path))

    def test_copy_and_loop(self):
        self.generate()
        self.check_imports(False)
        self.check_imports(True)

    def test_transcode(self):
        self.generate("avi")
        self.check_imports(False)

    def test_silent_source(self):
        self.generate(silent=True)
        path, *_ = self.ws["import_item_dir"]("20", self.source, make_loop=True)
        before = path.read_bytes()
        with self.assertRaisesRegex(RuntimeError, "no audio"):
            self.ws["restore_audio"]("20", self.source)
        self.assertEqual(before, path.read_bytes())


if __name__ == "__main__":
    unittest.main()
