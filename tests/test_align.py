import importlib.machinery
import importlib.util
from pathlib import Path
import unittest
from unittest.mock import patch

loader = importlib.machinery.SourceFileLoader("sencium_align", str(Path(__file__).resolve().parents[1] / "bin/sencium-align"))
align = importlib.util.module_from_spec(importlib.util.spec_from_loader("sencium_align", loader))
loader.exec_module(align)


def sung(*words):
    return [[word, start, start + 0.3, 0.9] for word, start in words]


class AlignTests(unittest.TestCase):
    def test_words_get_the_times_they_are_sung(self):
        lines, found = align.align([[10, "Hold on to me"], [14, "never let go"]],
                                   sung(("hold", 10.4), ("on", 10.8), ("to", 11.6), ("me", 12.9),
                                        ("Never,", 14.1), ("let", 14.5), ("go", 15.2)))
        self.assertEqual(found, 1)
        self.assertEqual(lines[0], [10.4, "<00:10.40>Hold <00:10.80>on <00:11.60>to <00:12.90>me<00:13.20>"])

    def test_missing_word_is_placed_between_its_neighbours(self):
        lines, _ = align.align([[10, "one two three"]], sung(("one", 10), ("three", 12)))
        self.assertIn("<00:11.00>two", lines[0][1])

    def test_lines_from_another_cut_are_moved(self):
        text = [f"{a} {b}" for a, b in zip(("red", "blue", "green", "grey", "gold", "pink", "black"),
                                           ("house", "river", "table", "window", "garden", "summer", "winter"))]
        words = [(w, 24 + 4 * i + 0.4 * n) for i, line in enumerate(text) for n, w in enumerate(line.split())]
        lines, found = align.align([[10 + 4 * i, line] for i, line in enumerate(text)], sung(*words))
        self.assertEqual(found, 1)
        self.assertEqual(lines[0][0], 24)

    def test_unknown_line_keeps_its_time_and_text(self):
        lines, found = align.align([[10, "la la la"], [20, ""]], sung(("different", 11)))
        self.assertEqual((lines, found), ([[10, "la la la"], [20, ""]], 0))

    def test_remix_follows_the_order_that_is_sung(self):
        lines = [[10, "red house river"], [14, "blue garden winter"], [18, "green table summer"]]
        words = [(w, 1 + 0.5 * i) for i, w in enumerate("green table summer red house river green table summer".split())]
        new, found = align.rebuild(lines, sung(*words))
        self.assertEqual([align.lyrics.bare(text) for _, text in new], ["green table summer", "red house river", "green table summer"])
        self.assertEqual([start for start, _ in new], [1, 2.5, 4])
        self.assertEqual(found, 1)

    def test_the_sung_text_is_chosen(self):
        right = {"id": 2, "lines": [[1, "red house river"], [3, "blue garden winter"]]}
        lyric = {"draft": True, "candidates": [{"id": 1, "lines": [[1, "something else entirely"], [3, "nobody sings this"]]}, right]}
        words = [(w, 1 + 0.5 * i) for i, w in enumerate("blue garden winter red house river".split())]
        lyric = align.choose(lyric, sung(*words))
        self.assertEqual(lyric["id"], 2)
        self.assertEqual([start for start, _ in align.understand(lyric, sung(*words))[0]], [1, 2.5])

    def test_instrumentals_get_no_lyrics(self):
        text = [[1, "yeah"], [3, "red house river blue garden winter"], [8, "green table summer black window tree"]]
        for lyric in ({"draft": True, "candidates": [{"id": 1, "lines": text}]}, {"draft": True, "synced": True, "id": 1, "lines": text}):
            result, _ = align.verdict(lyric, sung(("Yeah", 1), ("yeah", 9), ("Music", 20)))
            self.assertTrue(result["instrumental"])
            self.assertEqual((result["synced"], result["lines"]), (False, []))
            words = [(w, 1 + 0.5 * i) for i, w in enumerate(" ".join(line for _, line in text).split())]
            result, _ = align.verdict(lyric, sung(*words))
            self.assertTrue(result["aligned"])
            self.assertEqual(result["text"], text)

    def test_times_never_run_backwards(self):
        lines, _ = align.align([[10, "one two"], [11, "three four"]],
                               sung(("one", 10), ("two", 11.8), ("three", 11.2), ("four", 11.9)))
        starts = [start for start, _ in lines]
        self.assertEqual(starts, sorted(starts))

    def test_sound_lands_at_its_place_in_the_song(self):
        song, heard = bytearray(10 * align.RATE * 2), []
        chunk = b"\x01\x00" * align.CHUNK
        times = [1000 + 0.02 * (i + 1) for i in range(150)]
        align.place(song, heard, [chunk] * 150, times, [(1000.5, 4.5), (1001, 5)], False)
        self.assertEqual([round(t, 2) for t in heard[0]], [4, 7])
        self.assertEqual(song[4 * align.RATE * 2 - 2:4 * align.RATE * 2 + 2], b"\0\0\x01\0")

    def test_skipping_and_going_back(self):
        self.assertEqual(align.covered([(0, 60), (90, 120)]), 90)
        self.assertEqual(align.covered([(0, 60), (30, 80), (10, 20)]), 80)
        # Playing from 0 s, then a jump to 6 s: both parts land at their place
        song, heard = bytearray(10 * align.RATE * 2), []
        for start, position, value in ((1000, 0, b"\x01\x00"), (1004, 6, b"\x02\x00")):
            times = [start + 0.02 * (i + 1) for i in range(200)]
            align.place(song, heard, [value * align.CHUNK] * 200, times, [(start + 1, position + 1)], True)
        self.assertEqual([[round(t, 2) for t in part] for part in heard], [[0, 3], [6, 9]])
        self.assertEqual([song[int(t * align.RATE) * 2] for t in (1, 4, 7)], [1, 0, 2])

    def test_games(self):
        self.assertTrue(align.is_game("reaper\0SteamLaunch\0AppId=570\0--", ""))
        self.assertTrue(align.is_game("java\0net.minecraft.client.main.Main", ""))
        self.assertTrue(align.is_game("game", "HOME=/x\0SteamAppId=570\0"))
        self.assertTrue(align.is_game("Z:\\games\\Some Game.exe\0-dx11\0", ""))
        self.assertFalse(align.is_game("C:\\windows\\system32\\services.exe\0", ""))
        self.assertFalse(align.is_game("grep\0-r\0SteamLaunch AppId=\0", ""))
        self.assertFalse(align.is_game("steam\0-silent", "HOME=/x\0SteamAppId=0\0"))

    def test_memory_settings_and_games_hold_it_back(self):
        class Ready:
            exists = staticmethod(lambda: True)
        def reason(free, chosen, game=False):
            with patch.object(align, "READY", Ready), patch.object(align, "available", lambda: free), \
                 patch.object(align, "settings", lambda: chosen), patch.object(align, "gaming", lambda: game):
                return align.blocked(5500)
        self.assertEqual(reason(9000, {"align": "on"}, game=True), "")
        self.assertEqual(reason(9000, {"align": "on", "alignGames": "off"}, game=True), "a game is running")
        self.assertEqual(reason(5000, {"align": "on"}), "little memory free")
        self.assertEqual(reason(9000, {}), "off in the settings")


if __name__ == "__main__":
    unittest.main()
