"""Exercise the clipboard and volume changes without touching the live session."""
import fcntl
import io
import json
import os
from pathlib import Path
import re
import runpy
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]


class WallpaperTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        with patch.dict(os.environ, XDG_STATE_HOME=tmp.name):
            self.wp = runpy.run_path(str(ROOT / "bin/sencium-wallpaper"))["cmd_share"].__globals__
        self.wp.update(PRIVATE=self.root / "Private", DYNAMIC=self.root / "Dynamic")
        self.calls = []
        self.wp["plasma"] = self.calls.append
        self.wp["STATE"].mkdir()
        self.wp["AUDIO_FILE"].write_text(json.dumps({"muted": False, "volume": 65}))

    def test_clipboard(self):
        folder = self.wp["PRIVATE"]
        folder.mkdir()
        image = folder / "a #b.jpg"
        image.touch()
        with patch("subprocess.run") as copy, patch("sys.stdout", io.StringIO()):
            self.wp["cmd_share"]([str(image)])
            self.assertEqual(copy.call_args.args[0], ["wl-copy", "--type", "text/uri-list"])
            self.assertEqual(copy.call_args.kwargs["input"], image.as_uri() + "\r\n")
            index = self.wp["STATE"] / "workshop-installed.json"
            index.write_text(json.dumps({"123": {"path": str(image)}}))
            for item in (str(image), "123"):
                self.wp["cmd_share"]([item])
                self.assertEqual(copy.call_args.kwargs["input"],
                                 "https://steamcommunity.com/sharedfiles/filedetails/?id=123")
            with self.assertRaises(SystemExit):
                self.wp["cmd_share"]([str(index)])
            self.assertEqual(copy.call_count, 3)

    def test_fade(self):
        with patch("time.sleep"):
            self.wp["transition"]({0: "next.mp4", 1: "next.mp4"}, self.wp["VIDEO_PLUGIN"], [(0, "old.mp4")])
        change = next(i for i, script in enumerate(self.calls) if "var settings =" in script)
        initial = json.loads(self.calls[change].split("var settings = ")[1].split(";")[0])
        self.assertEqual(initial["0"]["Volume"], 0)
        self.assertEqual(initial["1"]["MuteMode"], 5)
        def levels(scripts):
            return [float(re.search(r'\? ([0-9.]+) :', s)[1]) for s in scripts]
        down, up = levels(self.calls[:change]), levels(self.calls[change+1:-1])
        self.assertEqual(down, sorted(down, reverse=True))
        self.assertEqual(up, sorted(up))
        self.assertEqual((down[-1], up[-1]), (0, 0.65))
        self.assertIn('writeConfig("Volume", 0.65)', self.calls[-1])

    def test_auto_mute_does_not_change_preferences(self):
        audio = self.wp["audio_settings"]()
        with self.wp["audio_flag"]("hidden") as hidden:
            fcntl.flock(hidden, fcntl.LOCK_SH)
            self.wp["transition"]({0: "next.mp4"}, self.wp["VIDEO_PLUGIN"], [(0, "old.mp4")])
            self.assertEqual(len(self.calls), 1)
            self.assertIn('"MuteMode": 5', self.calls[-1])
        self.wp["update_audio"](audio)
        self.assertIn("i === 0 ? 4", self.calls[-1])
        self.assertEqual(self.wp["audio_settings"](), audio)
        self.wp["update_audio"](dict(audio, muted=True))
        self.assertIn("i === 0 ? 5", self.calls[-1])
