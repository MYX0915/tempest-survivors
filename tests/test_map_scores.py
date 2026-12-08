"""Check the percussion and instrument registers in the revised map scores."""
from cmath import exp
from math import pi, sin
import unittest

from test_map_ambience import read_track


def band(data, rate, start, length, hz):
    start_frame = round(start * rate)
    count = round(length * rate)
    samples = data[start_frame:start_frame + count]
    return abs(sum(sample * sin(pi * i / count) ** 2 * exp(-2j * pi * hz * i / rate)
                   for i, sample in enumerate(samples))) / count


class MapScoreTest(unittest.TestCase):
    def test_loop_lengths_and_headroom(self):
        for name, length in (("frost", 20.48), ("ruins", 17.92)):
            with self.subTest(name=name):
                layout, data = read_track(name)
                self.assertEqual(layout, (1, 2, 22050))
                self.assertEqual(len(data), round(length * layout[-1]))
                self.assertLess(abs(data[-1] - data[0]), 500)
                self.assertLess(max(map(abs, data)), 20000)

    def test_frost_has_vowel_harmonics_and_a_separate_bell_shake(self):
        layout, data = read_track("frost")
        rate = layout[-1]
        fundamental = band(data, rate, .22, .15, 493.88)
        self.assertGreater(fundamental, 300)
        self.assertGreater(band(data, rate, .22, .15, 987.77), fundamental * .4)
        for hz in (1760, 2093, 2349):
            with self.subTest(hz=hz):
                before = band(data, rate, .22, .15, hz)
                shake = band(data, rate, .39, .09, hz)
                self.assertGreater(shake, 70)
                self.assertGreater(shake, before * 8)

    def test_ruins_has_sustained_organ_registers_and_a_low_drum_strike(self):
        layout, data = read_track("ruins")
        rate = layout[-1]
        for hz in (65.406, 130.81):
            with self.subTest(hz=hz):
                self.assertGreater(band(data, rate, .77, .18, hz), 150)
        self.assertGreater(band(data, rate, .035, .10, 70), band(data, rate, .52, .18, 70) * 5)
