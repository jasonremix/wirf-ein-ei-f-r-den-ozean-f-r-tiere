# WIRF EIN EI ÜBER DEN OZEAN FÜR TIERE! – Cinematic-Trailer: Shot-Liste

30 s · 128 BPM · 64 Schläge · Format 9:16 (1080×1920, 60 fps)
Musik: eigener epischer Score (`audio/score.py`: Taiko, Braam-Hörner, Streicher-Ostinato, Chor, Helden-Motiv, Schluss in D-Dur) · kein Voice-over · Text Deutsch

Alles Gezeigte sind **echte Spielmodelle**, direkt aus dem Luau-Code exportiert (`tools/export_models.luau`):
Insel mit Katapult und Gebäuden (IslandBuilder), Ozean mit Distanzbojen und Inselchen (WorldBuilder),
Eier und Tiere (EggModels/AnimalModels), die Schlüpf-Animation Bild für Bild aus `Hatch.play`, Farben/Licht je Welt aus `Worlds.luau`.
Keine erfundenen Menüs oder Bildschirme. Schriften: Fredoka One (wie im Spiel) für Titel, Montserrat ExtraBold für kleine Zeilen. Akzentfarbe: das Orange der Tropenwelt (`#FF8A3D`).

Zeit = 0,012 s + Schlag × 0,4686 s

| # | Schläge | Zeit | Shot | Im Bild (Quelle) | Bewegung | Übergang | Ton (Hits) |
|---|---------|------|------|------------------|----------|----------|------------|
| 1 | 0–4 | 0,0–1,9 | **Hook: Das Ei fliegt** | Ei „Strand-Ei“ (`egg_strand`) rast mit weißer Spur dicht an der Kamera vorbei übers türkise Meer, Bojen darunter (`world_tropical.json`). Text knallt rein: **WIRF EIN EI** | Kamera jagt dem Ei nach, leichtes Rollen; Wörter springen einzeln (Feder-Animation) | Ei zieht nach oben aus dem Bild | Taiko + Braam auf 0, Whoosh |
| 2 | 4–8 | 1,9–3,8 | **Der Ozean** | Kamera schwenkt hoch: weiter Ozean mit den echten Distanzbojen und Inselchen bis zum Horizont. Text: **ÜBER DEN OZEAN** | Kranfahrt nach oben, Horizont kippt gerade | Wischblende: der Horizont gleitet nach unten, die Insel kommt von oben | Taiko + Braam auf 4, Trommelwirbel in 8 |
| 3 | 8–12 | 3,8–5,6 | **Deine Insel** | Luftaufnahme deiner Insel: Leuchtturm, Palmen, Tier-Station, Fackeln, Steg mit Laternen, Katapult (`IslandBuilder`). Text: **BAU DEINE INSEL** | Sinkflug (Log-Zoom) auf die Insel zu | Kamera fliegt über den Steg auf das Katapult | Impact auf 8 |
| 4 | 12–16 | 5,6–7,5 | **Das Katapult** | Holz-Katapult in Nahaufnahme, Ei liegt in der Schale. Text: **WÄHLE DEIN EI** | Langsame Kreisfahrt um das Katapult | harter Schnitt auf 16 | Thud auf 12, Klick |
| 5 | 16–23 | 7,5–10,8 | **Spannen** | Der Arm zieht zurück (echte Lade-Animation), Kamera tief hinter dem Katapult Richtung Meer. Text: **ZIELEN …** (16) **SPANNEN …** (20) | Langsamer Push-in auf das Ei, leichtes Zittern ab 20 | Schlag 23: alles hält an, Bild dunkelt am Rand ab (die Stille in der Musik) | Riser 16→23, Ticks |
| 6 | 24–28 | 11,3–13,1 | **ABSCHUSS!** | Arm schnellt nach vorn (echte Schwung-Animation 0,16 s), Ei fliegt mit Spur übers Meer | Kamera folgt dem Ei wie im Spiel (Verfolgerkamera), Bojen ziehen unten durch | – | Impact + Whoosh auf 24 |
| 7 | 28–32 | 13,1–15,0 | **Weite = Glück** | Ei überfliegt die Bojen „100,0 m“ → „250,0 m“ → „500,0 m“ (echte Beschriftungen). Große Zahl zählt mit: **512 m**, darunter **JE WEITER, DESTO MEHR GLÜCK** | Kamera hängt sich seitlich an, Zahl tickt hoch | Ei taucht ins Wasser: Spritzer (echte Splash-Animation) | Ticks pro Boje, Splash auf 32 |
| 8 | 32–36 | 15,0–16,9 | **Es schlüpft …** | Echte Schlüpf-Animation „Wellen-Schaukeln“: Schale taucht auf, leuchtende Risse wachsen (`hatch_egg_strand.json`) | Langsamer Push-in, Herzschlag | – | Knacks auf 33 / 34 / 35, Chor schwillt an |
| 9 | 36–40 | 16,9–18,8 | **AUFPLATZEN** | Lichtblitz, Splitter, Lichtsäule – der **Sonnen-Phönix** springt aus der Schale. Text knallt: **FÜR TIERE!** | Kamera umkreist den Phönix, kleiner Shake | – | Großer Impact auf 36 (1. von 2 Blitzen) |
| 10 | 40–44 | 18,8–20,6 | **Göttlich!** | Phönix steht in der Schale, Strahlen dahinter. Name **SONNEN-PHÖNIX**, Seltenheit **GÖTTLICH** in Türkis (`#7FFFF4`), Badge **NEU!** | Langsame Drehung, Typo kommt von unten | – | Glocke auf 40, Pop auf 41 |
| 11 | 44–48 | 20,6–22,5 | **Sammeln** | Zwei echte Tiere im Wechsel: Strandkrabbe (gewöhnlich) → Phönix. Text: **78 TIERE ZU ENTDECKEN** | Push-in | Weiß-Wisch nach oben in die erste Welt | Pop pro Tier |
| 12 | 48–50 | 22,5–23,4 | **Welt: Eiskönigreich** | Ei im Eisblock („Eis-Zittern“), platzt auf 49: **Frostdrache**. Oben: **6 WELTEN**, unten Weltname | Schneller Push-in | Schnitt auf dem Taiko-Schlag | Impact klein auf 48, Knall auf 49 |
| 13 | 50–52 | 23,4–24,4 | **Welt: Himmelskönigreich** | „Wolken-Schweben“, platzt auf 51: **Sonnen-Einhorn** | Kamera kippt nach oben | Schnitt | wie oben |
| 14 | 52–54 | 24,4–25,3 | **Welt: Vulkaninsel** | „Lava-Kochen“ im roten Meer, platzt auf 53: **Lavadrache** | Kamera schiebt seitlich | Schnitt | wie oben |
| 15 | 54–56 | 25,3–26,3 | **Welt: Galaxie-Ozean** | „Sternen-Portal“ unter Sternenhimmel, platzt auf 55: **Sternendrache** | Kamera dreht um das Portal | Trommelwirbel; der Portalring wächst und wird zur Endkarte | Riser 52→56 |
| 16 | 56–64 | 26,3–30,0 | **Endkarte** | Deine Insel im Abendlicht, abgedunkelt. Das echte Spiel-Icon (`assets/icon.png`) springt rein, darunter der volle Titel **WIRF EIN EI ÜBER DEN OZEAN FÜR TIERE!** Buchstabe für Buchstabe; auf 60: **JETZT AUF ROBLOX SPIELEN** | Icon federt, Titel kaskadiert, ruhiger Schwebe-Zoom | Steht bis zum Ende (3,7 s) | Großer Impact auf 56 (2. Blitz), Glocken, Ausklang D-Dur |

Format: nur 9:16. Text sitzt im sicheren Bereich (oben 250 px, unten 430 px frei für TikTok/Shorts/Reels-Bedienelemente).

Längste Strecke ohne neues Ereignis: Schläge 16–20 (1,9 s).

Hinweis zum Titel: Der Spielname wird über den Trailer verteilt erzählt – **WIRF EIN EI** (Hook) → **ÜBER DEN OZEAN** → **FÜR TIERE!** (beim Schlüpfen) – und auf der Endkarte komplett gezeigt.
