#!/usr/bin/env python3
"""Composes three more background tracks from scratch (no samples, no third-party audio) next to the calm
one of tools/gen_music.py:

    python tools/gen_music_styles.py          (needs numpy)

Writes assets/audio/phonk.wav, lofi.wav and chiptune.wav: 16-bit mono 32 kHz seamless loops.
  phonk    "Phonk Drift"   140 BPM, F minor: heavy 808 bass, cowbell-like lead, hats and claps
  lofi     "Lofi Desk"     80 BPM, warm electric-piano chords, soft drums, a little vinyl hiss
  chiptune "Pixel Dash"    130 BPM, square and triangle voices, arpeggios, noise drums
Deterministic (fixed seeds). The names are ours; the style names are just genres.
"""

import os
import wave

import numpy as np

RATE = 32000
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "audio")


def freq(name):
    names = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
    sharp = 1 if len(name) > 2 and name[1] == "#" else 0
    flat = 1 if len(name) > 2 and name[1] == "b" else 0
    octave = int(name[-1])
    semitone = names[name[0]] + sharp - flat + (octave + 1) * 12
    return 440.0 * 2 ** ((semitone - 69) / 12)


class Track:
    def __init__(self, seconds, seed):
        self.n = int(seconds * RATE)
        self.buf = np.zeros(self.n + RATE * 4, dtype=np.float64)  # a tail that is folded onto the start
        self.rng = np.random.default_rng(seed)

    def add(self, start, samples, gain=1.0):
        i0 = int(start * RATE)
        end = min(len(self.buf), i0 + len(samples))
        if end > i0:
            self.buf[i0:end] += samples[: end - i0] * gain

    def finish(self, peak=0.5):
        body = self.buf[: self.n].copy()
        tail = self.buf[self.n :]
        body[: len(tail)] += tail[: len(body)]
        body = soft_clip(body * 1.0)
        body *= peak / (np.max(np.abs(body)) or 1.0)
        return body


def soft_clip(x):
    return np.tanh(x * 1.2) / np.tanh(1.2)


def t_axis(dur):
    return np.arange(int(dur * RATE)) / RATE


def env(dur, attack=0.005, decay=0.3, sustain=0.0, release=0.05):
    t = t_axis(dur)
    e = np.where(t < attack, t / max(attack, 1e-6), np.exp(-(t - attack) / max(decay, 1e-6)) * (1 - sustain) + sustain)
    tail = np.clip((dur - t) / max(release, 1e-6), 0, 1)
    return e * tail


def sine(f, dur):
    return np.sin(2 * np.pi * f * t_axis(dur))


def square(f, dur, duty=0.5):
    ph = (f * t_axis(dur)) % 1.0
    return np.where(ph < duty, 1.0, -1.0)


def tri(f, dur):
    ph = (f * t_axis(dur)) % 1.0
    return 4 * np.abs(ph - 0.5) - 1


def noise(rng, dur):
    return rng.uniform(-1, 1, int(dur * RATE))


def highpass(x, a=0.9):
    y = np.zeros_like(x)
    prev_x = 0.0
    prev_y = 0.0
    # simple one-pole high-pass, vectorised enough for short sounds
    out = np.empty_like(x)
    for i in range(len(x)):
        prev_y = a * (prev_y + x[i] - prev_x)
        prev_x = x[i]
        out[i] = prev_y
    del y
    return out


def lowpass(x, cutoff):
    a = 1.0 - np.exp(-2 * np.pi * cutoff / RATE)
    out = np.empty_like(x)
    y = 0.0
    for i in range(len(x)):
        y += a * (x[i] - y)
        out[i] = y
    return out


def write(path, data):
    pcm = (np.clip(data, -1, 1) * 32767).astype("<i2")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(pcm.tobytes())
    print(f"{os.path.basename(path)}: {len(data) / RATE:.1f} s, {os.path.getsize(path) / 1e6:.1f} MB")


# ---------------------------------------------------------------------------------------------- drums


def kick(rng):
    dur = 0.35
    t = t_axis(dur)
    f = 45 + 110 * np.exp(-t * 28)
    ph = 2 * np.pi * np.cumsum(f) / RATE
    return np.sin(ph) * np.exp(-t * 9)


def snare(rng):
    dur = 0.22
    n = noise(rng, dur) * np.exp(-t_axis(dur) * 22)
    body = sine(190, dur) * np.exp(-t_axis(dur) * 30) * 0.6
    return n * 0.8 + body


def clap(rng):
    dur = 0.3
    t = t_axis(dur)
    n = noise(rng, dur)
    burst = np.zeros_like(t)
    for k in range(3):
        burst += np.exp(-np.clip(t - k * 0.012, 0, None) * 90) * (t >= k * 0.012)
    return n * (burst * 0.6 + np.exp(-t * 14) * 0.5)


def hat(rng, open_=False):
    dur = 0.18 if open_ else 0.05
    return noise(rng, dur) * np.exp(-t_axis(dur) * (14 if open_ else 70))


# ---------------------------------------------------------------------------------------------- phonk


def tone_808(f, dur):
    t = t_axis(dur)
    drop = f * (1 + 0.8 * np.exp(-t * 40))
    ph = 2 * np.pi * np.cumsum(drop) / RATE
    s = np.sin(ph) * np.exp(-t * 1.6)
    return np.tanh(s * 3.0) * np.clip((dur - t) / 0.05, 0, 1)


def cowbell(f, dur=0.35):
    t = t_axis(dur)
    s = square(f, dur) * 0.5 + square(f * 1.504, dur) * 0.5
    return s * np.exp(-t * 11)


def make_phonk():
    bpm = 140
    beat = 60 / bpm
    bar = 4 * beat
    bars = 32
    tr = Track(bars * bar, 11)
    rng = tr.rng
    k, sn, cl, h, ho = kick(rng), snare(rng), clap(rng), hat(rng), hat(rng, True)
    # F minor loop: Fm - Db - Eb - C (bass roots), a cowbell riff on top, dark pad underneath
    roots = ["F1", "Db1", "Eb1", "C1"]
    riff = [("F5", 0), ("Ab5", 1.5), ("C6", 2.5), ("Ab5", 3.0), ("Eb5", 3.5)]
    riff2 = [("Db5", 0), ("F5", 1.0), ("Ab5", 2.0), ("F5", 3.0), ("C5", 3.5)]
    for b in range(bars):
        t0 = b * bar
        root = roots[(b // 2) % 4]
        # kick on 1 and the "and" of 2, 808 bass follows the root
        tr.add(t0, k, 0.9)
        tr.add(t0 + 1.5 * beat, k, 0.7)
        tr.add(t0 + 2.75 * beat, k, 0.8)
        tr.add(t0, tone_808(freq(root), 1.2 * beat), 0.9)
        tr.add(t0 + 2.75 * beat, tone_808(freq(root) * 1.5 if b % 4 == 3 else freq(root), 0.9 * beat), 0.8)
        # claps on 2 and 4, snare roll at the end of every fourth bar
        tr.add(t0 + 1 * beat, cl, 0.55)
        tr.add(t0 + 3 * beat, cl, 0.55)
        if b % 4 == 3:
            for r in range(8):
                tr.add(t0 + 3 * beat + r * beat / 8, sn, 0.25 + 0.04 * r)
        # hats: steady eighths, sixteenth bursts now and then, an open hat off the beat
        for s in range(8):
            tr.add(t0 + s * beat / 2, h, 0.22 if s % 2 == 0 else 0.14)
        if b % 2 == 1:
            for s in range(4):
                tr.add(t0 + 3.5 * beat + s * beat / 8, h, 0.18)
        tr.add(t0 + 2.5 * beat, ho, 0.16)
        # cowbell riff, a different one every other pair of bars; silent in the intro
        if b >= 4:
            notes = riff if (b // 2) % 2 == 0 else riff2
            for name, pos in notes:
                tr.add(t0 + pos * beat, cowbell(freq(name)), 0.2)
        # a dark pad on every bar
        if b >= 2:
            for name in (root.replace("1", "3"), root.replace("1", "4")):
                tr.add(t0, sine(freq(name), bar + 0.4) * env(bar + 0.4, 0.4, 5, 0.6, 0.6), 0.1)
    return tr.finish(0.55)


# ---------------------------------------------------------------------------------------------- lofi


def epiano(f, dur):
    t = t_axis(dur)
    s = sine(f, dur) + 0.45 * sine(f * 2, dur) * np.exp(-t * 3) + 0.25 * sine(f * 3.01, dur) * np.exp(-t * 6)
    return s * env(dur, 0.01, 1.4, 0.0, 0.25)


def make_lofi():
    bpm = 80
    beat = 60 / bpm
    bar = 4 * beat
    bars = 16
    tr = Track(bars * bar, 22)
    rng = tr.rng
    k, sn, h = kick(rng), snare(rng), hat(rng)
    chords = [
        ("Cmaj7", ["C4", "E4", "G4", "B4"], "C2"),
        ("Am7", ["A3", "C4", "E4", "G4"], "A1"),
        ("Dm7", ["D4", "F4", "A4", "C5"], "D2"),
        ("G7", ["G3", "B3", "D4", "F4"], "G1"),
    ]
    for b in range(bars):
        t0 = b * bar
        _, notes, bass = chords[b % 4]
        # a strummed e-piano chord, a little late on every note like a human hand
        for i, n in enumerate(notes):
            tr.add(t0 + i * 0.03, epiano(freq(n), bar * 0.9), 0.17)
            tr.add(t0 + 2 * beat + i * 0.025, epiano(freq(n), beat * 1.8), 0.1)
        tr.add(t0, sine(freq(bass), bar) * env(bar, 0.02, 2, 0.3, 0.2), 0.3)
        # soft drums with a swung hat
        tr.add(t0, k, 0.55)
        tr.add(t0 + 2.5 * beat, k, 0.4)
        tr.add(t0 + 1 * beat, sn, 0.3)
        tr.add(t0 + 3 * beat, sn, 0.3)
        for s in range(8):
            swing = 0.08 * beat if s % 2 else 0.0
            tr.add(t0 + s * beat / 2 + swing, h, 0.12 if s % 2 == 0 else 0.07)
        # a pentatonic bell phrase every second bar
        if b % 2 == 1 and b >= 4:
            for name, pos in (("E5", 0.5), ("G5", 1.5), ("A5", 2.5), ("G5", 3.25)):
                tr.add(t0 + pos * beat, sine(freq(name), 0.9) * env(0.9, 0.004, 0.35, 0.0, 0.1), 0.12)
    hiss = lowpass(highpass(noise(rng, bars * bar + 4), 0.99), 5000) * 0.012
    tr.buf[: len(hiss)] += hiss[: len(tr.buf)]
    return tr.finish(0.5)


# ---------------------------------------------------------------------------------------------- chiptune


def pulse(f, dur, duty, decay):
    return square(f, dur, duty) * env(dur, 0.002, decay, 0.15, 0.02)


def make_chiptune():
    bpm = 130
    beat = 60 / bpm
    bar = 4 * beat
    bars = 32
    tr = Track(bars * bar, 33)
    rng = tr.rng
    k = kick(rng) * 0.9
    sn = noise(rng, 0.12) * np.exp(-t_axis(0.12) * 30)
    h = hat(rng)
    prog = [("C4", "E4", "G4", "C2"), ("A3", "C4", "E4", "A1"), ("F3", "A3", "C4", "F1"), ("G3", "B3", "D4", "G1")]
    lead = ["E5", "G5", "C6", "G5", "A5", "E5", "C5", "E5", "F5", "A5", "C6", "A5", "G5", "D5", "B4", "D5"]
    for b in range(bars):
        t0 = b * bar
        a, c, e, bass = prog[b % 4]
        # bouncing triangle bass on every beat
        for q in range(4):
            tr.add(t0 + q * beat, tri(freq(bass) * (2 if q % 2 else 1), beat * 0.9) * env(beat * 0.9, 0.003, 0.5, 0.2, 0.03), 0.35)
        # arpeggio in sixteenths
        for s in range(16):
            n = (a, c, e, c)[s % 4]
            tr.add(t0 + s * beat / 4, pulse(freq(n), beat / 4 * 0.9, 0.25, 0.08), 0.1)
        # a bright lead melody from the second half of the track
        if b >= 8:
            for q in range(4):
                n = lead[(b % 4) * 4 + q]
                tr.add(t0 + q * beat, pulse(freq(n), beat * 0.85, 0.5, 0.35), 0.16)
        # drums
        tr.add(t0, k, 0.5)
        tr.add(t0 + 2 * beat, k, 0.5)
        tr.add(t0 + 1 * beat, sn, 0.25)
        tr.add(t0 + 3 * beat, sn, 0.25)
        for s in range(8):
            tr.add(t0 + s * beat / 2, h, 0.1)
    return tr.finish(0.5)


def main():
    write(os.path.join(OUT, "phonk.wav"), make_phonk())
    write(os.path.join(OUT, "lofi.wav"), make_lofi())
    write(os.path.join(OUT, "chiptune.wav"), make_chiptune())


if __name__ == "__main__":
    main()
