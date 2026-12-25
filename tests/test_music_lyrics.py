import runpy
from pathlib import Path
import unittest
from unittest.mock import patch


lyrics = runpy.run_path(str(Path(__file__).resolve().parents[1] / "bin/sencium-lyrics"))


class LyricsTests(unittest.TestCase):
    def test_search_ignores_different_recordings(self):
        wrong_length = {"trackName": "Example", "duration": 300, "syncedLyrics": "[00:01]wrong"}
        wrong_title = dict(wrong_length, trackName="Example Part II", duration=190)
        lookup = lyrics["lookup"]
        with patch.dict(lookup.__globals__, get=lambda path, params:
                        wrong_length if path == "get" else [wrong_length, wrong_title]):
            self.assertIsNone(lookup("Artist", "Example", "", 190))

    def test_remaster_and_punctuation(self):
        self.assertTrue(lyrics["compatible"]({"trackName": "It's You", "duration": 123},
                                              "It’s You - Remastered 2019", 124))
