#!/usr/bin/env python3
"""Compound's reward sounds, made from sums: small bells over a soft mallet. Needs numpy and ffmpeg.

    python3 scripts/reward-sounds/make.py

writes Compound/SupportingFiles/Resources/Sounds/*.flac. Change a sound here, never the files. No recording or
bought sound goes in: these are Compound's own. What each is for is in docs/specs/swiftui/little-wins.md.
"""
import subprocess
import sys
from pathlib import Path

import numpy as np

NOTE_RATE, RATE = 32000, 44100
# The owner's choice, 2 Jan 2027: the higher pitch (five semitones up) and the medium softness.
PITCH, SOFTNESS_HZ = 5, 2600
BASE = 72  # C5
OUT = Path(__file__).resolve().parents[2] / "Compound/SupportingFiles/Resources/Sounds"

rng = np.random.default_rng(3)


def times(seconds, rate=NOTE_RATE):
    return np.arange(int(seconds * rate)) / rate


def frequency(note):
    return 440 * 2 ** ((note - 69) / 12)


def bell(f):
    """One note: a soft mallet with two small bells over it, which ring shorter than it does."""
    t = times(1.1)
    k = (523 / f) ** 0.3
    rings = [(1, 0.26 * k, 1.0), (2, 0.16 * k, 0.30), (4, 0.07, 0.20)]
    out = sum(a * np.exp(-t / d) * np.sin(2 * np.pi * f * m * t) for m, d, a in rings)
    out += 0.10 * np.exp(-t / 0.02) * np.sin(2 * np.pi * min(f * 9.2, 13500) * t)
    return out * (1 - np.exp(-t / 0.001))


def thud():
    """A plate landing."""
    t = times(0.6)

    def fall(f, d):
        return np.exp(-t / d) * np.sin(2 * np.pi * f * (t + 0.7 * 0.018 * (1 - np.exp(-t / 0.018))))

    return fall(110, 0.12) + 0.3 * fall(220, 0.08)


def snap():
    """A collar closing."""
    t = times(0.25)
    spectrum = np.fft.rfft(rng.standard_normal(len(t)))
    f = np.fft.rfftfreq(len(t), 1 / NOTE_RATE)
    spectrum *= 1 / (1 + (f / 6600) ** 4) / (1 + (1500 / np.maximum(f, 1)) ** 4)
    hiss = np.fft.irfft(spectrum, len(t)) * np.exp(-t / 0.009)
    return hiss + 0.5 * np.exp(-t / 0.018) * np.sin(2 * np.pi * 3000 * t)


def leveled(x):
    x = x / np.abs(x).max() * 0.9
    x = x[: np.nonzero(np.abs(x) > 0.003)[0][-1] + 1].copy()
    n = min(300, len(x))
    x[-n:] *= np.linspace(1, 0, n)
    return x


NOTES = {n: leveled(bell(frequency(n))) for n in (60, 72, 84, 96)}
HITS = {"low": leveled(thud()), "snap": leveled(snap())}

# When a dropped plate touches the floor. `SpinningPlate` in the app moves to the same times.
ROLL = [0, 0.23, 0.414, 0.561, 0.679, 0.773, 0.849, 0.909, 0.957, 0.996, 1.027, 1.081]


def run(at, loud=0.34):
    """The four quick notes that end a big moment."""
    return [(at + i * 0.065, n, loud + 0.04 * i) for i, n in enumerate((12, 16, 19, 24))]


BAR = [(0.24, "low", 1), (0.24, 0, 0.5)]
SETTLED = [(1.081, "low", 1), (1.081, 0, 0.55), (1.081, 4, 0.5), (1.081, 7, 0.5), (1.081, 12, 0.5), (1.3, 16, 0.4)]

# Each sound: how loud its peak is, then its notes as (seconds, semitones from the base or a hit, how loud).
SOUNDS = {
    "Set1": (0.48, [(-0.07, -5, 0.55), (0, 0, 1)]),
    "Set2": (0.48, [(-0.07, -3, 0.55), (0, 2, 1)]),
    "Set3": (0.48, [(-0.07, 0, 0.55), (0, 4, 1)]),
    "Set4": (0.48, [(-0.07, 2, 0.55), (0, 7, 1)]),
    "ExerciseDone": (0.55, [(0, 7, 0.8), (0.13, 12, 0.7), (0.13, "snap", 0.6)]),
    "Record": (0.75, [(0, 0, 0.6), (0.1, 4, 0.65), (0.2, 7, 0.7), (0.32, 12, 0.9), (0.32, 16, 0.6),
                      (0.32, "low", 0.8), (0.44, 19, 0.55), *run(0.58)]),
    "RestComplete": (0.7, [(0, 7, 0.7), (0.16, 12, 0.85)]),
    "WorkoutDone": (0.75, [(0, -5, 0.8), (0.14, 0, 0.8), (0.28, 4, 0.8), (0.28, "low", 0.9), (0.42, 7, 0.9),
                           (0.46, "snap", 0.35), *run(0.56)]),
    "OnTheBar": (0.65, BAR),
    "WeekDone": (0.75, [*BAR, (0.475, "snap", 0.6), (0.66, 0, 0.55), (0.74, 4, 0.6), (0.82, 7, 0.65),
                        (0.92, 12, 0.9), (0.92, 4, 0.45), *run(1.06)]),
    "Milestone": (0.8, [*[(t, (0, 2, 4, 7, 9, 12)[i % 6], 0.55 - 0.02 * i) for i, t in enumerate(ROLL[:11])],
                        *SETTLED, *run(1.2)]),
    "Meal": (0.3, [(0, 12, 0.5), (0.09, 14, 0.5), (0.18, 16, 0.55)]),
    "TargetReached": (0.42, [(0, 12, 0.6), (0.11, 19, 0.75)]),
    "WeighIn": (0.28, [(0, 0, 0.6)]),
    "Cheer": (0.36, [(0, 9, 0.6), (0.085, 14, 0.75)]),
    "GoalPart": (0.5, [(0, 0, 0.6), (0.14, 4, 0.65), (0.28, 7, 0.85), (0.28, "low", 0.6), *run(0.42, 0.26)]),
}


def softened(x):
    """A low-pass filter, which takes the edge off."""
    w = 2 * np.pi * SOFTNESS_HZ / RATE
    alpha = np.sin(w) / (2 * 10 ** (0.4 / 20))
    b = np.array([1 - np.cos(w), 2 * (1 - np.cos(w)), 1 - np.cos(w)]) / 2
    a = np.array([1 + alpha, -2 * np.cos(w), 1 - alpha])
    n = 2 * len(x)
    z = np.exp(-2j * np.pi * np.arange(n // 2 + 1) / n)
    return np.fft.irfft(np.fft.rfft(x, n) * (b[0] + b[1] * z + b[2] * z * z) / (a[0] + a[1] * z + a[2] * z * z), n)[: len(x)]


def room():
    """A small room's echo, half a second of it, for each ear."""
    n, seed, ears = RATE // 2, 1, []
    for _ in range(2):
        ear = np.zeros(n)
        for i in range(n):
            seed = seed * 16807 % 2147483647
            ear[i] = (seed / 1073741823.5 - 1) * np.exp(-i / n * 7) if i >= RATE * 0.008 else 0
        ears.append(ear)
    return np.array(ears) * 0.00125 / np.sqrt(np.mean(np.array(ears) ** 2))


ROOM = room()


def rendered(loudest, notes):
    start = -min(min(t for t, _, _ in notes), 0)
    dry = np.zeros(int((max(t for t, _, _ in notes) + start + 1.5) * RATE))
    for t, note, loud in notes:
        if isinstance(note, str):
            source, rate = HITS[note], 1
        else:
            pitch = BASE + PITCH + note
            key = min(96, max(60, int(np.floor(pitch / 12 + 0.5)) * 12))
            source, rate = NOTES[key], 2 ** ((pitch - key) / 12)
        at = np.arange(0, len(source) - 1, rate * NOTE_RATE / RATE)
        first = round((t + start) * RATE)
        sound = np.interp(at, np.arange(len(source)), source)[: len(dry) - first]
        dry[first : first + len(sound)] += sound * loud
    dry = softened(dry)
    n = 2 * len(dry)
    wet = np.array([np.fft.irfft(np.fft.rfft(dry, n) * np.fft.rfft(ear, n), n)[: len(dry)] for ear in ROOM])
    both = dry + 0.16 * wet
    return both / np.abs(both).max() * loudest


def saved(x):
    heard = np.nonzero(np.abs(x).max(axis=0) > 0.001)[0][-1] + 1
    x = x[:, :heard].copy()
    x[:, -800:] *= np.linspace(1, 0, 800)
    return (x.T * 32767).round().astype("<i2").tobytes()


def write(path, samples):
    """FLAC loses nothing, starts at once in AVAudioPlayer, and is half the size."""
    subprocess.run(
        ["ffmpeg", "-v", "error", "-y", "-f", "s16le", "-ar", str(RATE), "-ac", "2", "-i", "-",
         "-fflags", "+bitexact", "-map_metadata", "-1", "-compression_level", "12", str(path)],
        input=samples, check=True)


if __name__ == "__main__":
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else OUT
    out.mkdir(parents=True, exist_ok=True)
    for name, (loudest, notes) in SOUNDS.items():
        samples = saved(rendered(loudest, notes))
        write(out / f"{name}.flac", samples)
        print(f"{name}.flac  {len(samples) / 4 / RATE:.2f} s")
