# Spielseite auf Roblox

Material für die Spielseite (Creator Hub bzw. Open Cloud).

| Datei | Verwendung | Format |
|---|---|---|
| `icon.png` | Spielsymbol | 512 × 512 |
| `thumbnail.png` | Vorschaubild auf der Spielseite | 1920 × 1080 (16:9) |
| `shop/<key>.png` | Symbole der 9 Gamepässe und 6 Entwicklerprodukte, Dateiname = `key` in `Config/Monetization.luau` | 512 × 512 |
| `badges/<key>.png` | Symbole der 6 Abzeichen, Dateiname = `key` in `Config/Badges.luau` | 512 × 512 |

Spielsymbol und Vorschaubild wurden mit einem KI-Bildmodell (MiniMax image-01) erzeugt und
danach nur zugeschnitten bzw. skaliert. Dasselbe gilt für die Abzeichen-Symbole: Sie wurden auf
den Medaillenkreis zugeschnitten, weil Roblox Abzeichen kreisrund anzeigt.

Alle Symbole sind auf Roblox hochgeladen und ihre IDs eingetragen. Neue Abzeichen legt
`tools/roblox/badges.py` samt Symbol an (siehe docs/SETUP.md, §4 Abzeichen).

## Name

WIRF EIN EI ÜBER DEN OZEAN FÜR TIERE!

## Beschreibung

Wirf Eier mit deinem Katapult so weit du kannst über den Ozean! Wo sie landen, schlüpfen Tiere.

Baue deine eigene Insel aus und sammle Münzen. Reise durch sechs Welten: Tropen, Eis, Dschungel, Vulkan, Himmel und Galaxie.

Verbessere dein Katapult, entwickle deine Tiere und tausche mit Freunden!

Hinweis: Eine längere Fassung mit Emojis und Zahlen hat der Roblox-Textfilter komplett durch
„#“ ersetzt. Diese schlichte Fassung kommt unverändert durch.
