#!/usr/bin/env python3
"""Generate the 3D client's two background loops in code (no samples, so CC0 by construction):
  hall.ogg   — calm guild hall: plucked lute arpeggios (Karplus-Strong) over a soft pad, 78 bpm
  battle.ogg — the field: same harmony, faster arpeggio, low strings and a frame-drum pulse, 112 bpm
Both loop seamlessly (whole bars; the reverb tail is wrapped back to the start).
Usage: python3 tools/make_music.py   → godot/assets/audio/{hall,battle}.ogg  (needs numpy + ffmpeg)
"""
import subprocess, numpy as np
from pathlib import Path

SR = 44100
OUT = Path(__file__).resolve().parent.parent / "godot" / "assets" / "audio"
# vi–IV–I–V in C (Am F C G) twice, then a lift (Dm G C Am…): warm, "adventurer's guild"
PROG = [("A", "m"), ("F", ""), ("C", ""), ("G", ""), ("A", "m"), ("F", ""), ("D", "m"), ("G", "")]
NOTE = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def freq(midi):
    return 440.0 * 2 ** ((midi - 69) / 12)


def chord(root, kind, octave=4):
    r = 12 * (octave + 1) + NOTE[root]
    return [r, r + (3 if kind == "m" else 4), r + 7, r + 12]


def pluck(f, dur, bright=0.5, seed=0):
    """Karplus-Strong string: noise burst through a damped delay line."""
    n = int(SR * dur)
    p = max(2, int(SR / f))
    rng = np.random.default_rng(seed)
    buf = rng.uniform(-1, 1, p)
    out = np.empty(n)
    damp = 0.996 - (1 - bright) * 0.004
    for i in range(n):
        v = buf[i % p]
        out[i] = v
        buf[i % p] = damp * 0.5 * (v + buf[(i + 1) % p])
    return out * np.linspace(1, 0.6, n)


def pad(fs, dur):
    t = np.arange(int(SR * dur)) / SR
    s = sum(np.sin(2 * np.pi * f * t) + 0.3 * np.sin(2 * np.pi * f * 2.003 * t) for f in fs)
    env = np.minimum(1, t / 0.6) * np.minimum(1, (dur - t) / 0.6)
    return s * env / len(fs)


def drum(dur, low=True):
    t = np.arange(int(SR * dur)) / SR
    f = 70 if low else 140
    return np.sin(2 * np.pi * f * t * (1 - 0.4 * t)) * np.exp(-t * (9 if low else 18))


def reverb(x, wet=0.25):
    out = x.copy()
    for d, g in ((0.031, 0.5), (0.047, 0.4), (0.071, 0.33), (0.113, 0.25), (0.167, 0.18)):
        k = int(d * SR)
        out[k:] += g * wet * x[:-k]
    return out


def render(bpm, notes_per_beat, battle):
    beat = 60 / bpm
    bar = 4 * beat
    total = np.zeros(int(SR * bar * len(PROG) * 2) + SR * 2)
    seed = 0
    for rep in range(2):
        for b, (root, kind) in enumerate(PROG):
            t0 = (rep * len(PROG) + b) * bar
            c = chord(root, kind)
            # pad / low strings
            p = pad([freq(m - 12) for m in c[:3]], bar) * (0.18 if not battle else 0.22)
            i0 = int(t0 * SR)
            total[i0:i0 + len(p)] += p
            # arpeggio
            pattern = [0, 1, 2, 3, 2, 1, 2, 3] if not battle else [0, 2, 1, 3, 2, 3, 1, 2]
            steps = int(4 * notes_per_beat)
            for s in range(steps):
                m = c[pattern[s % len(pattern)]] + (12 if battle and s % 8 == 7 else 0)
                seed += 1
                tone = pluck(freq(m), beat * 2.5, 0.65 if battle else 0.5, seed) * (0.28 if s % 4 == 0 else 0.2)
                j = int((t0 + s * beat / notes_per_beat) * SR)
                total[j:j + len(tone)] += tone[: len(total) - j]
            if battle:   # frame drum: boom on 1 and 3, tap on the off-beats
                for k in range(8):
                    d = drum(0.4, low=k % 4 == 0) * (0.5 if k % 4 == 0 else 0.18)
                    j = int((t0 + k * beat / 2) * SR)
                    total[j:j + len(d)] += d
    loop_len = int(SR * bar * len(PROG) * 2)
    total = reverb(total)
    total[: len(total) - loop_len] += total[loop_len:]   # wrap the tail: seamless loop
    total = total[:loop_len]
    return total / np.max(np.abs(total)) * 0.7


def save(name, x):
    OUT.mkdir(parents=True, exist_ok=True)
    pcm = (np.clip(x, -1, 1) * 32767).astype("<i2").tobytes()
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "s16le", "-ar", str(SR), "-ac", "1", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "5", str(OUT / f"{name}.ogg")], input=pcm, check=True)
    print(name, f"{len(x) / SR:.1f}s")


if __name__ == "__main__":
    save("hall", render(78, 2, False))
    save("battle", render(112, 2, True))
