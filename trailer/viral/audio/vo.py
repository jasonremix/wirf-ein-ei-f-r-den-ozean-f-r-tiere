# /// script
# dependencies = ["numpy", "scipy", "soundfile"]
# ///
"""German voice-over for the viral cut: one ElevenLabs read (voice "Brian", Multilingual v2, via
Composio) with 0.9 s breaks between the lines, cut at those breaks and landed on its beats.
Writes audio/vo.wav (48 kHz, film length); mix.mjs ducks the music under it.

  uv run viral/audio/vo.py      (take: audio/vo/take_viral.mp3; beats are TRAILER beats, -16 here)
"""
import json, subprocess
from pathlib import Path

import numpy as np
import soundfile as sf
from scipy.signal import butter, sosfilt

HERE = Path(__file__).parent
VO = HERE / 'vo'
FILM = HERE.parent
SR = 48000
DUR = json.loads((FILM / 'film.json').read_text())['duration']
GRID = json.loads((FILM / 'beats.json').read_text())
PERIOD, OFFSET = GRID['period'], GRID['offset']
beat = lambda u: OFFSET + u * PERIOD


def load(name, tempo=1.0):
    af = ['-af', f'atempo={tempo}'] if tempo != 1.0 else []
    raw = subprocess.run(['ffmpeg', '-v', 'error', '-i', str(VO / name), *af, '-ac', '1', '-ar', str(SR), '-f', 'f32le', '-'],
                         check=True, capture_output=True).stdout
    return np.frombuffer(raw, dtype=np.float32).astype(np.float64)


def phrases(x, thresh_db=-35.0, gap_s=0.07, min_s=0.08):
    """Speech spans [(start, end)] in seconds, split where the 10 ms RMS stays under thresh_db for gap_s."""
    hop = SR // 100
    n = len(x) // hop
    rms = np.sqrt(np.mean(x[: n * hop].reshape(n, hop) ** 2, axis=1) + 1e-12)
    on = 20 * np.log10(rms / rms.max()) > thresh_db
    gap = int(round(gap_s * 100))
    spans, i = [], 0
    while i < n:
        if not on[i]:
            i += 1
            continue
        j = i
        while j < n and (on[j] or on[j:j + gap].any()):
            j += 1
        if (j - i) / 100 >= min_s:
            spans.append((i / 100, j / 100))
        i = j
    return spans


def cut(x, a, b, pre=0.03, post=0.14):
    s, e = max(0, int((a - pre) * SR)), min(len(x), int((b + post) * SR))
    seg = x[s:e].copy()
    f = int(0.012 * SR)
    seg[:f] *= np.linspace(0, 1, f)
    t = int(post * SR)
    seg[-t:] *= np.linspace(1, 0, t) ** 2
    return seg, pre  # pre = how far the speech onset sits into the clip


# the script in reading order, with the trailer beat each line's first syllable lands on
SHIFT = 16
SCRIPT = [
    ('Wie weit fliegt dieses Ei?', 16.25),
    ('Drei!', 21, 1.15), ('Zwei!', 22, 1.15), ('Eins!', 23.06, 1.15),  # read a touch faster: each must fit its beat
    ('Je weiter es fliegt, desto mehr Glück!', 24.7),
    ('Was schlüpft da wohl?', 32.3),
    ('Göttlich!', 36.25),
    ('Ein Sonnen-Phönix!', 38.35),
    ('Achtundsiebzig Tiere …', 44.1),
    ('in sechs Welten!', 48.15),
    ('Vom Eis bis in die Galaxie!', 51.9, 1.08),  # "Galaxie" lands on the galaxy cut, a breath before the end card
    ('Wie weit schaffst du es?', 56.25),
    ('Spiel jetzt auf Roblox!', 59.3),
]

take = load('take_viral.mp3')
spans = phrases(take, gap_s=0.45)
assert len(spans) == len(SCRIPT), f'expected {len(SCRIPT)} phrases in the take, found {len(spans)}: {spans}'

hp = butter(2, 90, 'highpass', fs=SR, output='sos')
out = np.zeros(int(DUR * SR) + SR)
prev_end = 0.0
print(f'{"beat":>6} {"start":>7} {"end":>7} {"gap":>6}  phrase')
fast = {}
for (text, ut, *tempo), (a, b) in zip(SCRIPT, spans):
    u = ut - SHIFT
    k = tempo[0] if tempo else 1.0
    if k not in fast:
        fast[k] = take if k == 1.0 else load('take_viral.mp3', k)
    seg, pre = cut(fast[k], a / k, b / k, post=0.14 if k == 1.0 else 0.06)
    seg = sosfilt(hp, seg)
    loud = seg[np.abs(seg) > 0.02 * np.abs(seg).max()]
    seg *= 0.12 / np.sqrt(np.mean(loud ** 2))
    t0 = beat(u) - pre
    s = int(round(t0 * SR))
    out[s:s + len(seg)] += seg
    end = t0 + len(seg) / SR
    gap = beat(u) - prev_end
    print(f'{ut:6.2f} {beat(u):7.3f} {end:7.3f} {gap:6.2f}  {text}  ({(b - a) / k:.2f} s)' + ('   <-- OVERLAP' if gap < -0.03 else ''))
    prev_end = end
assert prev_end <= DUR - 0.4, f'voice runs to {prev_end:.2f} s: leave the end a breath'
out = out[: int(DUR * SR)]
out *= 10 ** (-3 / 20) / np.abs(out).max()
sf.write(HERE / 'vo.wav', np.stack([out, out], axis=1).astype(np.float32), SR, subtype='FLOAT')
print(f'-> {HERE / "vo.wav"}  ({len(SCRIPT)} phrases, voice until {prev_end:.2f} s of {DUR} s)')
