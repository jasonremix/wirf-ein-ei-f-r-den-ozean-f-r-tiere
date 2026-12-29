# Architektur

„Wirf ein Ei über den Ozean für Tiere!“ ist ein Rojo-Projekt in Luau. Das gesamte Spiel
(Welt, Inseln, Modelle, Oberfläche) wird zur Laufzeit aus Code erzeugt. Es gibt keine
manuell gebauten Teile in Studio. Hochgeladen sind nur die Symbole für Gamepässe, Produkte und
Abzeichen (`assets/store`). Das Abzeichen-Fenster zeigt die Abzeichen-Symbole über ihre
Bild-ID.

## Abbildung in Roblox (default.project.json)

| Ordner        | Roblox-Ort                                         | Inhalt                                        |
|---------------|----------------------------------------------------|-----------------------------------------------|
| `src/shared`  | `ReplicatedStorage.Shared`                         | Konfiguration, reine Logik, Modellfabriken    |
| `src/server`  | `ServerScriptService.Server`                       | `Main` (Script), Services, Domäne, Weltbau    |
| `src/client`  | `StarterPlayer.StarterPlayerScripts.Client`        | `Main` (LocalScript), Kern, UI, Controller    |

`Workspace.StreamingEnabled = true` (Zielradius 1024, Mindestradius 128, `ModelStreamingBehavior = Improved`),
`Gravity = 196.2`. 4 Spieler pro Server; Streaming bleibt an, damit größere Server ohne Umbau gehen.

* Die eigene Insel ist für ihren Besitzer `PersistentPerPlayer` und damit immer geladen
  (Katapult, Bauen, Sammeln). Fremde Inseln streamen atomar, also nie halb.
* Teleports und der Aufschlagpunkt eigener Würfe werden mit `RequestStreamAroundAsync` vorab
  geladen (`src/server/World/Streaming.luau`).
* Fremde Würfe gehen nur an Spieler in Sichtweite (`Network.pushNear`): Nachbarn im Umkreis von
  260 Studs um das Katapult sehen alles. Bis 900 Studs um die Flugbahn gibt es höchstens drei
  Würfe pro Sekunde und Zuschauer (`GameConfig.Throw`).
* Serverweite Fund-Ansagen sind gedrosselt. Geheime und exklusive Funde kommen immer durch.
* Begleiter anderer Spieler erscheinen nur in der Nähe (200 Studs). Bei vielen Spielern zeigt
  jeder weniger Tiere (zusammen etwa 48, mindestens 2 pro Spieler).

## Schichten

```
              ┌─────────────────────────── Client ────────────────────────────┐
              │ UI (Kit, HUD, 17 Menüs, Notify, Fx)  Controller (Katapult,    │
              │        ▲                             Schlüpfen, Wegweiser,    │
              │        │ State.changed               Welt, Wetter, Prompts,   │
              │        │                             Bauen, Haustiere)        │
              │   Core: Net ── State ── Signal ── Anim ── Sound               │
              └────────┬───────────────────────────────▲──────────────────────┘
       RemoteFunction  │ "Request"(aktion, …)          │ RemoteEvent "Push"(art, daten)
              ┌────────▼───────────────────────────────┴──────────────────────┐
              │ Network (Whitelist, Typprüfung, Ratenbegrenzung, pcall)       │
              │ Services: Data, Player, Throw, Island, Inventory, Economy,    │
              │           Trade, Leaderboard, Monetization, Event, World,     │
              │           LiveEvent, BadgeAward, Security                     │
              │ Domäne (reine Funktionen auf Profil-Tabellen):                │
              │   Actions, ThrowActions, EggActions, PetActions,              │
              │   IslandActions, EconomyActions, TradeLogic                   │
              │ Weltbau: WorldBuilder, IslandBuilder                          │
              └────────────────────────────┬──────────────────────────────────┘
                                           │ geteilt (Server berechnet, Client zeigt an)
              ┌────────────────────────────▼──────────────────────────────────┐
              │ Shared: Config (Welten, Tiere, Eier, Katapulte, Gebäude,      │
              │                 Abzeichen, …)                                 │
              │         Logic (Formulas, Stats, Ballistics, Grid, DataSchema, │
              │                RNG, Format, Collection, BadgeRules)           │
              │         Visual (Modellfabriken)                               │
              └───────────────────────────────────────────────────────────────┘
```

### Grundsätze

* **Der Server ist die einzige Wahrheit.** Der Client sendet nur Absichten (Aktion und
  Parameter). Jeder Preis, jede Weite, jede Belohnung und jeder Schlupf wird auf dem Server
  berechnet. Der Client nutzt dieselben Formeln (`Shared.Logic`) nur für die Anzeige.
* **Domäne ohne Roblox-Abhängigkeiten.** Die Module in `src/server/Domain` arbeiten auf
  einfachen Tabellen (Profil und Kontext `ctx = {now, passes, eventBonus, activeEvent, rng,
  dirty, userId}`). Deshalb lassen sie sich direkt testen und simulieren.
* **Services verbinden Domäne und Roblox.** Sie registrieren Netzwerkaktionen, rufen die
  Domäne auf, aktualisieren Weltmodelle und senden Nachrichten.
* **Konfiguration statt Code.** Neue Tiere, Eier, Welten, Katapulte, Kosmetik, Events und
  Produkte entstehen durch Einträge in `src/shared/Config`. Die Tests prüfen jeden Eintrag
  auf Vollständigkeit und Konsistenz.

## Server

### Start (`Main.server.luau`)

Die Services werden in fester Reihenfolge geladen. Danach laufen in derselben Reihenfolge
`Init(registry)` und anschließend `Start()`. Jeder Schritt steht in einem `pcall`.

`Network → EventService → LiveEventService → MonetizationService → DataService → SecurityService → WorldService →
IslandService → ThrowService → InventoryService → EconomyService → TradeService →
LeaderboardService → BadgeAwardService → PlayerService`

`PlayerService` startet zuletzt. Es verarbeitet beitretende Spieler erst, wenn alle anderen
Services bereit sind.

### Netzwerk (`Services/Network.luau`)

* **Eine RemoteFunction** `ReplicatedStorage.Remotes.Request(aktion, …) → {ok, err, data}`.
* **Ein RemoteEvent** `ReplicatedStorage.Remotes.Push(art, daten)` vom Server zum Client.
* Jede Aktion wird mit einer Spezifikation registriert:
  `Network.handle(name, {args = {"string", "int?", …}, rate, burst}, fn)`.
  * Typen: `string` (max. 64 Zeichen), `number` (endlich, kein NaN/∞), `int`, `boolean`,
    `any`, `stringList` (lückenloses Array, max. 64 Einträge).
  * Zu viele Argumente, falsche Typen oder unbekannte Aktionen werden abgelehnt und an den
    `SecurityService` gemeldet.
  * Ratenbegrenzung pro Spieler und Aktion (Token-Bucket), eine globale Grenze pro Sekunde
    und eine Flut-Erkennung mit Kick.
  * Handler laufen in `pcall`. Fehler werden protokolliert, der Client erhält nur eine
    allgemeine Meldung.

**Push-Nachrichten:** `DataFull`, `Data` (gebündelte Teil-Updates, Tiere als Diff unter
`__pets`, verschachtelte Schlüssel wie `island.pending`), `Session`, `Offline`, `Passes`,
`Toast`, `Announce`, `Event`, `Live`, `Collected`, `ThrowCharge`, `ThrowVisual`,
`ThrowCancel`, `TradeRequest`, `TradeUpdate`, `TradeClosed`, `TradeDone`, `Leaderboards`,
`OpenPanel`, `Splash`, `Badge`.

### Daten (`Services/DataService.luau`)

* DataStore `WirfEinEi_PlayerData_v1`, Schlüssel `player_<UserId>`. Gespeichert wird der
  Datensatz `{data, version, savedAt, lock, force, forceAt}`.
* **Sitzungssperre:** Beim Laden setzt `UpdateAsync` `lock = {job = game.JobId, t}`. Hält ein
  anderer Server die Sperre, fordert der neue Server die Freigabe an (`force`). Der alte
  Server speichert beim nächsten Autosave und gibt frei. Bleibt die Antwort
  `SessionForceSteal` Sekunden (75 s) aus, gilt der alte Server als abgestürzt und die
  Sitzung wird übernommen. Ein Server, der seine Sperre verloren hat, überschreibt nie
  wieder und entfernt den Spieler.
* **Migration und Bereinigung:** `DataSchema.prepare` hebt alte Versionen schrittweise an
  (`migrations[v]`), ergänzt fehlende Felder und entfernt ungültige Zahlen.
* **Autosave** alle 60 s (erneuert die Sperre), Speichern beim Verlassen und bei
  `BindToClose`, sofortiges Speichern nach Handel und Echtgeldkauf. Laden und Speichern
  wiederholen bei Fehlern mit Backoff und prüfen das Anfrage-Budget.
* **Replikation:** Geänderte Schlüssel werden markiert (`ctx.dirty(key)`) und alle 0,15 s
  gebündelt gesendet. `receipts`, `likesGiven` und `visitsGiven` bleiben privat.
* **Ohne API-Zugriff** (Studio ohne Freigabe) läuft ein Speicher im Arbeitsspeicher. Der
  Client zeigt dann einen Hinweis an (`Session.mockData`).

### Welt

`WorldService` baut sechs Zonen entlang der X-Achse (Abstand 6000 Studs) mit Hub, Portalen
und VIP-Lounge. Jede Zone ist eine Inselstadt aus 4 × 1 = 4 Plätzen (bis Version 65: 25 × 8 = 200)
(`GameConfig.PlotColumns`, `PlotRows`, `MaxPlots`):

* Reihe 0 liegt an der Küste, die weiteren Reihen dahinter.
* Plätze werden reihenweise von der Mitte aus vergeben (`Layout.plotSlot`).
* Hinter jeder Reihe verläuft ein Steg. Ein Mittelsteg führt zum Hub, der hinter der letzten
  Reihe liegt.
* Die Wurfweite zählt immer ab der Küste (`Layout.landingZ`), egal aus welcher Reihe geworfen
  wird.

`IslandService` baut jede Insel über `IslandBuilder` aus dem Profil, samt Brücke zum Steg
ihrer Reihe. Gebaut
werden Katapult-Plattform, Stationen mit Tieren, Gebäude, Dekorationen, Labor und
Einsammelpunkt. Verlässt der Spieler das Spiel oder wechselt die Welt, wird die Insel neu
gebaut.

### Abzeichen (`Services/BadgeAwardService.luau`)

* Die Abzeichen stehen in `Config/Badges.luau`: Schlüssel, Roblox-ID, Bild-ID, Texte und eine
  Bedingung (`joined`, `throws`, `distance`, `rarity`, `species`, `rebirths` mit Mindestwert).
  `joined` ist mit jedem geladenen Spielstand erfüllt („Willkommen!“ beim Beitritt).
* `Logic/BadgeRules.luau` berechnet Fortschritt und fällige Abzeichen rein aus dem Profil.
  Server und Abzeichen-Fenster nutzen dieselben Zahlen.
* Der Service prüft nach dem Laden und danach jede Sekunde alle geladenen Spieler.
  * Für ein fälliges Abzeichen fragt er `UserHasBadgeAsync`, dann `GetBadgeInfoAsync`
    (`IsEnabled`, 10 Minuten zwischengespeichert), dann `AwardBadgeAsync`. Jede Vergabe läuft in
    einem eigenen Thread mit `pcall`.
  * Erfolg und „schon besessen“ werden in `profile.badges[key] = true` gespeichert. So fragt
    auch ein anderer Server nie doppelt.
  * Nur eine neue Vergabe schickt `Badge` an den Client, der dann feiert.
  * Fehler (deaktiviert, Roblox gestört) werden mit `[Abzeichen]` protokolliert und nach
    60 s erneut versucht. Abzeichen mit ID 0 werden übersprungen.
* Angelegt werden die Abzeichen mit `tools/roblox/badges.py` (siehe SETUP.md).

## Client

* `Main.client.luau` ruft nur `Core/App.start()` auf.
* **Core:**
  * `Net`: Anfragen und Push-Verteilung.
  * `State`: Spiegel der Profildaten mit `changed`-Signal.
  * `Signal`/`Maid`.
  * `Anim`: Tweens über Heartbeat.
  * `Sound`: Effekte und prozeduraler Musik-Sequenzer pro Welt.
* **UI:**
  * `Kit` (Bausteine), `Theme`, `Root` (Ebenen World/HUD/Panels/Popups/Toasts), `HUD`,
    `Notify` (Toasts, Dialoge, Enthüllungen), `Goals`, `Fx` (Konfetti, Funken, Hüpfer,
    fliegende Münzen und Gems; bei „Wenig Grafik“ sparsamer).
  * 17 Menüs unter `UI/Panels`. Jedes Menü beschreibt sich mit `def()`. Das Menüsystem baut
    das Fenster und aktualisiert es, sobald sich beobachtete Schlüssel ändern.
* **Controller:**
  * `Catapult`: Laden, Kraftmesser, Flugbahn-Vorschau, Glücks-Anzeige, Flug, Kamera, Würfe
    anderer Spieler.
  * `Hatch`: Schlüpf-Szene am Landepunkt (Brut-Animation je Welt, Risse, Aufplatzen, Tier in
    der Schale, Namensschild). Rein visuell, das Ergebnis kommt vom Server.
  * `Guide`: Wegweiser-Pfeile und Wurfzone auf der eigenen Insel (nur lokal).
  * `Weather`: Wetter-Effekte der weltweiten Events.
  * `World`: Atmosphäre und Musik pro Zone, Tier-Animationen.
  * `Prompts`: ProximityPrompts.
  * `Pets`: Begleiter folgen dem Spieler.
  * `Build`: Platzieren, Bewegen und Entfernen auf der Insel, für Maus, Touch und Gamepad.
* **Eingabe:**
  * Tastatur und Maus: `F` werfen, `↑/↓` Winkel, `G` bester Winkel, `R` drehen, `B`/`Esc`
    abbrechen.
  * Touch: große Knöpfe, Tippen zum Platzieren.
  * Gamepad: `R2` werfen, `R1/L1` Winkel, `Y` bester Winkel, `A` bestätigen.

## Tests (siehe TESTPROTOKOLL.md)

`tests/run.luau` führt die Spiel-Module unter Lune aus. Die Lune-Roblox-Bibliothek prüft
dabei Eigenschaftsnamen und Enums gegen die echte Reflexionsdatenbank. Drei Ebenen gibt es:

1. **Einheiten:** Konfiguration, Logik, Domäne, Balancing-Simulation.
2. **Client-Rauchtests** (`client_harness.luau`): Die gesamte Oberfläche und alle Controller
   laufen headless, jeder Knopf wird bedient.
3. **Integration** (`integration.luau`): Echter Server und echter Client laufen in einer
   simulierten Roblox-Welt. Dazu gehören ein Instanzbaum wie bei Rojo, virtuelle Zeit, ein
   DataStore mit Roblox-Regeln, Remotes mit Replikationsprüfung und mehrere Server.
