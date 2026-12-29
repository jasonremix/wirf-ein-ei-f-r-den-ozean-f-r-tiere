# /// script
# requires-python = ">=3.10"
# dependencies = ["librosa>=0.10", "numpy", "scipy", "soundfile"]
# ///
"""Score for the viral cut (v2): the cinematic trailer's score (cinematic/audio/score.py) with one
section more. After the world montage the Silvester event gets its own 8 beats (fireworks), then the
end card. The viral film plays beats 16-72 (26.25 s); this writes only that window.

    MOTION_REEL_SKILL=<skill> uv run viral/audio/score.py

128 BPM, 4/4, 72 beats = 33.75 s, D minor, ends on D major (the picardy third under the end card).

    hook   b0-8    taiko + braam hits, low string ostinato starts
    rise   b8-23   ostinato opens up, taiko pattern, snare roll + riser (the catapult charges)
    breath b23-24  silence, a reversed cymbal pulls into the drop
    drop   b24-32  launch: half-time drums, heroic horn motif (the egg flies over the ocean)
    hatch  b32-36  drums out, heartbeat taiko, choir swells (the egg cracks)
    reveal b36-48  burst hit, soaring melody (the rare animal)
    lift   b48-56  driving eighths, world montage, snare roll into the fireworks
    fire   b56-64  (viral only) burst on Dm, eighths again, bell sparkles like rockets, roll into the end
    end    b64-72  final hit on D major, bells, ring out
"""
import json
import os
import sys
from pathlib import Path

import numpy as np
import soundfile as sf
from scipy import signal


def _skill_dir():
    if os.environ.get("MOTION_REEL_SKILL"):
        return Path(os.environ["MOTION_REEL_SKILL"])
    found = sorted((Path.home() / ".claude/plugins").glob("**/skills/motion-reel/scripts/dsp.py"))
    if found:
        return found[-1].parent.parent
    sys.exit("set MOTION_REEL_SKILL to the folder that holds the motion-reel SKILL.md")


SKILL = _skill_dir()
sys.path.insert(0, str(SKILL / "scripts"))
import dsp  # noqa: E402
from dsp import SR, Bus, adsr, crash, filt, hz, kick, measure_beats, pad_chord, peq, reverb_ir, riser, saw, \
    sidechain, sub_drop, sweep_filter, tvec  # noqa: E402

HERE = Path(__file__).resolve().parent
FILM = HERE.parent
BPM = 128
BEAT = 60 / BPM
NB = 72
DUR = NB * BEAT  # 33.75 s
CUT = 16  # the viral film starts on beat 16
N = int(SR * DUR)
dsp.seed(20261216)


def R():
    return dsp.rng


def T(b):
    return b * BEAT


# ---------------------------------------------------------------- instruments

def taiko(pitch=1.0, length=1.5):
    """Big low drum: a pitch-dropping membrane, a stick slap and a skin rumble."""
    n = int(length * SR)
    t = tvec(n)
    f = 50 * pitch + 75 * pitch * np.exp(-t / 0.03) + 16 * np.exp(-t / 0.25)
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.55)
    body += 0.3 * np.sin(2 * np.pi * np.cumsum(f * 1.59) / SR) * np.exp(-t / 0.16)
    skin = filt(R().standard_normal(n), "bandpass", [110, 1400]) * np.exp(-t / 0.05) * 0.8
    slap = filt(R().standard_normal(n), "highpass", 2400) * np.exp(-t / 0.005) * 0.3
    return np.tanh(1.7 * (body + skin + slap)) * (1 - np.exp(-t / 0.0007))


def ensemble(make, count=3, spread=0.012, width=0.6):
    """Several players hitting together: tiny timing, pitch and pan spreads -> stereo (2, n)."""
    sigs = []
    for _ in range(count):
        d = int(R().uniform(0, spread) * SR)
        x = make(R().uniform(0.94, 1.06))
        sigs.append((d, x, R().uniform(-width, width)))
    n = max(d + len(x) for d, x, _ in sigs)
    out = np.zeros((2, n))
    for d, x, p in sigs:
        a = (p + 1) / 2
        out[0, d:d + len(x)] += x * np.sqrt(1 - a)
        out[1, d:d + len(x)] += x * np.sqrt(a)
    return out / count ** 0.5


def snare(length=0.6):
    n = int(length * SR)
    t = tvec(n)
    x = filt(R().standard_normal(n), "bandpass", [1100, 7500]) * np.exp(-t / 0.12)
    x += 0.6 * np.sin(2 * np.pi * 182 * t) * np.exp(-t / 0.05) + 0.3 * np.sin(2 * np.pi * 330 * t) * np.exp(-t / 0.03)
    return np.tanh(1.3 * x) * (1 - np.exp(-t / 0.0005))


def tick():
    n = int(0.05 * SR)
    t = tvec(n)
    return filt(R().standard_normal(n), "highpass", 6000) * np.exp(-t / 0.008)


def braam(notes, length, peak=2600, attack=0.025):
    """The trailer horn: a wall of detuned saws, its filter blooming then closing, saturated."""
    n = int(length * SR)
    t = tvec(n)
    L, Rr = np.zeros(n), np.zeros(n)
    voices = 7
    for ni, note in enumerate(notes):
        f = hz(note)
        for v in range(voices):
            cents = (v - 3) / 3 * 24
            x = saw(f * 2 ** (cents / 1200), n, phase0=R().uniform())
            p = 0.5 + 0.45 * ((v + ni) % 2 * 2 - 1) * (abs(v - 3) / 3)
            L += x * np.sqrt(1 - p)
            Rr += x * np.sqrt(p)
    fc = 160 + peak * (1 - np.exp(-t / 0.09)) * np.exp(-t / max(length * 0.45, 0.2))
    st = np.stack([sweep_filter(L, fc, "lowpass", 0.9), sweep_filter(Rr, fc, "lowpass", 0.9)])
    st /= (len(notes) * voices) ** 0.5
    return np.tanh(2.4 * st) * adsr(n, attack, 0.9, 0.55, 0.5)


def spic(note, length=0.12, cutoff=1800):
    """Spiccato string section note (the ostinato)."""
    n = int(length * SR)
    f = hz(note)
    x = saw(f, n, R().uniform()) + saw(f * 1.004, n, R().uniform()) + 0.5 * saw(f * 2 * 0.998, n, R().uniform())
    x = filt(x, "lowpass", cutoff)
    return x * adsr(n, 0.004, 0.05, 0.45, 0.04) / 2.2


def horn(note, length, bright=2200):
    """Brass lead: three saws, a filter that blooms on the attack, delayed vibrato."""
    n = int(length * SR)
    t = tvec(n)
    vib = 1 + 0.005 * np.sin(2 * np.pi * 5.3 * t) * np.clip((t - 0.2) / 0.25, 0, 1)
    fv = hz(note) * vib
    x = saw(fv, n, R().uniform()) + saw(fv * 1.003, n, R().uniform()) + saw(fv * 0.997, n, R().uniform())
    fc = 280 + bright * (1 - np.exp(-t / 0.06)) * (0.7 + 0.3 * np.exp(-t / 0.35))
    x = sweep_filter(x, fc, "lowpass", 0.85)
    return np.tanh(1.4 * x / 3) * adsr(n, 0.035, 0.3, 0.8, min(0.15, length * 0.3))


def choir(notes, length, attack=0.4, release=0.6):
    """'Aah' pad: detuned saws through vowel formants."""
    st = pad_chord(notes, length, 3800, attack=attack, release=release, voices=5, detune=0.07)
    out = []
    for ch in st:
        ch = peq(ch, 760, 10, 2.4)
        ch = peq(ch, 1150, 7, 3.0)
        ch = peq(ch, 2900, 4, 3.0)
        out.append(filt(ch, "lowpass", 4200))
    return np.stack(out) * 0.6


def bell(note, length=2.2):
    n = int(length * SR)
    t = tvec(n)
    f = hz(note)
    x = sum(a * np.sin(2 * np.pi * f * m * t) * np.exp(-t / d)
            for m, a, d in ((1, 1.0, 1.4), (2.0, 0.45, 0.8), (2.76, 0.35, 0.6), (5.4, 0.2, 0.3), (8.93, 0.1, 0.15)))
    return x * (1 - np.exp(-t / 0.001)) / 2


def sub(note, length):
    n = int(length * SR)
    t = tvec(n)
    f = hz(note)
    x = np.sin(2 * np.pi * f * t) + 0.6 * saw(f, n) * 0.5
    return np.tanh(1.5 * filt(x, "lowpass", 600)) * adsr(n, 0.004, 0.15, 0.8, 0.04)


# ---------------------------------------------------------------- harmony (beat, chord name)
CH = {
    "Dm": (["D3", "A3", "D4", "F4"], "D"), "Bb": (["Bb2", "F3", "Bb3", "D4"], "Bb"), "F": (["F3", "A3", "C4", "F4"], "F"),
    "C": (["C3", "G3", "C4", "E4"], "C"), "Gm": (["G2", "D3", "G3", "Bb3"], "G"), "A": (["A2", "E3", "A3", "C#4"], "A"),
    "D": (["D3", "A3", "D4", "F#4"], "D"),
}
HARMONY = [(0, "Dm"), (12, "Bb"), (16, "F"), (20, "C"), (24, "Dm"), (28, "Bb"), (32, "Gm"), (36, "Dm"),
           (40, "Bb"), (44, "C"), (48, "Bb"), (50, "C"), (52, "Dm"), (54, "A"),
           (56, "Dm"), (58, "Bb"), (60, "Gm"), (62, "A"), (64, "D")]
ROOT_MIDI = {"D": 50, "Bb": 46, "F": 41, "C": 48, "G": 43, "A": 45}  # string ostinato root (D3 region)


def chord_at(b):
    cur = HARMONY[0][1]
    for hb, name in HARMONY:
        if b >= hb:
            cur = name
    return cur


def nn(m):
    return dsp.note_name(int(m))


def main():
    drums, perc, bass, strings, brass, pads, fx = (Bus(DUR, BPM) for _ in range(7))
    kicks = []

    def boom(b, g=1.0, chord=None, braam_len=3.2, sub_len=1.6):
        perc.add(ensemble(lambda p: taiko(0.82 * p), 4, 0.016), b, 1.0 * g)
        drums.add(kick(), b, 0.75 * g)
        drums.add(sub_drop(sub_len, 64, 28), b, 0.35 * g)
        if chord:
            brass.add(braam(chord, braam_len), b, 0.55 * g)

    # ---- hook b0-8: two big hits, the ostinato already running underneath
    boom(0, 1.0, ["D2", "A2", "D3"])
    perc.add(ensemble(taiko, 2), 2, 0.55)
    boom(4, 0.95, ["Bb1", "F2", "D3"])
    for b, g in ((6, 0.5), (6.5, 0.35), (7, 0.55), (7.25, 0.4), (7.5, 0.6), (7.75, 0.7)):
        perc.add(ensemble(lambda p: taiko(1.15 * p, 0.9), 2), b, g)
    fx.add(crash(1.2)[::-1] * 0.8, 0, 0.22, at=T(8) - 1.2)

    # ---- string ostinato: 16ths on the chord root, everywhere except the breath and the hatch hush
    pattern = [0, 0, 12, 0, 0, 0, 12, 0, 0, 0, 12, 7, 0, 7, 12, 10]
    for s in range(NB * 4):
        b = s / 4
        if 23 <= b < 24 or b >= 65:
            continue
        name = chord_at(b)
        root = ROOT_MIDI[CH[name][1]] if CH[name][1] in ROOT_MIDI else 50
        if root > 50:
            root -= 12
        step = pattern[s % 16]
        if name in ("Dm", "Gm") and step == 10:
            step = 10
        elif step == 10:
            step = 7
        note = nn(root + step)
        # brightness: closed in the hook, opens through the rise, full in the drop
        if b < 8:
            cut, g = 900, 0.10
        elif b < 23:
            k = (b - 8) / 15
            cut, g = 900 * (4.2 ** k), 0.10 + 0.12 * k
        elif 32 <= b < 36:
            cut, g = 1400, 0.11
        elif b >= 48:
            cut, g = 4200, 0.3
        else:
            cut, g = 3600, 0.24
        acc = 1.0 if s % 4 == 0 else 0.62
        strings.add(spic(note, BEAT / 4 * 0.9, cut), b, g * acc, pan=-0.25 if s % 2 else 0.25)
        if b >= 24 and not (32 <= b < 36):  # octave double in the big sections
            strings.add(spic(nn(root + step + 12), BEAT / 4 * 0.9, cut), b, g * acc * 0.45, pan=0.3 if s % 2 else -0.3)

    # ---- rise b8-23: taiko pattern, horns swell on each chord, roll + riser into the breath
    for bar in range(2, 6):
        B = bar * 4
        k = (bar - 2) / 3
        for pos, g in ((0, 1.0), (1.5, 0.55), (2, 0.85), (3, 0.5), (3.5, 0.6)):
            if B + pos >= 23:
                continue
            perc.add(ensemble(taiko, 3), B + pos, (0.5 + 0.3 * k) * g)
        drums.add(kick(), B, 0.6 + 0.2 * k)
    for b in np.arange(16, 23, 0.5):
        drums.add(tick(), b + 0.25, 0.10, pan=0.3)
    for i, b in enumerate(np.arange(19, 23, 0.25)):
        drums.add(snare(0.3), b, 0.08 + 0.34 * (i / 16) ** 1.6, pan=-0.1)
    fx.add(riser(T(7)), 16, 0.3)
    for b in (8, 12, 16, 20):
        notes, _ = CH[chord_at(b)]
        pads.add(choir([nn(dsp.midi(x) + 12) for x in notes[1:]], T(4) + 0.2, attack=0.6), b, 0.3 + 0.03 * (b - 8) / 4)
        length = T(3) if b == 20 else T(4) + 0.1
        brass.add(horn(nn(dsp.midi(notes[0]) + 12), length, 1200 + 150 * (b - 8) / 4), b, 0.18, pan=-0.2)
        brass.add(horn(nn(dsp.midi(notes[0]) + 19), length, 1200), b, 0.12, pan=0.2)
    # the breath: a reversed cymbal pulls into the drop
    rc = crash(1.0)[::-1]
    fx.add(rc * np.linspace(0.2, 1, len(rc)), 0, 0.35, at=T(24) - 1.0 + 0.05 * BEAT)

    # ---- drop b24-32 and reveal b36-48: half-time groove
    def groove_bar(B, big=1.0):
        perc.add(ensemble(taiko, 4), B, 0.95 * big)
        drums.add(kick(), B, 1.0 * big)
        kicks.append(T(B))
        perc.add(ensemble(taiko, 2), B + 1.5, 0.5 * big)
        drums.add(snare(), B + 2, 0.55 * big, pan=0.05)
        perc.add(ensemble(taiko, 3), B + 2, 0.6 * big)
        drums.add(kick(), B + 2, 0.7 * big)
        kicks.append(T(B + 2))
        perc.add(ensemble(lambda p: taiko(1.2 * p, 0.8), 2), B + 3, 0.4 * big)
        perc.add(ensemble(lambda p: taiko(1.3 * p, 0.8), 2), B + 3.5, 0.45 * big)
        for h in np.arange(0, 4, 0.5):
            drums.add(tick(), B + h + 0.25, 0.09, pan=0.3)

    boom(24, 1.0, ["D2", "A2", "D3", "F3"])
    fx.add(crash(2.0), 24, 0.32)
    for B in (24, 28):
        groove_bar(B)
    # ---- hatch b32-36: hush. Heartbeat taiko, the choir swells, a high string tremolo
    for b, g in ((32, 0.6), (32.75, 0.35), (33, 0.6), (33.75, 0.35), (34, 0.65), (34.75, 0.4), (35, 0.7),
                 (35.5, 0.5), (35.75, 0.6)):
        perc.add(ensemble(lambda p: taiko(0.95 * p, 1.0), 2), b, g)
    pads.add(choir(["G3", "D4", "G4", "Bb4"], T(4) + 0.1, attack=1.2, release=0.1), 32, 0.42)
    for s in range(16):
        strings.add(spic("D6" if s % 2 else "A5", BEAT / 4 * 0.95, 5000), 32 + s / 4, 0.03 + 0.06 * s / 16, pan=0.35)
    fx.add(riser(T(4)), 32, 0.24)
    # burst b36
    boom(36, 1.1, ["D2", "A2", "D3", "A3"], braam_len=3.6)
    fx.add(crash(2.4), 36, 0.4)
    for B in (36, 40, 44):
        groove_bar(B, 1.0 if B != 36 else 1.05)

    # ---- lift b48-56: driving eighths for the world montage, every 2 beats a new world
    for b in np.arange(48, 56, 0.5):
        big = (b % 2 == 0)
        perc.add(ensemble(taiko, 3 if big else 2), b, 1.0 if big else 0.55)
        if big:
            drums.add(kick(), b, 0.9)
            kicks.append(T(b))
            fx.add(crash(0.9), b, 0.12)
        drums.add(tick(), b + 0.25, 0.1, pan=0.3)
    for b in (49, 51, 53):
        drums.add(snare(), b, 0.5)
    for i, b in enumerate(np.arange(54, 56, 0.125)):
        drums.add(snare(0.25), b, 0.1 + 0.4 * (i / 16) ** 1.4, pan=-0.05)
    fx.add(riser(T(4)), 52, 0.28)

    # ---- fire b56-64 (viral only): the Silvester event. A burst on the downbeat, the driving eighths
    # again, and bell sparkles running up each chord like rockets bursting; a roll into the end
    boom(56, 1.05, ["D2", "A2", "D3", "F3"], braam_len=2.6)
    fx.add(crash(2.0), 56, 0.34)
    for b in np.arange(56, 64, 0.5):
        big = (b % 2 == 0)
        perc.add(ensemble(taiko, 3 if big else 2), b, 1.0 if big else 0.55)
        if big:
            drums.add(kick(), b, 0.9)
            kicks.append(T(b))
            fx.add(crash(0.9), b, 0.12)
        drums.add(tick(), b + 0.25, 0.1, pan=0.3)
    for b in (57, 59, 61):
        drums.add(snare(), b, 0.5)
    for i, b in enumerate(np.arange(62, 64, 0.125)):
        drums.add(snare(0.25), b, 0.1 + 0.4 * (i / 16) ** 1.4, pan=-0.05)
    fx.add(riser(T(4)), 60, 0.28)
    for B in (56, 58, 60, 62):
        tones = [dsp.midi(x) for x in CH[chord_at(B)][0][1:]]
        for j, m in enumerate(tones + [tones[0] + 12]):
            fx.add(bell(nn(m + 24), 1.4), B + 0.5 + j * 0.25, 0.085 + 0.015 * j, pan=-0.35 + 0.23 * j)

    # ---- end b64-72: the final hit on D major, bells, ring out
    boom(64, 1.15, ["D2", "A2", "D3", "F#3"], braam_len=4.5, sub_len=2.2)
    fx.add(crash(3.2), 64, 0.42)
    pads.add(choir(["D4", "F#4", "A4", "D5"], T(8) + 0.3, attack=0.05, release=2.0), 64, 0.6)
    for j, (nt, b) in enumerate((("D6", 64.5), ("A5", 65), ("F#5", 65.5), ("A5", 66), ("D6", 66.5), ("F#6", 67.5))):
        fx.add(bell(nt, 2.6), b, 0.16 - 0.012 * j, pan=0.3 if j % 2 else -0.3)
    perc.add(ensemble(taiko, 3), 68, 0.4)
    perc.add(ensemble(taiko, 3), 70, 0.3)

    # ---- pads + horns: chord beds through drop / reveal / lift
    for i, (hb, name) in enumerate(HARMONY):
        if hb < 24 or hb >= 64:
            continue
        end = HARMONY[i + 1][0] if i + 1 < len(HARMONY) else 64
        notes, _ = CH[name]
        if hb == 32:
            continue  # the hatch choir is above
        pads.add(choir([nn(dsp.midi(x) + 12) for x in notes], T(end - hb) + 0.15, attack=0.12), hb, 0.34)
        bass_root = nn({"D": 38, "Bb": 34, "F": 41, "C": 36, "G": 43, "A": 45}[CH[name][1]] - 12 + 12)
        for e in np.arange(hb, end, 0.5):
            bass.add(sub(bass_root, BEAT / 2 * 0.9), e, 0.36 if e % 1 else 0.45)

    # ---- the hero motif (horns, doubled an octave down)
    motif = [
        # drop: the egg flies
        ("D4", 24, 1), ("A4", 25, 1.5), ("G4", 26.5, 0.5), ("A4", 27, 1),
        ("Bb4", 28, 1.5), ("A4", 29.5, 0.5), ("G4", 30, 1), ("F4", 31, 0.5), ("E4", 31.5, 0.5),
        # reveal: it soars
        ("D5", 36, 2), ("F5", 38, 1), ("E5", 39, 1),
        ("D5", 40, 1.5), ("C5", 41.5, 0.5), ("D5", 42, 1), ("F5", 43, 1),
        ("G5", 44, 2), ("E5", 46, 1), ("C5", 47, 1),
        # lift: one step per world
        ("F5", 48, 1), ("D5", 49, 1), ("G5", 50, 1), ("E5", 51, 1), ("A5", 52, 2),
        ("A4", 54, 0.5), ("C#5", 54.5, 0.5), ("E5", 55, 1),
        # fire: the motif climbs again under the rockets
        ("D5", 56, 1), ("F5", 57, 1), ("A5", 58, 1.5), ("G5", 59.5, 0.5),
        ("G5", 60, 1), ("Bb5", 61, 1), ("A5", 62, 0.5), ("C#5", 62.5, 0.5), ("E5", 63, 1),
        # end: home, on the major third
        ("F#5", 64, 4),
    ]
    for nt, b, d in motif:
        L = T(d) * 0.96
        brass.add(horn(nt, L, 2600), b, 0.3, pan=0.12)
        brass.add(horn(nn(dsp.midi(nt) - 12), L, 1800), b, 0.22, pan=-0.12)
    brass.add(horn("D4", T(4), 1600), 64, 0.2)

    # ---- mix
    pump = sidechain(kicks, bass.x.shape[1], 0.4, 0.12)
    hall = reverb_ir(2.6, 0.75, seed_=7)

    def wet(x, amt):
        w = np.stack([signal.fftconvolve(x[c], hall[c])[: x.shape[1]] for c in range(2)])
        return x + amt * w

    music = wet(strings.x * 0.9 + brass.x * 0.85 + pads.x * 0.7, 0.45) * pump[None, :]
    hits = wet(perc.x, 0.28)
    bed = drums.x * 0.7 + hits * 0.85 + bass.x * pump[None, :] * 0.7 + music + wet(fx.x, 0.3) * 0.8
    bed = np.stack([filt(ch, "highpass", 34) for ch in bed])
    # the breath: silence b23 -> 23.6 (only the reversed cymbal pulls in after it)
    a, b = int(T(23) * SR), int((T(24) - 1.0 + 0.05 * BEAT) * SR)
    tail = int(0.04 * SR)
    g = np.ones(bed.shape[1])
    g[a:a + tail] = np.linspace(1, 0, tail)
    g[a + tail:int(T(24) * SR)] = 0
    keep = wet(fx.x, 0.3)[:, b:int(T(24) * SR)] * 0.8
    bed *= g[None, :]
    bed[:, b:int(T(24) * SR)] += keep
    bed = bed[:, :N]
    c0 = int(round(T(CUT) * SR))
    bed = bed[:, c0:]
    fade = int(1.2 * SR)
    bed[:, -fade:] *= np.linspace(1, 0, fade) ** 1.5
    bed *= 10 ** (-3 / 20) / (np.abs(bed).max() + 1e-9)
    sf.write(HERE / "music.wav", bed.T, SR, subtype="PCM_24")
    if os.environ.get("STEMS"):  # debugging aid: every bus on its own
        (HERE / "stems").mkdir(exist_ok=True)
        for name, bus in (("drums", drums), ("perc", perc), ("bass", bass), ("strings", strings), ("brass", brass),
                          ("pads", pads), ("fx", fx)):
            x = bus.x[:, :N]
            sf.write(HERE / "stems" / f"{name}.wav", (x / (np.abs(x).max() + 1e-9) * 0.7).T, SR, subtype="PCM_16")

    # ---- the grid, measured on the drums + taiko + ostinato stems
    src = (drums.x + perc.x * 0.6 + strings.x * 2)[:, c0:N].mean(axis=0).astype(np.float32)
    grid = measure_beats(src, SR, BPM, n_beats=NB - CUT + 1)
    grid["designed_bpm"] = BPM
    grid["downbeats"] = grid["beats"][::4]
    grid["sections"] = [{"name": n, "beat": b - CUT} for n, b in (("rise", 16), ("breath", 23), ("drop", 24),
                                                                  ("hatch", 32), ("reveal", 36), ("lift", 48),
                                                                  ("fire", 56), ("end", 64))]
    mono = bed.mean(axis=0)
    bar_s = grid["period"] * 4
    grid["bar_energy"] = [round(float(np.sqrt(np.mean(mono[int(i * bar_s * SR):int((i + 1) * bar_s * SR)] ** 2) + 1e-12)), 4)
                          for i in range((NB - CUT) // 4)]
    grid["duration"] = DUR - T(CUT)
    grid["source"] = "viral/audio/score.py (the trailer score + a fireworks section), beats 16-72, grid on drum+string stems"
    (FILM / "beats.json").write_text(json.dumps(grid, indent=1))
    print(f"beats: {grid['bpm']} bpm (designed {BPM}), offset {grid['offset'] * 1000:.1f} ms, "
          f"{grid['fit_inliers']}/{len(grid['detected'])} inliers, rms {grid['fit_residual_ms']} ms")
    print("bar energy:", grid["bar_energy"])


if __name__ == "__main__":
    main()
