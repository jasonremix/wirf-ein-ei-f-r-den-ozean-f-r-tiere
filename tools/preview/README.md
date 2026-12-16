# Vorschau-Werkzeug

Rendert die prozeduralen Spielmodelle und ganze Welt-Szenen außerhalb von Roblox als PNG, damit
Änderungen an Modellen, Inseln und Landschaft ohne Studio geprüft werden können. Die Darstellung
ist eine Annäherung (gleiche Teile, Farben, Lichtrichtung), kein Ersatz für den Test in Roblox.

```bash
export PATH=$HOME/.cargo/bin:$PATH
# Modelle als Kontaktbogen
lune run tests/run.luau --script tools/preview/export.luau /tmp/m.json models animal:trop_affe,prop:palm
node tools/preview/shot.mjs /tmp/m.json /tmp/m.png "mode=sheet&w=1600&h=900&cols=5"

# Szene einer Welt (Index 1–6, Ausbaustufe) aus mehreren Blickwinkeln
lune run tests/run.luau --script tools/preview/export.luau /tmp/s.json scene 1 3
node tools/preview/shot.mjs /tmp/s.json /tmp/island.png "view=island" /tmp/aerial.png "view=aerial&shadow=260"
```

Blickwinkel: `island`, `throw`, `aerial`, `side`, `hub`, `wide` oder frei mit `cam=x,y,z&at=x,y,z`.
Voraussetzungen: Lune, Node und Playwright mit Chromium; three.js kommt aus `trailer/node_modules`
(`npm install` im Ordner `trailer/`).

## Oberfläche (HUD und Menüs)

`ui-export.luau` startet den echten Client (`App.start()`) im Lune-Client-Harness mit einem
Beispielprofil, emuliert eine Bildschirmgröße samt `UIScale` und schreibt alle GuiObjects als JSON.
`page=ui` zeichnet sie im Browser nach (UDim2, Listen-/Rasterlayouts, Ecken, Konturen, Verläufe,
`TextScaled`). Bilder und 3D-Ansichten erscheinen als farbige Platzhalter.

```bash
# <ausgabe.json> <BreitexHöhe> [touch|mouse] [menu|-|throw|more|reveal] [tab]
lune run tests/run.luau --script tools/preview/ui-export.luau /tmp/ui.json 844x390 touch pets
node tools/preview/shot.mjs /tmp/ui.json /tmp/ui.png "page=ui&w=844&h=390"
```

- Nach `touch`/`mouse` folgt der Name eines Menüs (`pets`, `eggs`, `upgrades`, `worlds`, `shop`, …),
  `-` für nur das HUD, `throw` für die Wurfanzeige, `more` für das ausgeklappte Zusatzmenü,
  `reveal` für eine Enthüllungskarte (Tab = Seltenheit, Standard `legendary`).
- `bg=<pfad.png>` legt ein Szenenbild unter die Oberfläche.
- Die Seite meldet Layoutfehler in der Konsole als `PRÜFUNG:` (shot.mjs gibt sie aus): Elemente, die
  ohne Beschnitt aus einem Fenster ragen, und sich überlappende Texte.
