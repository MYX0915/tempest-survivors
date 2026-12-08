"""Generate the game's original synthesized score and cues with Python stdlib."""
from array import array
from math import exp, pi, sin, tanh
from pathlib import Path
from random import Random
import sys
import wave

RATE = 22050
TAU = 2 * pi
OUT = Path(__file__).resolve().parents[1] / "assets" / "audio"


def write(name, data):
    samples = array("h", (int(tanh(v * 0.88) * 32000) for v in data))
    if sys.byteorder != "little":
        samples.byteswap()
    with wave.open(str(OUT / (name + ".wav")), "wb") as file:
        file.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        file.writeframes(samples.tobytes())


def note(data, when, seconds, midi, gain, voice):
    step = TAU * 440 * 2 ** ((midi - 69) / 12) / RATE
    start = int(when * RATE)
    if voice == "choir":
        # Open vowel resonances that stay in the same bands as the pitch changes.
        hz = step * RATE / TAU
        vowels = [(h, (0.55 * exp(-((h * hz - 815) / 190) ** 2)
                       + 0.24 * exp(-((h * hz - 1330) / 270) ** 2)
                       + 0.12 * exp(-((h * hz - 2700) / 350) ** 2))) for h in range(2, 9)]
    for n in range(int(seconds * RATE)):
        time = n / RATE
        phase = step * n
        edge = min(1, time / 0.02, (seconds - time) / 0.075)
        if voice == "pluck":
            tone = (sin(phase) + 0.45 * sin(phase * 2) + 0.16 * sin(phase * 3)) * exp(-5 * time / seconds)
        elif voice == "bell":
            tone = (sin(phase) + 0.38 * sin(phase * 2.61) * exp(-5 * time / seconds)) * exp(-3 * time / seconds)
        elif voice == "reed":
            tone = sin(phase) + 0.29 * sin(phase * 3) + 0.16 * sin(phase * 5)
        elif voice == "choir":
            vibrato = phase + 0.22 * sin(TAU * 5.1 * time)
            second = phase * 1.0023 + 0.19 * sin(TAU * 4.7 * time)
            tone = 0.43 * (sin(vibrato) + sin(second))
            for harmonic, weight in vowels:
                tone += weight * (sin(harmonic * vibrato) + 0.65 * sin(harmonic * second))
            edge = min(1, time / 0.12, (seconds - time) / 0.18)
        elif voice == "organ":
            # Combine 16', 8', 4' and upper pipe registers.
            tone = (0.43 * sin(phase * 0.5) + 0.64 * sin(phase) + 0.21 * sin(phase * 2)
                    + 0.12 * sin(phase * 3) + 0.10 * sin(phase * 4))
            edge = min(1, time / 0.035, (seconds - time) / 0.1)
        else:
            v = phase + 0.16 * sin(TAU * 4.7 * time)
            tone = sin(v) + 0.26 * sin(v * 2) + 0.12 * sin(v * 4)
        data[(start + n) % len(data)] += tone * gain * max(0, edge)


def sleigh_bells(data, when, gain):
    # A shake strikes three small bells in quick succession, with inharmonic overtones.
    seconds = 0.18
    for delay, pitch in ((0, 1760), (0.014, 2093), (0.033, 2349)):
        start = int((when + delay) * RATE)
        for n in range(int(seconds * RATE)):
            t = n / RATE
            phase = TAU * pitch * t
            tone = 0.54 * sin(phase) + 0.29 * sin(phase * 1.44) + 0.17 * sin(phase * 2.09)
            env = min(1, t / 0.003) * exp(-28 * t) * (1 - t / seconds)
            data[(start + n) % len(data)] += gain * env * tone


def war_drum(data, rng, when, gain):
    seconds = 0.42
    start = int(when * RATE)
    body = 0.0
    for n in range(int(seconds * RATE)):
        t = n / RATE
        phase = TAU * (60 * t + 2.2 * (1 - exp(-17 * t)))
        body = 0.89 * body + 0.11 * rng.uniform(-1, 1)
        strike = 0.86 * sin(phase) + 0.26 * sin(phase * 1.62)
        hit = strike * exp(-10 * t) + 1.25 * body * exp(-26 * t)
        env = min(1, t / 0.006) * (1 - t / seconds)
        data[(start + n) % len(data)] += gain * env * hit


def score(name, beat, roots, motif, melody, low, percussion=None):
    data = [0.] * int(32 * beat * RATE)
    drum_rng = Random(name + " war drum") if percussion == "war" else None
    for bar in range(8):
        at = bar * beat * 4
        root = roots[bar % len(roots)]
        for pitch in (root, root + 7, root + (3 if bar % 4 != 3 else 4)):
            note(data, at, beat * 3.95, pitch, 0.075, low)
        for i, pitch in enumerate(motif[bar % len(motif)]):
            if pitch is not None:
                note(data, at + i * beat / 2, beat * (1.10 if melody != "pluck" else 0.8), pitch, 0.20 if i % 2 == 0 else 0.12, melody)
        if percussion == "sleigh":
            for offset, gain in ((0.60, 0.14), (1.60, 0.10), (3.15, 0.12), (3.65, 0.09)):
                sleigh_bells(data, at + offset * beat, gain)
        elif drum_rng is not None:
            war_drum(data, drum_rng, at, 0.44)
            if bar % 2 == 1:
                war_drum(data, drum_rng, at + 1.75 * beat, 0.18)
            war_drum(data, drum_rng, at + 2.5 * beat, 0.34)
        elif percussion == "pluck":
            for t in (at, at + 2.5 * beat):
                note(data, t, 0.30, 30 if bar % 2 == 0 else 33, 0.16, "pluck")
    write(name, data)


def meteor_countdown():
    data = [0.0] * int(0.23 * RATE)
    note(data, 0, 0.22, 71, 0.48, "bell")
    write("meteor_countdown", data)


FOLK = [[62, 65, 67, None, 69, 67, 65, None], [60, 62, 65, None, 67, None, 62, None],
        [58, 62, 65, 62, 60, 62, 65, None], [57, None, 60, 64, 62, None, 57, None]]
score("woods", .57, [50, 48, 46, 45], FOLK, "pluck", "reed")
score("wastes", .50, [45, 45, 46, 43], [[57,None,60,58,57,None,55,None], [55,None,57,None,60,58,57,None]], "reed", "strings", "pluck")
score("frost", .64, [47, 43, 45, 42], [[71,None,None,74,None,78,None,76], [69,None,None,74,None,None,71,None]], "choir", "strings", "sleigh")
score("ruins", .56, [48, 44, 46, 43], [[60,None,63,None,67,None,66,None], [58,None,62,63,None,62,55,None]], "organ", "organ", "war")
score("boss", .34, [45, 41, 43, 40], [[57,57,60,None,64,60,57,None], [55,55,58,None,62,58,55,None]], "strings", "reed", "pluck")
score("ending", .61, [50, 46, 48, 45], [[62,None,65,67,69,None,74,None], [72,None,69,None,67,65,62,None]], "bell", "strings")


def noise_texture(name, seconds, low, high, base, gain, pulses=0, loop=False):
    rng = Random(name)
    smooth = 0.0
    data = []
    for n in range(int(seconds * RATE)):
        t = n / RATE
        smooth = smooth * low + rng.uniform(-1, 1) * (1 - low)
        sharp = rng.uniform(-1, 1) * high
        wobble = 0.62 + 0.25 * sin(TAU * t / seconds) + 0.13 * sin(4 * TAU * t / seconds)
        env = wobble * min(1.0, t / 0.08, (seconds - t) / 0.08) if loop else min(1.0, t / 0.025) * exp(-2.9 * t / seconds) * max(0, 1 - t / seconds)
        tone = sin(TAU * (base * t - (0 if loop else base * .22 * t * t / seconds))) if base else 0
        pop = 0.45 if pulses and rng.random() < pulses / RATE else 0
        data.append((smooth + sharp + 0.25 * tone + pop) * env * gain)
    return data


def texture(name, *args):
    write(name, noise_texture(name, *args))


def crow_call(data, rng, when, seconds, pitch, gain):
    # Falling, rough syllable with a bright nasal band over the fundamental.
    start = int(when * RATE)
    for n in range(int(seconds * RATE)):
        time = n / RATE
        phase = TAU * pitch * (time - 0.17 * time * time / seconds)
        envelope = min(1, time / 0.024) * (1 - time / seconds) ** 1.5
        flutter = 0.73 + 0.27 * sin(TAU * 30 * time)
        voice = 0.28 * sin(phase) + 0.42 * sin(3 * phase) + 0.24 * sin(5 * phase)
        data[start + n] += (voice + rng.uniform(-0.25, 0.25)) * gain * envelope * flutter


def burst(data, rng, when, seconds, gain, smoothing):
    start = int(when * RATE)
    filtered = 0.0
    for n in range(int(seconds * RATE)):
        time = n / RATE
        filtered = smoothing * filtered + (1 - smoothing) * rng.uniform(-1, 1)
        envelope = min(time / 0.004, 1) * exp(-7 * time / seconds) * (1 - time / seconds)
        data[start + n] += filtered * gain * envelope


def map_ambience():
    woods = noise_texture("woods_air", 12.0, .97, .025, 92, .20, 0, True)
    rng = Random("woodland calls")
    for when, duration, pitch, gain in ((1.8, .42, 202, .42), (2.35, .38, 188, .34), (8.7, .48, 174, .30)):
        crow_call(woods, rng, when, duration, pitch, gain)
    write("woods_air", woods)

    wastes = noise_texture("wastes_air", 12.0, .965, .05, 46, .23, 0, True)
    rng = Random("embers")
    for cluster in (0.85, 4.15, 7.1, 9.65):
        for i in range(6):
            burst(wastes, rng, cluster + i * .14 + rng.uniform(0, .06), rng.uniform(.055, .13), rng.uniform(.24, .41), .28)
    write("wastes_air", wastes)

    frost = noise_texture("frost_air", 12.0, .98, .03, 55, .24, 0, True)
    rng = Random("ice plates")
    for when, pitch in ((2.6, 74), (8.1, 69)):
        burst(frost, rng, when, .22, .62, .14)
        burst(frost, rng, when + .095, .13, .37, .22)
        note(frost, when + .04, .52, pitch, .11, "bell")
    write("frost_air", frost)

    ruins = noise_texture("ruins_air", 12.0, .98, .03, 35, .24, 0, True)
    rng = Random("falling masonry")
    for when in (2.0, 7.5):
        for delay, gain in ((0, .62), (.13, .32), (.37, .20), (.66, .12)):
            burst(ruins, rng, when + delay, .34, gain, .83)
            note(ruins, when + delay, .32, 29, gain * .35, "pluck")
    write("ruins_air", ruins)


map_ambience()
for name, low, high, freq, gain, pop in (
    ("rain", .72, .21, 0, .34, 70), ("snow", .97, .07, 51, .30, 3), ("sand", .95, .11, 43, .29, 12),
    ("storm_outlook", .988, .12, 39, .53, 0),
):
    texture(name, 4.0, low, high, freq, gain, pop, True)
for name, time, low, high, freq, gain in (
    ("warning", 1.05, .98, .04, 65, .65), ("horn", .9, .97, .03, 134, .69),
    ("impact", .5, .76, .12, 54, .9), ("thunder", 1.45, .88, .15, 43, .96),
    ("thunder_warning", 1.65, .99, .016, 43, .74),
    ("blizzard_warning", 1.65, .985, .082, 71, .63),
    ("flood_warning", 2.75, .86, .14, 64, .79),
    ("acid_warning", 1.9, .80, .23, 0, .62),
    ("quake_warning", 1.9, .79, .14, 48, .75),
    ("quake", .85, .92, .07, 40, .84), ("ice", .34, .42, .12, 340, .67),
    ("roar", 1.25, .94, .08, 88, .8), ("hurt", .24, .78, .11, 89, .52),
):
    texture(name, time, low, high, freq, gain)
for name, pitches in {"pickup": (76, 81), "upgrade": (62, 66, 69, 74), "coin": (81, 88), "ending_chime": (62, 69, 74, 78)}.items():
    data = [0.] * int(.85 * RATE)
    for i, pitch in enumerate(pitches):
        note(data, i * .095, .38, pitch, .40 / (1 + .20 * i), "bell")
    write(name, data)
meteor_countdown()
