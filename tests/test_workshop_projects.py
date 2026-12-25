"""Exercise Workshop projects without Steam, a network connection or a live desktop."""
import io
import json
import os
from pathlib import Path
import runpy
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

BIN = Path(__file__).resolve().parents[1] / "bin"


class WorkshopTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        root = Path(temp.name)
        env = patch.dict(os.environ, {k: str(root / k) for k in
                         ("XDG_CONFIG_HOME", "XDG_CACHE_HOME", "XDG_STATE_HOME")})
        env.start()
        self.addCleanup(env.stop)
        self.ws = runpy.run_path(str(BIN / "sencium-workshop"))["cmd_move"].__globals__
        self.wp = runpy.run_path(str(BIN / "sencium-wallpaper"))["cmd_list"].__globals__
        self.events = []
        self.ws.update(REPO=root, MANIFEST_FILE=root / "manifest.json", emit=self.events.append,
                       STEAM_WORKSHOP_DIRS=[])
        for mod in (self.ws, self.wp):
            mod.update(DYNAMIC=root / "wallpapers/Dynamic", PRIVATE=root / "wallpapers/Private")
        self.source = root / "source"
        self.source.mkdir()

    def project(self, kind, file):
        (self.source / "project.json").write_text(json.dumps(dict(type=kind, file=file, title="Test")))
        (self.source / "texture.png").write_bytes(b"fixture")
        (self.source / "animation.mp4").write_bytes(b"fixture")

    def test_project_lifecycle(self):
        for wid, kind, file in (("101", "Web", "index.html"), ("102", "Scene", "scene.pkg")):
            self.project(kind, "scene.json" if kind == "Scene" else file)
            (self.source / file).write_bytes(b"fixture")
            path, *_ = self.ws["import_item_dir"](wid, self.source)
            self.assertEqual(path.name, "project.json")
            self.assertEqual(self.wp["plugin_for"](path), self.wp["engine"].PLUGIN)
            settings = self.wp["wallpaper_settings"](path)
            self.assertTrue(settings["MouseInput"])
            self.assertTrue(settings["WallpaperSource"].endswith(file + "+" + kind.lower()))
            self.ws["cmd_move"](SimpleNamespace(id=wid, to="private"))
            dest = Path(self.events[-1]["path"])
            self.assertTrue((dest.parent / "texture.png").is_file())
            self.assertFalse(path.parent.exists())
            self.ws["cmd_installed"](None)
            self.assertEqual(self.events[-1]["items"][0]["wp_type"], kind)
            self.wp["screens"] = lambda: []
            with patch("sys.stdout", io.StringIO()) as output:
                self.wp["cmd_list"](["--private"])
                walls = json.loads(output.getvalue())["walls"]
            self.assertEqual([w["kind"] for w in walls], ["interactive"])
            self.ws["cmd_delete"](SimpleNamespace(id=wid))
            self.assertFalse(dest.parent.exists())
            self.assertTrue(self.source.is_dir())

    def test_invalid_project(self):
        self.project("web", "../outside.html")
        (self.source.parent / "outside.html").touch()
        with self.assertRaises(ValueError):
            self.ws["import_item_dir"]("101", self.source)
        self.project("application", "app.exe")
        with self.assertRaises(RuntimeError):
            self.ws["import_item_dir"]("101", self.source)

    def test_download_does_not_apply(self):
        self.project("Web", "index.html")
        (self.source / "index.html").write_text("sample")
        self.ws["find_local_steam_item"] = lambda wid: self.source
        args = SimpleNamespace(id="101", dest="dynamic", title="", rating="", loop=0,
                               restore_audio=False, preview_url="", author="", resolution="")
        with patch("subprocess.run") as run:
            self.ws["cmd_download"](args)
            run.assert_not_called()
        self.assertEqual(self.events[-1]["event"], "done")
        self.assertTrue(Path(self.events[-1]["path"]).is_file())
        self.assertNotIn("applied", self.events[-1])

    def test_replaced_video_gets_a_new_poster(self):
        clip = self.source / "clip #1.mp4"
        clip.write_bytes(b"first")
        def poster(cmd, **kwargs):
            Path(cmd[-1]).write_bytes(b"poster")
        with patch("subprocess.run", side_effect=poster) as run:
            original = self.ws["ensure_local_thumb"](clip)
            self.assertEqual(original, self.ws["ensure_local_thumb"](clip))
            clip.write_bytes(b"second")
            self.assertNotEqual(original, self.ws["ensure_local_thumb"](clip))
            self.assertEqual(run.call_count, 2)

    def test_delete_checks_live_screens_after_switch(self):
        folder = self.ws["DYNAMIC"]
        folder.mkdir(parents=True)
        old, new = folder / "old.jpg", folder / "new.jpg"
        old.touch()
        new.touch()
        self.wp.update(REPO=folder.parents[1], screens=lambda: [(0, str(new)), (1, str(old))])
        with patch("sys.stdout", io.StringIO()) as output, self.assertRaises(SystemExit):
            self.wp["cmd_delete"]([str(old)])
        self.assertIn("screen 2", json.loads(output.getvalue())["error"])
        self.assertTrue(old.exists())
        self.wp["screens"] = lambda: [(0, str(new)), (1, str(new))]
        with patch("sys.stdout", io.StringIO()):
            self.wp["cmd_delete"]([str(old)])
        self.assertFalse(old.exists())
        self.assertTrue(new.exists())

    def test_private_filters(self):
        self.ws["cmd_status"] = lambda args: None
        self.ws["cmd_config"](SimpleNamespace(steam_user=None, api_key=None, auto_private=None,
            strip_audio=None, private_filters_json='{"sort":"toprated","types":["Scene"]}'))
        cfg = self.ws["load_config"]()
        self.assertEqual(cfg["private_filters"]["sort"], "toprated")
        self.assertEqual(cfg["private_filters"]["types"], ["Scene"])
        self.assertEqual(cfg["filters"]["sort"], "mix")
        self.assertEqual(cfg["filters"]["types"], ["Video"])

    def test_slider_and_preview(self):
        calls = []
        self.wp["plasma"] = calls.append
        with patch("sys.stdout", io.StringIO()):
            self.wp["cmd_audio"](["45"])
            self.assertFalse(self.wp["audio_settings"]()["muted"])
            self.assertIn('writeConfig("PauseMode", i === 0 ? 3', calls[-1])
            self.wp["cmd_audio"](["0"])
            with patch("sys.stdin", io.StringIO("preview\nstop\n")):
                self.wp["cmd_audio"](["session"])
            self.assertEqual(self.wp["audio_settings"](), {"volume": 0, "muted": True})


if __name__ == "__main__":
    unittest.main()
