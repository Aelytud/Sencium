import sys
import unittest
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "bin"))
from sencium_brightness import brightness


class BrightnessTest(unittest.TestCase):
    def test_split_monitor_with_foreground_text(self):
        frame = np.full((1080, 1920), 240, dtype=np.uint8)
        frame[:, 960:] = 15
        frame[510:535, 200:720] = 10
        frame[510:535, 1200:1720] = 255
        self.assertEqual(brightness(frame), [[240] * 8 + [15] * 8] * 9)
