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

    @staticmethod
    def record(number, duration, shift, words=("one", "two", "three", "four", "five")):
        text = "\n".join(f"[00:{10 + shift + 4 * i:02d}.00]{word}" for i, word in enumerate(words))
        return {"id": number, "trackName": "Example", "duration": duration, "syncedLyrics": text}

    def first_line(self, exact, hits):
        lookup = lyrics["lookup"]
        with patch.dict(lookup.__globals__, get=lambda path, params: exact if path == "get" else hits):
            return lookup("Artist", "Example", "", 280)["lines"][0][0]

    def test_timing_copied_from_another_cut(self):
        copied = self.record(1, 280, 0)
        short = [self.record(n, 265, 0) for n in (2, 3, 4)]
        right = [self.record(n, 280, 14) for n in (5, 6)]
        self.assertEqual(self.first_line(copied, [copied, *short, *right]), 24)

    def test_exact_match_stays_without_better_evidence(self):
        exact = self.record(1, 280, 0)
        self.assertEqual(self.first_line(exact, []), 10)
        self.assertEqual(self.first_line(exact, [exact, self.record(2, 280, 14)]), 10)
        other_text = [self.record(n, 280, 14, ("eins", "zwei", "drei", "vier", "acht")) for n in (2, 3, 4)]
        self.assertEqual(self.first_line(exact, [exact, self.record(5, 265, 0), *other_text]), 10)

    def test_learned_times_travel_without_the_text(self):
        lines = [[5, "first line here"], [9, "second one"], [12, ""]]
        # A remix: the second line first, then the first one, then the second again
        learned = [[1.0, "<00:01.00>second <00:01.50>one<00:02.00>"], [3.0, "<00:03.00>first <00:03.40>line <00:04.00>here<00:04.60>"],
                   [6.0, "second one"]]
        packed = lyrics["pack"](7, lines, learned)
        self.assertEqual(packed["lines"], [[1, 1.0, 1.5, 2.0], [0, 3.0, 3.4, 4.0, 4.6], [1, 6.0]])
        self.assertNotIn("second", str(packed))
        self.assertEqual(lyrics["unpack"](packed, lines), learned)
        self.assertIsNone(lyrics["unpack"](packed, [[5, "other text"], *lines[1:]]))

    def test_original_of_a_version(self):
        for title in ("Fine (slowed + reverb)", "Fine - Slowed", "Fine sped up", "Fine - Nightcore Version", "Fine (Someone Remix)",
                      "Fine - Distorted + Best Part Looped"):
            self.assertEqual(lyrics["original_title"](title), "Fine")
        for title in ("Slow Dancing in the Dark", "Speed of Sound", "Remix to Ignition"):
            self.assertEqual(lyrics["original_title"](title), title)

    def test_slowed_version_follows_from_the_length(self):
        original = self.record(1, 200, 0)
        with patch.dict(lyrics["variant"].__globals__, get=lambda path, params: [original]):
            result = lyrics["variant"]("Artist", "Example (slowed + reverb)", 250)
            self.assertEqual((result["synced"], result["speed"], result["lines"][0][0]), (True, 0.8, 12.5))
            remix = lyrics["variant"]("Artist", "Example (Remix)", 250)
            self.assertEqual((remix["synced"], remix["draft"]), (False, True))
