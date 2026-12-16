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
