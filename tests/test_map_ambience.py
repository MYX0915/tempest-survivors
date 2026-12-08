"""Check generated map ambience signals without starting the game."""
from array import array
from pathlib import Path
import sys
import unittest
import wave


AUDIO = Path(__file__).resolve().parents[1] / "assets" / "audio"


def read_track(name):
    with wave.open(str(AUDIO / f"{name}.wav"), "rb") as source:
        layout = source.getnchannels(), source.getsampwidth(), source.getframerate()
        data = array("h", source.readframes(source.getnframes()))
    if sys.byteorder != "little":
        data.byteswap()
    return layout, data


def peak(data, rate, start, duration):
    return max(abs(value) for value in data[int(start * rate):int((start + duration) * rate)])


class MapAmbienceTest(unittest.TestCase):
    def test_loop_edges_and_headroom(self):
        for name in ("woods", "wastes", "frost", "ruins"):
            with self.subTest(name=name):
                layout, data = read_track(f"{name}_air")
                self.assertEqual(layout, (1, 2, 22050))
                rate = layout[-1]
                self.assertEqual(len(data), rate * 12)
                self.assertLessEqual(abs(data[-1] - data[0]), 2)
                self.assertLess(peak(data, rate, 0, .008), 220)
                self.assertLess(peak(data, rate, 11.992, .008), 220)
                self.assertLess(peak(data, rate, 0, 12), 16000)

    def test_event_windows_peak_above_each_map_bed(self):
        scenes = (
            ("woods", 0.4, 1.82, .23),
            ("wastes", 2.0, 0.86, .86),
            ("frost", 0.4, 2.61, .26),
            ("ruins", 0.4, 2.01, .23),
        )
        for name, quiet, event, span in scenes:
            with self.subTest(name=name):
                layout, data = read_track(f"{name}_air")
                rate = layout[-1]
                base = peak(data, rate, quiet, span)
                self.assertGreater(base, 500)
                self.assertGreater(peak(data, rate, event, span), base * 1.9)
