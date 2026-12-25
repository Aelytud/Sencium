import runpy
import unittest
from pathlib import Path

import numpy as np


spectrum = runpy.run_path(str(Path(__file__).resolve().parents[1] / "bin/sencium_spectrum.py"))


class SpectrumTests(unittest.TestCase):
    def test_bass_midrange_and_treble(self):
        t = np.arange(spectrum["BLOCK"]) / spectrum["RATE"]
        for frequency, band in [(75, 2), (1000, 9), (9000, 15)]:
            pcm = (20000 * np.sin(2 * np.pi * frequency * t)).astype("<i2")
            levels = spectrum["levels"](pcm.tobytes(), np.zeros(16))
            self.assertEqual(levels.argmax(), band)
            self.assertTrue(np.all((levels >= 0) & (levels <= 1)))

    def test_silence_and_decay(self):
        silence = bytes(spectrum["BLOCK"] * 2)
        np.testing.assert_array_equal(spectrum["levels"](silence, np.zeros(16)), np.zeros(16))
        levels = spectrum["levels"](silence, np.ones(16))
        self.assertTrue(np.all((levels > 0) & (levels < 1)))

    def test_bass_hits_over_a_steady_track(self):
        t = np.arange(spectrum["BLOCK"]) / spectrum["RATE"]
        bass = np.sin(2 * np.pi * t * 75)
        backing = (2 / 3) * np.sin(2 * np.pi * t * 750)
        for volume, gain in [(500, 1.8), (3000, 1.4)]:
            analysis = spectrum["Analysis"]()
            steady = (volume * (bass + backing)).astype("<i2").tobytes()
            beat = (volume * (gain * bass + backing)).astype("<i2").tobytes()
            for _ in range(6):
                for _ in range(12):
                    before = analysis.frame(steady)["pulse"]
                self.assertLess(before, 0.05)
                self.assertGreater(analysis.frame(beat)["pulse"], 0.4)

    def test_onset_decay_and_profile(self):
        t = np.arange(spectrum["BLOCK"]) / spectrum["RATE"]
        for frequency, group in [(75, 1), (7500, 2)]:
            analysis = spectrum["Analysis"]()
            pcm = (13000 * np.sin(2 * np.pi * frequency * t)).astype("<i2").tobytes()
            self.assertGreater(analysis.frame(pcm)["pulse"], 0.4)
            for _ in range(42):
                sustained = analysis.frame(pcm)
            self.assertLess(sustained["pulse"], 0.01)
            self.assertGreater(sustained["profile"][group], 0.9)
            for _ in range(42):
                quiet = analysis.frame(bytes(len(pcm)))
            self.assertLess(quiet["energy"], 0.01)
            self.assertGreater(analysis.frame(pcm)["pulse"], 0.4)

    def test_capture_only_unambiguous_player(self):
        args = spectrum["monitor_args"]
        sinks = [{"name": "headphones", "index": 2}]
        streams = [{"index": 17, "sink": 2, "properties": {"application.name": "Spotify"}}]
        self.assertEqual(args(["spotify"], streams, sinks),
                         ["--device=headphones.monitor", "--monitor-stream=17"])
        fallback = ["--device=@DEFAULT_MONITOR@"]
        self.assertEqual(args(["Firefox"], streams, sinks), fallback)
        self.assertEqual(args(["Spotify"], streams * 2, sinks), fallback)
