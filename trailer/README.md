# Cinematic-Trailer (9:16, 30 s)

Ein Trailer, der komplett aus Code entsteht: Jedes Bild ist eine Funktion der Zeit (`window.seek(t)`),
die 3D-Szenen benutzen die **echten Spielmodelle**, die Musik wird synthetisiert.

| Pfad | Inhalt |
|------|--------|
| `tools/export_models.luau` | exportiert Insel, Katapult, Ozean/Bojen, Eier, Tiere und die Schlüpf-Animation als JSON |
| `cinematic/audio/score.py` | epischer Score (128 BPM, 64 Schläge) + `beats.json` (Takt-Raster) |
| `cinematic/audio/vo/` + `vo.py` | deutsches Voice-Over (ElevenLabs, Stimme „Brian“, Multilingual v2); `vo.py` schneidet die Aufnahmen in Phrasen und legt jede auf ihren Schlag |
| `cinematic/sets/` | three.js-Szenen (`roblox.js` baut die Roblox-Teile, `world.js` Himmel/Ozean/Licht je Welt) |
| `cinematic/film.js` | der Film |
| `cinematic/docs/shotlist.md` | Shot-Liste |

## Neu erzeugen

```bash
# 1. Modelle aus dem Spielcode (im Repo-Hauptordner)
export PATH=$HOME/.cargo/bin:$PATH
for m in world models hatch; do
  lune run tests/run.luau --script trailer/tools/export_models.luau trailer/cinematic/assets/models $m
done

# 2. Musik + Takt-Raster (im Ordner trailer/, motion-reel-Skill nötig)
MOTION_REEL_SKILL=<skill> uv run cinematic/audio/score.py

# 3. Abhängigkeiten und Rendern (im Ordner trailer/)
npm install
node <skill>/scripts/render.mjs --film cinematic --format 9x16 --video-only
uv run cinematic/audio/vo.py
node <skill>/scripts/sfx.mjs cinematic && node <skill>/scripts/mix.mjs cinematic --vo-db 6
```

Die Musik wird unter der Stimme automatisch leiser (Ducking); die Stimme liegt in jeder Phrase
6–21 dB über Musik und Effekten. Das Video hat keine Untertitel.
