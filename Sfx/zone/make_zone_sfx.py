#!/usr/bin/env python3
"""Synthesises the style zone's sounds (the combo bar / super combo) into this folder as Ogg.

Run: python3 make_zone_sfx.py   (needs numpy and ffmpeg). Seeded: the same files every run.
All original (no samples), so they are the project's own like the other synthesised Sfx.
"""
import os
import subprocess
import tempfile
import wave

import numpy as np

RATE = 44100
HERE = os.path.dirname(os.path.abspath(__file__))
rng = np.random.default_rng(1128)


def t_of(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def sweep(f0, f1, seconds, curve=1.0):
    t = t_of(seconds)
    k = (t / seconds) ** curve
    freq = f0 + (f1 - f0) * k
    return np.sin(2 * np.pi * np.cumsum(freq) / RATE)


def tone(freq, seconds, phase=0.0):
    return np.sin(2 * np.pi * freq * t_of(seconds) + phase)


def decay(n, tau, attack=0.002):
    t = np.arange(n) / RATE
    env = np.exp(-t / tau)
    a = int(attack * RATE)
    if a > 0:
        env[:a] *= np.linspace(0.0, 1.0, a)
    return env


def lowpass(x, cutoff):
    a = np.exp(-2 * np.pi * cutoff / RATE)
    y = np.empty_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc = (1 - a) * v + a * acc
        y[i] = acc
    return y


def highpass(x, cutoff):
    return x - lowpass(x, cutoff)


def noise(seconds):
    return rng.uniform(-1.0, 1.0, int(seconds * RATE))


def bell(freq, seconds, tau):
    # Inharmonic partials: a chrome, glassy ring.
    out = np.zeros(int(seconds * RATE))
    for ratio, gain in ((1.0, 1.0), (2.76, 0.45), (5.4, 0.22), (8.93, 0.1)):
        out += gain * tone(freq * ratio, seconds) * decay(len(out), tau / ratio ** 0.5)
    return out


def pad(x, seconds):
    out = np.zeros(int(seconds * RATE))
    out[: min(len(x), len(out))] += x[: len(out)]
    return out


def place(dst, src, at):
    i = int(at * RATE)
    n = min(len(src), len(dst) - i)
    dst[i : i + n] += src[:n]


def finish(x, peak=0.89, fade_out=0.02):
    f = int(fade_out * RATE)
    if f > 0:
        x[-f:] *= np.linspace(1.0, 0.0, f)
    x = np.tanh(x * 1.2)
    return x / max(np.max(np.abs(x)), 1e-9) * peak


def write(name, x):
    pcm = (np.clip(x, -1, 1) * 32767).astype(np.int16)
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp:
        path = tmp.name
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(pcm.tobytes())
    out = os.path.join(HERE, name + ".ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", path, "-c:a", "libvorbis",
                    "-q:a", "6", out], check=True)
    os.remove(path)
    print(out, f"{len(x) / RATE:.2f}s")


def zone_open():
    # A swell sucked in, then the deep BWOOM with a chrome shimmer on top.
    total = 1.9
    x = np.zeros(int(total * RATE))
    swell = highpass(noise(0.3), 1500) * np.linspace(0.0, 1.0, int(0.3 * RATE)) ** 3
    place(x, swell * 0.5, 0.0)
    boom = sweep(95, 32, 1.5, 0.5) * decay(int(1.5 * RATE), 0.55, 0.004)
    place(x, boom * 1.0, 0.3)
    thump = lowpass(noise(0.25), 400) * decay(int(0.25 * RATE), 0.05)
    place(x, thump * 1.6, 0.3)
    for f in (1318.5, 1975.5, 2637.0):
        shimmer = bell(f, 1.5, 0.7) * (1 + 0.3 * tone(7.0, 1.5))
        place(x, shimmer * 0.12, 0.3)
    return finish(x)


def zone_beat():
    x = tone(1760, 0.09) * decay(int(0.09 * RATE), 0.012, 0.0005)
    x += highpass(noise(0.09), 3000) * decay(int(0.09 * RATE), 0.004, 0.0) * 0.4
    return finish(x, 0.7)


def zone_good():
    x = np.zeros(int(0.45 * RATE))
    place(x, bell(1318.5, 0.4, 0.18), 0.0)
    place(x, bell(1975.5, 0.38, 0.16) * 0.8, 0.04)
    return finish(x, 0.8)


def zone_perfect():
    x = np.zeros(int(0.8 * RATE))
    for i, f in enumerate((1318.5, 1661.2, 1975.5, 2637.0)):
        place(x, bell(f, 0.7, 0.3) * (0.9 - i * 0.12), i * 0.03)
    sparkle = highpass(noise(0.5), 6000) * decay(int(0.5 * RATE), 0.12) * 0.25
    sparkle *= 0.5 + 0.5 * np.sign(tone(23.0, 0.5))
    place(x, sparkle, 0.02)
    return finish(x, 0.89)


def zone_miss():
    n = int(0.38 * RATE)
    t = t_of(0.38)
    freq = 140 - 60 * (t / 0.38)
    saw = 2 * ((np.cumsum(freq) / RATE) % 1.0) - 1
    saw2 = 2 * ((np.cumsum(freq * 1.06) / RATE) % 1.0) - 1
    x = lowpass((saw + saw2) * 0.5, 900) * decay(n, 0.14, 0.003)
    return finish(x, 0.75)


def zone_release():
    seconds = 0.45
    n = int(seconds * RATE)
    env = np.linspace(0.0, 1.0, n) ** 2
    # Noise band rising: a low-passed noise whose cutoff climbs, crudely, in blocks.
    src = noise(seconds)
    x = np.zeros(n)
    blocks = 30
    size = n // blocks + 1
    for b in range(blocks):
        cut = 300 + 5000 * (b / blocks) ** 2
        seg = src[b * size : (b + 1) * size]
        x[b * size : b * size + len(seg)] = highpass(lowpass(seg, cut), cut * 0.3)
    x = x * env + sweep(220, 1400, seconds, 2.0) * env * 0.35
    return finish(x, 0.8, 0.005)


def zone_slam():
    total = 1.6
    x = np.zeros(int(total * RATE))
    crack = highpass(noise(0.08), 2000) * decay(int(0.08 * RATE), 0.015, 0.0)
    place(x, crack * 0.9, 0.0)
    sub = sweep(70, 28, 1.3, 0.4) * decay(int(1.3 * RATE), 0.45, 0.002)
    place(x, sub * 1.2, 0.0)
    body = lowpass(noise(0.4), 600) * decay(int(0.4 * RATE), 0.09)
    place(x, body * 1.4, 0.0)
    ring = bell(523.25, 1.4, 0.5) * 0.25 + bell(784.0, 1.4, 0.45) * 0.18
    place(x, ring, 0.0)
    tail = highpass(noise(1.0), 2500) * np.linspace(1.0, 0.0, int(1.0 * RATE)) ** 2 * 0.15
    place(x, tail, 0.05)
    return finish(x, 0.92)


def zone_charge():
    n = int(0.22 * RATE)
    x = sweep(880, 1320, 0.22, 0.5) * decay(n, 0.07, 0.003)
    x += bell(2640, 0.22, 0.06) * 0.2
    return finish(x, 0.6)


def zone_loss():
    n = int(0.42 * RATE)
    x = sweep(820, 260, 0.42, 0.7) * decay(n, 0.16, 0.003)
    x = lowpass(x + 0.3 * np.sign(x), 2500)
    return finish(x, 0.6)


if __name__ == "__main__":
    for name, make in (("zone_open", zone_open), ("zone_beat", zone_beat),
                       ("zone_good", zone_good), ("zone_perfect", zone_perfect),
                       ("zone_miss", zone_miss), ("zone_release", zone_release),
                       ("zone_slam", zone_slam), ("zone_charge", zone_charge),
                       ("zone_loss", zone_loss)):
        write(name, make())
