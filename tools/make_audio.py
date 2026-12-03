"""Synthesize the game's original music loop and sound effects.

Everything is generated from code (no samples), so the output is free to use.
Requires numpy. From the project root:

    python tools/make_audio.py

Writes 16-bit mono WAV files to game/assets/audio/.
"""
from pathlib import Path
import wave

import numpy as np

RATE = 32000
OUT = Path(__file__).resolve().parents[1] / "game" / "assets" / "audio"
rng = np.random.default_rng(7)


# ---------------------------------------------------------------- utilities
def t_axis(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def midi_hz(note):
    return 440.0 * 2 ** ((note - 69) / 12)


def smooth(signal, width):
    """Cheap low-pass: moving average over `width` samples."""
    if width <= 1:
        return signal
    kernel = np.ones(width) / width
    return np.convolve(signal, kernel, mode="same")


def square(freq, t, duty=0.5, vibrato=0.0, vib_rate=5.5):
    phase = np.cumsum(freq * (1 + vibrato * np.sin(2 * np.pi * vib_rate * t)) / RATE)
    return np.where(phase % 1.0 < duty, 1.0, -1.0)


def triangle(freq, t):
    phase = (freq * t) % 1.0
    return 4 * np.abs(phase - 0.5) - 1


def saw(freq, t):
    return 2 * ((freq * t) % 1.0) - 1


def env(n, attack=0.005, release=0.03, sustain=1.0, decay=0.0):
    e = np.full(n, sustain, dtype=float)
    a = min(n, int(attack * RATE))
    if a:
        e[:a] = np.linspace(0, 1, a)
    if decay:
        d = np.arange(n - a) / RATE
        e[a:] = sustain + (1 - sustain) * np.exp(-d / decay)
    r = min(n, int(release * RATE))
    if r:
        e[-r:] *= np.linspace(1, 0, r)
    return e


def noise(n):
    return rng.uniform(-1, 1, n)


def write(name, signal, peak=0.89):
    signal = np.tanh(signal * 1.2)
    signal = signal / max(1e-9, np.max(np.abs(signal))) * peak
    data = (signal * 32767).astype("<i2").tobytes()
    OUT.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT / name), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(data)
    print(f"{name}: {len(signal) / RATE:.2f} s")


# ------------------------------------------------------------ sound effects
def sfx_hit():
    t = t_axis(0.22)
    n = len(t)
    thump = np.sin(2 * np.pi * np.cumsum(np.linspace(170, 55, n)) / RATE) * np.exp(-t / 0.07)
    crack = smooth(noise(n), 3) * np.exp(-t / 0.025)
    click = noise(n) * np.exp(-t / 0.004)
    return thump * 1.0 + crack * 0.8 + click * 0.5


def sfx_block():
    t = t_axis(0.3)
    n = len(t)
    clank = sum(np.sin(2 * np.pi * f * t) * np.exp(-t / d) * a
                for f, d, a in [(1180, 0.09, 1.0), (1735, 0.07, 0.7), (2610, 0.05, 0.5), (3390, 0.035, 0.35)])
    tick = smooth(noise(n), 2) * np.exp(-t / 0.008)
    body = np.sin(2 * np.pi * 240 * t) * np.exp(-t / 0.04)
    return clank * 0.6 + tick * 0.6 + body * 0.4


def sfx_guard_break():
    t = t_axis(0.75)
    n = len(t)
    shards = np.zeros(n)
    for _ in range(26):
        start = int(rng.uniform(0, 0.12) * RATE)
        freq = rng.uniform(1800, 6200)
        length = n - start
        tt = np.arange(length) / RATE
        shards[start:] += np.sin(2 * np.pi * freq * tt) * np.exp(-tt / rng.uniform(0.03, 0.12)) * rng.uniform(0.2, 0.5)
    sweep = square(np.linspace(720, 90, n), t, duty=0.3) * np.exp(-t / 0.22)
    boom = np.sin(2 * np.pi * np.cumsum(np.linspace(120, 40, n)) / RATE) * np.exp(-t / 0.18)
    burst = smooth(noise(n), 2) * np.exp(-t / 0.05)
    return shards * 0.5 + smooth(sweep, 6) * 0.35 + boom * 0.9 + burst * 0.7


def sfx_dodge():
    t = t_axis(0.26)
    n = len(t)
    shape = np.sin(np.pi * np.clip(t / 0.26, 0, 1)) ** 2
    # Band-limited noise whose centre sweeps upward: wide smoothing early, narrow later.
    raw = noise(n)
    low = smooth(raw, 14)
    high = smooth(raw, 4) - smooth(raw, 18)
    mix = np.linspace(0, 1, n)
    return (low * (1 - mix) * 1.6 + high * mix * 1.3) * shape


# -------------------------------------------------------------------- music
BPM = 150
SIXTEENTH = 60 / BPM / 4
BAR = 16 * SIXTEENTH

CHORDS = {
    "Am": (45, [57, 60, 64, 69]),
    "F": (41, [53, 57, 60, 65]),
    "G": (43, [55, 59, 62, 67]),
    "E": (40, [52, 56, 59, 64]),
    "Dm": (38, [50, 53, 57, 62]),
}
PROGRESSION = ["Am", "F", "G", "E", "Am", "F", "G", "E",
               "Dm", "E", "Am", "G", "F", "G", "E", "E"]
# (midi note or None for rest, length in sixteenths); each bar sums to 16.
MELODY = [
    [(76, 4), (81, 2), (79, 2), (76, 4), (72, 2), (74, 2)],
    [(72, 4), (69, 2), (72, 2), (77, 4), (76, 2), (72, 2)],
    [(74, 4), (71, 2), (74, 2), (79, 4), (77, 2), (74, 2)],
    [(76, 6), (80, 2), (83, 4), (80, 4)],
    [(81, 4), (76, 2), (81, 2), (84, 4), (83, 2), (81, 2)],
    [(77, 4), (72, 2), (77, 2), (81, 4), (79, 2), (77, 2)],
    [(79, 2), (77, 2), (76, 2), (74, 2), (71, 4), (74, 4)],
    [(76, 8), (71, 4), (68, 4)],
    [(74, 2), (77, 2), (81, 4), (77, 2), (74, 2), (69, 4)],
    [(68, 2), (71, 2), (76, 4), (80, 4), (76, 4)],
    [(81, 6), (79, 2), (76, 4), (72, 4)],
    [(71, 2), (74, 2), (79, 4), (77, 2), (76, 2), (74, 4)],
    [(72, 4), (77, 4), (81, 4), (79, 2), (77, 2)],
    [(79, 4), (83, 4), (86, 4), (83, 4)],
    [(83, 4), (80, 4), (76, 4), (71, 4)],
    [(76, 2), (77, 2), (80, 2), (83, 2), (88, 8)],
]


def place(track, start, signal):
    i = int(round(start * RATE))
    end = min(len(track), i + len(signal))
    track[i:end] += signal[: end - i]


def note(kind, midi, seconds, volume):
    t = t_axis(seconds)
    f = midi_hz(midi)
    if kind == "lead":
        wave_ = square(np.full(len(t), f), t, duty=0.25, vibrato=0.006 * np.clip(t / 0.15, 0, 1))
        return smooth(wave_, 3) * env(len(t), 0.004, 0.04, 0.75, 0.12) * volume
    if kind == "bass":
        wave_ = saw(f, t) * 0.6 + square(np.full(len(t), f), t, 0.5) * 0.4
        return smooth(wave_, 5) * env(len(t), 0.003, 0.02, 0.6, 0.06) * volume
    if kind == "arp":
        return triangle(f, t) * env(len(t), 0.002, 0.02, 0.0, 0.05) * volume
    raise ValueError(kind)


def drum(kind):
    if kind == "kick":
        t = t_axis(0.25)
        return np.sin(2 * np.pi * np.cumsum(np.linspace(140, 45, len(t))) / RATE) * np.exp(-t / 0.09)
    if kind == "snare":
        t = t_axis(0.2)
        return (smooth(noise(len(t)), 2) * 0.8 + np.sin(2 * np.pi * 190 * t) * 0.5) * np.exp(-t / 0.06)
    if kind == "hat":
        t = t_axis(0.05)
        n = noise(len(t))
        return (n - smooth(n, 4)) * np.exp(-t / 0.012)
    raise ValueError(kind)


def music():
    length = BAR * len(PROGRESSION)
    track = np.zeros(int(round(length * RATE)) + 1)
    for bar, chord in enumerate(PROGRESSION):
        bar_start = bar * BAR
        root, tones = CHORDS[chord]
        # Driving bass: eighth notes alternating root and octave.
        for step in range(8):
            midi = root + (12 if step % 2 else 0)
            place(track, bar_start + step * 2 * SIXTEENTH, note("bass", midi, 2 * SIXTEENTH * 0.9, 0.55))
        # Sixteenth arpeggio over the chord tones.
        pattern = [0, 1, 2, 3, 2, 1, 2, 3]
        for step in range(16):
            place(track, bar_start + step * SIXTEENTH, note("arp", tones[pattern[step % 8]] + 12, SIXTEENTH, 0.12))
        # Drums: kick on 1, the and-of-2 and 3; snare on 2 and 4; eighth-note hats.
        last_bar = bar == len(PROGRESSION) - 1
        for step in range(16):
            at = bar_start + step * SIXTEENTH
            if step in (0, 6, 8) or (last_bar and step in (10, 12, 14)):
                place(track, at, drum("kick") * 0.9)
            if step in (4, 12) or (last_bar and step in (13, 14, 15)):
                place(track, at, drum("snare") * 0.45)
            if step % 2 == 0:
                place(track, at, drum("hat") * (0.22 if step % 4 else 0.3))
        # Lead melody.
        position = 0
        assert sum(d for _n, d in MELODY[bar]) == 16, bar
        for midi, steps in MELODY[bar]:
            if midi is not None:
                place(track, bar_start + position * SIXTEENTH, note("lead", midi, steps * SIXTEENTH * 0.92, 0.32))
            position += steps
    return track[: int(round(length * RATE))]


# ------------------------------------------------------------- fight tracks
FIGHT_CHORDS = {
    "Em": (40, [52, 55, 59, 64]), "C": (36, [48, 52, 55, 60]), "D": (38, [50, 54, 57, 62]),
    "B": (35, [47, 51, 54, 59]), "Dm": (38, [50, 53, 57, 62]), "Bb": (34, [46, 50, 53, 58]),
    "Gm": (43, [55, 58, 62, 67]), "A": (45, [57, 61, 64, 69]), "F#m": (42, [54, 57, 61, 66]),
    "E": (40, [52, 56, 59, 64]), "Bm": (35, [47, 50, 54, 59]),
}
# Each track: tempo, chord per bar, kick and snare steps (of 16), lead melody.
FIGHT_TRACKS = {
    # Fast and driving, E minor.
    "bgm_fight_1.wav": (168, ["Em", "Em", "C", "D", "Em", "C", "D", "B"], (0, 4, 8, 12), (4, 12), [
        [(76, 2), (76, 2), (79, 2), (76, 2), (83, 4), (81, 2), (79, 2)],
        [(76, 2), (79, 2), (81, 2), (83, 2), (86, 4), (83, 4)],
        [(84, 4), (79, 2), (76, 2), (79, 4), (84, 4)],
        [(86, 4), (81, 2), (78, 2), (81, 4), (78, 4)],
        [(88, 2), (86, 2), (83, 2), (79, 2), (83, 4), (76, 4)],
        [(79, 2), (84, 2), (88, 4), (86, 2), (84, 2), (79, 4)],
        [(81, 2), (86, 2), (90, 4), (88, 2), (86, 2), (81, 4)],
        [(83, 4), (87, 4), (90, 4), (87, 2), (83, 2)],
    ]),
    # Heavier, syncopated, D minor.
    "bgm_fight_2.wav": (136, ["Dm", "Dm", "Bb", "C", "Gm", "Dm", "Bb", "A"], (0, 3, 6, 10), (4, 12), [
        [(74, 3), (74, 3), (77, 2), (None, 2), (74, 2), (72, 4)],
        [(74, 3), (77, 3), (81, 2), (79, 4), (77, 4)],
        [(82, 6), (81, 2), (77, 4), (74, 4)],
        [(79, 3), (76, 3), (72, 2), (76, 4), (79, 4)],
        [(79, 3), (82, 3), (86, 2), (84, 4), (82, 4)],
        [(81, 6), (77, 2), (74, 4), (None, 4)],
        [(77, 3), (74, 3), (70, 2), (74, 4), (77, 4)],
        [(76, 4), (73, 4), (81, 6), (None, 2)],
    ]),
    # Bright and heroic, A major / F sharp minor.
    "bgm_fight_3.wav": (156, ["F#m", "D", "A", "E", "F#m", "D", "Bm", "E"], (0, 6, 8, 14), (4, 12), [
        [(78, 6), (81, 2), (85, 4), (83, 2), (81, 2)],
        [(78, 4), (74, 4), (81, 6), (78, 2)],
        [(76, 2), (81, 2), (85, 4), (88, 4), (85, 4)],
        [(83, 6), (80, 2), (76, 4), (80, 4)],
        [(85, 4), (81, 2), (78, 2), (85, 4), (86, 4)],
        [(90, 6), (86, 2), (81, 4), (78, 4)],
        [(83, 2), (86, 2), (90, 4), (88, 2), (86, 2), (83, 4)],
        [(88, 4), (83, 4), (80, 4), (76, 4)],
    ]),
}


def fight_music(bpm, progression, kicks, snares, melody):
    sixteenth = 60 / bpm / 4
    bars = len(progression) * 2  # second pass adds an octave-down harmony
    length = 16 * sixteenth * bars
    track = np.zeros(int(round(length * RATE)) + 1)
    for bar in range(bars):
        i = bar % len(progression)
        second_pass = bar >= len(progression)
        start = bar * 16 * sixteenth
        root, tones = FIGHT_CHORDS[progression[i]]
        for step in range(8):
            midi = root + (12 if step in (3, 7) else 0)
            place(track, start + step * 2 * sixteenth, note("bass", midi, 2 * sixteenth * 0.85, 0.6))
        for step in range(16):
            at = start + step * sixteenth
            place(track, at, note("arp", tones[(step * 3) % 4] + 12, sixteenth, 0.11))
            fill = i == len(progression) - 1 and step >= 12
            if step in kicks:
                place(track, at, drum("kick") * 0.9)
            if step in snares or fill:
                place(track, at, drum("snare") * 0.45)
            if step % 2 == 0 or second_pass:
                place(track, at, drum("hat") * (0.2 if step % 4 else 0.28))
        position = 0
        assert sum(d for _n, d in melody[i]) == 16, (bpm, i)
        for midi, steps in melody[i]:
            if midi is not None:
                seconds = steps * sixteenth * 0.9
                place(track, start + position * sixteenth, note("lead", midi, seconds, 0.3))
                if second_pass:
                    place(track, start + position * sixteenth, note("lead", midi - 12, seconds, 0.14))
            position += steps
    return track[: int(round(length * RATE))]


def victory_jingle():
    """Short one-shot fanfare for the winner: C major, rising to a held chord."""
    sixteenth = 60 / 140 / 4
    track = np.zeros(int(round(40 * sixteenth * RATE)))
    # (midi, start step, length in steps)
    lead = [(72, 0, 2), (72, 2, 2), (72, 4, 2), (76, 6, 4), (74, 10, 2), (76, 12, 2),
            (79, 14, 6), (77, 20, 2), (79, 22, 2), (81, 24, 2), (83, 26, 2), (84, 28, 12)]
    for midi, step, steps in lead:
        place(track, step * sixteenth, note("lead", midi, steps * sixteenth * 0.92, 0.32))
        place(track, step * sixteenth, note("lead", midi - 5, steps * sixteenth * 0.92, 0.14))
    for midi, step, steps in [(48, 0, 6), (45, 6, 8), (41, 14, 6), (43, 20, 8), (48, 28, 12)]:
        place(track, step * sixteenth, note("bass", midi, steps * sixteenth * 0.95, 0.5))
    for step in (0, 6, 14, 20, 28):
        place(track, step * sixteenth, drum("kick") * 0.9)
    for step in (4, 12, 24, 25, 26, 27, 28):
        place(track, step * sixteenth, drum("snare") * 0.4)
    return track


if __name__ == "__main__":
    write("hit.wav", sfx_hit())
    write("block.wav", sfx_block())
    write("guard_break.wav", sfx_guard_break())
    write("dodge.wav", sfx_dodge(), peak=0.7)
    write("bgm_arcade.wav", music(), peak=0.8)  # title screen
    for name, spec in FIGHT_TRACKS.items():
        write(name, fight_music(*spec), peak=0.8)
    write("victory.wav", victory_jingle(), peak=0.8)
