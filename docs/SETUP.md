# Einrichtung und Veröffentlichung

## 1. Werkzeuge

Die Versionen stehen in `rokit.toml`:

| Werkzeug | Version | Zweck |
|---|---|---|
| Rojo | 7.7.1 | Synchronisation mit Roblox Studio, Bau der Place-Datei |
| Lune | 0.11.2 | Tests außerhalb von Studio |
| selene | 0.33.0 | Linter |
| StyLua | 2.7.0 | Formatierung |

```bash
rokit install          # installiert alle vier Werkzeuge (https://github.com/rojo-rbx/rokit)
```

Für Studio zusätzlich das Rojo-Plugin installieren (Studio → Plugins → „Rojo“ im
Creator-Store, Version 7.x).

## 2. Spiel in Studio öffnen

**Variante A – Place-Datei bauen**

```bash
rojo build -o build/WirfEinEi.rbxlx
```

Danach `build/WirfEinEi.rbxlx` in Roblox Studio öffnen.

**Variante B – Live-Synchronisation (für die Entwicklung)**

```bash
rojo serve
```

In Studio eine leere Baseplate öffnen, im Rojo-Plugin „Connect“ wählen und dann Play
drücken. Codeänderungen werden sofort übernommen.

Das Spiel braucht keine weiteren Assets. Welt, Inseln, Tiere und Oberfläche entstehen beim
Start aus Code.

## 3. Veröffentlichen und Datenspeicher

1. **Datei → Auf Roblox veröffentlichen** (DataStores und Gamepässe brauchen eine
   veröffentlichte Erfahrung).
2. **Spieleinstellungen → Sicherheit → „Studio-Zugriff auf API-Dienste aktivieren“**
   einschalten, damit Spielstände auch beim Testen in Studio gespeichert werden.
   Ohne diese Einstellung nutzt der Server automatisch einen temporären Speicher. Im Spiel
   erscheint dann der Hinweis „Testmodus: Spielstände werden nicht gespeichert“.
3. **Spieleinstellungen → Allgemein:**
   * **Max. Spieler = 4.** Jeder Server hat pro Welt 4 Inselplätze (`GameConfig.MaxPlots`,
     Raster `PlotColumns` × `PlotRows` = 4 × 1). Die Einstellung ist seit dem 29.12.2026 per
     Open Cloud gesetzt (`serverSize`, vorher 200). Ist die Servergröße größer als `MaxPlots`,
     werden überzählige Spieler höflich abgewiesen. Für größere Server beide Werte zusammen
     erhöhen. Das Raster bis 25 × 8 = 200 lief bis Version 65 live.
   * Genre und Geräte: Computer, Smartphone, Tablet und Konsole aktivieren. Die Oberfläche
     unterstützt alle vier.
4. **Avatar:** Die Einstellungen aus `default.project.json` (Laufgeschwindigkeit 20, Zoom
   160) werden durch Rojo gesetzt. R15 und R6 funktionieren beide.

## 4. Gamepässe und Entwicklerprodukte

Alle Käufe sind in `src/shared/Config/Monetization.luau` beschrieben. Steht dort `id = 0`,
zeigt der Shop „noch nicht eingerichtet“ an und verkauft nichts.

**Stand 16.12.2026:** Alle 9 Gamepässe und 6 Produkte sind im Spiel (Universe 5740602968)
angelegt, mit Symbolen aus `assets/store/shop/`, und ihre IDs sind eingetragen. Ein
Konfigurationstest prüft, dass keine ID fehlt oder doppelt vorkommt. Die folgenden Schritte
braucht es nur für ein neues Spiel oder neue Artikel.

1. Im **Creator Dashboard → Erfahrung → Monetarisierung** anlegen:

   **Gamepässe**

   | key | Name | Vorgeschlagener Preis (Robux) |
   |---|---|---|
   | `vip` | VIP | 399 |
   | `doubleCoins` | 2x Münzen | 249 |
   | `superLuck` | Super-Glück | 299 |
   | `petStorage` | +150 Tierplätze | 149 |
   | `extraEquip` | +3 Tiere ausrüsten | 349 |
   | `autoCollect` | Auto-Einsammeln | 99 |
   | `autoThrow` | Auto-Wurf | 199 |
   | `fastReload` | Schnelles Nachladen | 149 |
   | `offlinePro` | Offline-Profi | 129 |

   **Entwicklerprodukte**

   | key | Name | Vorgeschlagener Preis (Robux) |
   |---|---|---|
   | `gems_small` | Handvoll Gems | 49 |
   | `gems_medium` | Beutel Gems | 199 |
   | `gems_large` | Truhe Gems | 399 |
   | `gems_huge` | Schatz an Gems | 899 |
   | `coins_pack` | Münzregen | 79 |
   | `luck_pack` | Glücks-Paket | 99 |

2. Die erzeugten IDs bei `id = …` des jeweiligen Eintrags eintragen und erneut
   veröffentlichen.
3. Zum Testen in Studio kann `StudioGrantAllPasses = true` gesetzt werden. Das wirkt nur in
   Studio und gibt alle Gamepässe frei.
4. **Wichtig beim Testen im Live-Spiel:** Roblox legt jeden Gamepass automatisch ins Inventar
   seines Erstellers. Das Konto, das die Pässe angelegt hat, besitzt deshalb alle Pässe, ohne sie
   gekauft zu haben, und sieht im Spiel alles freigeschaltet. Das ist kein Fehler im Spiel. Das
   normale Spielerlebnis lässt sich nur mit einem zweiten Konto prüfen.
5. Alte Gamepässe aus früheren Spielen im selben Universum lassen sich nicht löschen, nur vom
   Verkauf nehmen („DJ PASS“ und „GAME ON PASS“ sind deshalb nicht mehr käuflich).

Die Kaufabwicklung (`MonetizationService`) ist idempotent:

* Jede PurchaseId wird nur einmal gutgeschrieben.
* `PurchaseGranted` wird erst nach erfolgreichem Speichern gemeldet.
* Ein Gamepass-Kauf wirkt sofort, ohne dass der Spieler neu beitreten muss.

### Codes und Admin-Events

* **Codes:** Neue Codes in `src/server/Config/Codes.luau` eintragen und das Spiel neu
  veröffentlichen. Den Hinweistext im Codes-Fenster (z. B. das nächste Like-Ziel) ändert man in
  `GameConfig.Codes.Hint`. Dort darf kein Code stehen, das prüft ein Test.
* **Wer ist Admin?**
  * Der Ersteller des Spiels, bei einem Gruppen-Spiel der Gruppenbesitzer (Rang 255).
  * Weitere Konten über `LiveEvents.Admin.UserIds`.
  * In Studio ist jeder Tester Admin.
* **Event starten:** Im Spiel auf 🛠️ **Admin** tippen, eine Dauer wählen (3 bis 30 Min.) und
  das Event antippen. Es gilt sofort auf allen Servern. „Admin-Event beenden“ stoppt es. Danach
  läuft wieder das automatische Wetter.
* **Einrichtung:** Keine nötig. MessagingService und MemoryStore stehen in veröffentlichten
  Spielen automatisch zur Verfügung. Sind sie nicht erreichbar (z. B. in Studio ohne
  API-Zugriff), gibt es eine Warnung im Output und das Event gilt nur auf dem eigenen Server.
* **Automatisches Wetter anpassen:** `LiveEvents.Schedule.Chance` (Häufigkeit), `weight` je
  Event (Anteil), `duration` (Dauer). Ein Test zeigt die resultierende Häufigkeit pro Tag.

### Abzeichen

**Stand 17.12.2026:** Sechs Abzeichen sind im Spiel angelegt und aktiv: Willkommen!, Erster
Wurf, Kilometer-Wurf, Legendärer Fund, Tier-Sammler, Wiedergeburt. „Willkommen!“ ist das alte
Abzeichen „Willkommen bei GAME ON“ mit neuem Namen, neuer Beschreibung und neuem Symbol, die
anderen fünf sind neu angelegt. Ihre Symbole liegen in
`assets/store/badges/`, ihre IDs und Bild-IDs stehen in `src/shared/Config/Badges.luau`. Ein
Konfigurationstest prüft, dass jede ID eingetragen ist und keine doppelt vorkommt. Vergeben
werden sie nur im veröffentlichten Spiel. Lehnt Roblox ab (z. B. in Studio), steht eine Warnung
im Output und der Server versucht es nach einer Minute erneut.

So kommt ein neues Abzeichen dazu:

1. In `Config/Badges.luau` einen Eintrag mit `id = 0, image = 0` und einer Bedingung (`rule`)
   anlegen.
   * Name höchstens 50 Zeichen.
   * Name und Beschreibung ohne Ziffern, denn Roblox ersetzt sie oft durch „#“. Ein Test prüft
     beides.
2. Das Symbol als PNG mit 512 × 512 Pixeln unter `assets/store/badges/<key>.png` ablegen. Roblox
   schneidet es kreisrund zu, das Wichtige gehört also in die Mitte.
3. `python3 tools/roblox/badges.py --dry` zeigt, was passieren würde. Ohne `--dry` legt das
   Skript die Abzeichen an und trägt `id` und `image` ein. Es ist sicher mehrfach ausführbar:
   Gleichnamige Abzeichen des Spiels werden wiederverwendet.
   * **Kosten:** Pro Spiel und Tag (UTC) sind 5 Abzeichen kostenlos, jedes weitere kostet
     100 Robux. Das Skript legt höchstens 5 auf einmal an und sendet `expectedCost=0`. Ist das
     Kontingent aufgebraucht, lehnt Roblox deshalb ab, statt Robux abzubuchen.
   * **Schlüssel:** ein Open-Cloud-API-Schlüssel für dieses Spiel mit der Berechtigung
     `legacy-universe.badge:manage-and-spend-robux`, in der Umgebungsvariablen
     `ROBLOX_API_KEY`. Name und Beschreibung ändern braucht `legacy-universe.badge:write`, ein
     neues Symbol `legacy-badge:manage`.
   * Alternativ im **Creator Dashboard → Erfahrung → Engagement → Abzeichen** anlegen und
     ID und Bild-ID von Hand eintragen.
4. Für eine neue Art von Bedingung `BadgeRules.progress` und den Typ `RuleKind` ergänzen. Im
   Fenster ordnet `BadgesPanel.Goto` dann einen Knopf zum passenden Menü zu.
5. Das Spiel neu veröffentlichen.

## 5. Musik und Klänge (optional)

* Effekte nutzen eingebaute Roblox-Klänge (`rbxasset://sounds/...`). Eigene Klänge lassen
  sich in `src/client/Core/Sound.luau` unter `Sound.Library` eintragen.
* Musik: Jede Welt hat einen prozeduralen Musik-Sequenzer (Tempo, Tonleiter, Melodie, Bass in
  `Config/Worlds.luau` → `music`). Für eigene, hochgeladene Musik `music.assetId =
  "rbxassetid://<ID>"` setzen; dann wird diese Spur statt des Sequenzers gespielt.

## 6. Entwicklung

```bash
lune run tests/run.luau              # alle Tests (Einheit, Client, Integration, Balancing)
lune run tests/run.luau integration  # nur Specs, deren Dateiname "integration" enthält
selene src                           # Linter
stylua src tests                     # formatieren (zweimal ausführen, dann --check)
stylua --check src tests
rojo build -o build/WirfEinEi.rbxlx  # Place-Datei bauen
```

### Neue Inhalte hinzufügen

| Inhalt | Ort | Hinweise |
|---|---|---|
| Tier | `Config/Animals.luau` → `add(id, name, welt, seltenheit, faktor, aussehen)` | Modell entsteht aus `type`, Farben und Accessoires |
| Ei | `Config/Eggs.luau` → `egg({...})` | Chancen-Pool muss 100 % ergeben (Test prüft das) |
| Katapult | `Config/Catapults.luau` | `upgradeBase`, Leistungswerte; Balancing-Test prüft den Fortschritt |
| Welt | `Config/Worlds.luau` | Biom, Farben, Musik, Freischaltbedingungen |
| Kosmetik | `Config/Cosmetics.luau` | Slot `title`, `trail`, `eggSkin` oder `catapultSkin` |
| Event | `Config/Events.luau` | Wochenrotation, Event-Ei und Marken |
| Code | `src/server/Config/Codes.luau` | nur A–Z/0–9, 3–24 Zeichen; `rewards` = `gems`, `coinSeconds`/`minCoins`, `boosts`; optional `expires` (Unix-Zeit UTC) und `creator`. Danach neu veröffentlichen |
| Wetter-Event | `Config/LiveEvents.luau` | Wirkung `coins`/`luck`/`power`, Dauer, Häufigkeit (`weight`, 0 = nur Admin), Optik `visual` (`rain`, `storm`, `rainbow`, `galaxy`, `gold`) |
| Abzeichen | `Config/Badges.luau` + Symbol in `assets/store/badges/` | Bedingung `joined` (beim Beitritt)/`throws`/`distance`/`rarity`/`species`/`rebirths`; anlegen mit `tools/roblox/badges.py` (§4 Abzeichen) |
| Daten-Feld | `Logic/DataSchema.luau` → `default()` | bei Umbenennungen eine Migration `migrations[v]` ergänzen und `Version` erhöhen |
