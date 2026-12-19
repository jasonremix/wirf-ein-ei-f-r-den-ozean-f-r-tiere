# /// script
# dependencies = ["numpy", "scipy", "soundfile"]
# ///
"""German voice-over: cut the ElevenLabs takes into phrases at silences and land each phrase's
speech onset on its beat. Writes audio/vo.wav (48 kHz, film length); mix.mjs ducks the music under it.

  uv run cinematic/audio/vo.py
Takes (audio/vo/): take_brian.mp3 = the whole script in one read (voice "Brian", Multilingual v2),
w_himmel / w_vulkan / w_galaxie.mp3 = the world names, read on their own so each lands on its cut.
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


# the script, in reading order, with the beat each phrase's first syllable lands on
SCRIPT = [
    ('Wirf ein Ei …', 1),             # WIRF / EIN EI spring in on 0
    ('über den Ozean!', 4),
    ('Bau deine Insel.', 8.5),
    ('Wähle dein Ei.', 12.5),
    ('Zielen …', 16),
    ('Spannen …', 20),
    ('Und los!', 22.6),               # into the breath before the release: the launch impact answers it on 24
    ('Je weiter, desto mehr Glück!', 28),
    ('Für Tiere!', 37.5),             # once the burst impact has rung out
    ('Ein göttlicher Sonnen-Phönix!', 40),
    ('Achtundsiebzig Tiere!', 44.4),
    ('Sechs Welten!', 48),            # on the ice cut
    (None, None),                     # "Himmel! Vulkan! Galaxie!" in the take runs together: the single reads below
    ('Jetzt auf Roblox spielen!', 58.5),  # with the call-to-action pill
]
# (file, text, beat, tempo): the stressed single "Himmel!" runs 1.1 s, so it is read 1.15x and
# "Vulkan!" lands a quarter beat after its cut to keep the two apart
WORLDS = [('w_himmel.mp3', 'Himmel!', 50, 1.15), ('w_vulkan.mp3', 'Vulkan!', 52.25, 1.0), ('w_galaxie.mp3', 'Galaxie!', 54, 1.0)]

take = load('take_brian.mp3')
spans = phrases(take)
assert len(spans) == len(SCRIPT), f'expected {len(SCRIPT)} phrases in the take, found {len(spans)}: {spans}'

clips = []  # (text, beat, samples, onset offset)
for (text, u), (a, b) in zip(SCRIPT, spans):
    if text is None:
        continue
    seg, pre = cut(take, a, b)
    clips.append((text, u, seg, pre))
for name, text, u, tempo in WORLDS:
    x = load(name, tempo)
    sp = phrases(x)
    a, b = sp[0][0], sp[-1][1]
    seg, pre = cut(x, a, b, post=0.08)
    clips.append((text, u, seg, pre))
clips.sort(key=lambda c: c[1])

# even level phrase to phrase (speech RMS), a little low end out, then one peak normalisation
hp = butter(2, 90, 'highpass', fs=SR, output='sos')
out = np.zeros(int(DUR * SR) + SR)
prev_end = 0.0
print(f'{"beat":>6} {"start":>7} {"end":>7} {"gap":>6}  phrase')
for text, u, seg, pre in clips:
    seg = sosfilt(hp, seg)
    loud = seg[np.abs(seg) > 0.02 * np.abs(seg).max()]
    seg *= 0.12 / np.sqrt(np.mean(loud ** 2))
    t0 = beat(u) - pre
    s = int(round(t0 * SR))
    out[s:s + len(seg)] += seg
    end = t0 + len(seg) / SR
    gap = beat(u) - prev_end
    print(f'{u:6.2f} {beat(u):7.3f} {end:7.3f} {gap:6.2f}  {text}' + ('   <-- OVERLAP' if gap < -0.03 else ''))
    prev_end = end
assert prev_end <= DUR - 1.0, f'voice runs to {prev_end:.2f} s: leave the end card its last second'
out = out[: int(DUR * SR)]
out *= 10 ** (-3 / 20) / np.abs(out).max()
sf.write(HERE / 'vo.wav', np.stack([out, out], axis=1).astype(np.float32), SR, subtype='FLOAT')
print(f'-> {HERE / "vo.wav"}  ({len(clips)} phrases, voice until {prev_end:.2f} s of {DUR} s)')
