# WIRF EIN EI ÜBER DEN OZEAN FÜR TIERE!

Ein Roblox-Tycoon-Simulator: Du wirfst Eier mit dem Katapult so weit wie möglich über den
Ozean. Wo sie landen, schlüpfen Tiere. Mit ihnen baust du deine eigene Insel aus, verdienst
passiv Münzen und arbeitest dich durch sechs Welten bis in den Galaxie-Ozean.

## Inhalt

* **Werfen:** 12 Katapulte, 5 Upgrades, aufladbarer Kraftmesser, sichtbare Flugbahn. Die
  Weite wird auf dem Server geprüft, die Belohnung hängt von der Weite ab, dazu Rekorde und
  Level. Ein Glücks-Multiplikator (🍀 ×N) zeigt beim Aufladen, wie viel Glück der Wurf
  bringt. Weitere Würfe geben mehr Glück.
* **Schlüpfen:** Das Ei landet im Wasser, wackelt, bekommt leuchtende Risse und platzt auf.
  Dann springt das Tier heraus. Jede Welt hat ihre eigene Brut-Animation. Seltenere Tiere
  sorgen für mehr Spannung (Lichtsäule ab Legendär). Neue Arten und sehr seltene Funde
  bekommen eine große Enthüllung mit „NEU!“, Einkommen, Glück und Konfetti.
* **Wegweiser:** Weiße Pfeile führen Einsteiger um das Baufeld herum zum Katapult. Ein
  Kreis markiert die Wurfzone.
* **Tiere:** 78 Tiere in 9 Seltenheiten, 22 Eier (18 Welt-Eier, 4 Event-Eier). Jedes Tier hat
  eine eindeutige ID. Inventar, Einsetzen auf der Insel, passives Einkommen, Entwicklung in 3
  Stufen, Sperren und Löschen.
* **Insel:** eigene Insel pro Spieler mit Stationen, 6 Gebäuden, 21 Dekorationen und 7
  Erweiterungen. Dazu Besuche, Likes, Zugriff für alle, Freunde oder niemanden, Bann-Liste.
* **Welten:** Tropisches Paradies, Eiskönigreich, Wilder Dschungel, Vulkaninsel,
  Himmelskönigreich und Galaxie-Ozean, jeweils mit eigener Umgebung, Musik, Eiern und Tieren.
* **Wirtschaft:** Münzen, Gems, Rebirth-Punkte, Offline-Einnahmen, Boosts. Alles wird auf dem
  Server berechnet.
* **Mehrspieler:** Handel mit Countdown und Bestätigung, 4 globale Bestenlisten, Schutz gegen
  Dupes und Exploits.
* **Extras:** tägliche Belohnungen, wöchentliche Events, Rebirth mit Perks, 29 Kosmetika,
  9 Gamepässe, VIP, Erfolge und Ziele.
* **Codes:** einlösbare Codes (einmal pro Spieler, optional mit Ablaufdatum und Creator-Name).
  Die Liste liegt nur auf dem Server.
* **Weltweites Wetter und Admin-Events:** Münzregen (Münzen ×3), Rückenwind-Sturm, Regenbogen
  (Glück ×5), Galaxie-Nacht (Glück ×100) und der Admin-exklusive Goldrausch (Münzen ×10). Sie
  laufen auf allen Servern gleichzeitig, automatisch nach Zeitplan oder per Knopfdruck des
  Besitzers.
* **Silvester-Feuerwerk (29.12.2026–4.1.2027):** Raketen sammeln, Feuerwerk-Ei mit drei
  Glückstieren, Code `SILVESTER2026`, Feuerwerk über dem Meer und zu Neujahr ein Countdown
  mit einer Stunde Neujahrs-Glück (Glück ×10, Münzen ×2).
* **Oberfläche:** für PC, Handy, Tablet und Konsole (Maus, Touch, Gamepad).

## Schnellstart

```bash
rokit install                        # Rojo, Lune, selene, StyLua (Versionen in rokit.toml)
rojo build -o build/WirfEinEi.rbxlx  # Place-Datei bauen und in Roblox Studio öffnen
```

Oder für die Entwicklung `rojo serve` starten und in Studio mit dem Rojo-Plugin verbinden.
Das Spiel braucht keine hochgeladenen Assets. Vor der Veröffentlichung die Schritte in
[docs/SETUP.md](docs/SETUP.md) erledigen (API-Zugriff, Max Players 8, Gamepass-IDs).

## Tests

```bash
lune run tests/run.luau   # 179 Tests: Einheit, Domäne, Balancing, Modelle, Client, Integration
selene src
stylua --check src tests
```

## Aufbau

```
src/shared   → ReplicatedStorage.Shared       Konfiguration, reine Logik, Modellfabriken
src/server   → ServerScriptService.Server     Services (Daten, Netzwerk, Wurf, Insel, Handel …)
src/client   → StarterPlayerScripts.Client    Controller und komplette Oberfläche
tests        → Lune-Testläufer, Client-Harness, Integrationsumgebung, Specs
docs         → Dokumentation
```

## Dokumentation

| Dokument | Inhalt |
|---|---|
| [docs/SYSTEME.md](docs/SYSTEME.md) | Alle Systeme nach den Abschnitten des Briefings |
| [docs/ARCHITEKTUR.md](docs/ARCHITEKTUR.md) | Schichten, Startreihenfolge, Netzwerk, Datenhaltung, Client |
| [docs/BALANCING.md](docs/BALANCING.md) | Formeln, Kosten, Fortschritts-Simulation, Anpassung |
| [docs/SETUP.md](docs/SETUP.md) | Werkzeuge, Studio, Veröffentlichung, Gamepässe, neue Inhalte |
| [docs/TESTPROTOKOLL.md](docs/TESTPROTOKOLL.md) | Testebenen, Szenarien, gefundene Fehler |
| [docs/OFFENE_AUFGABEN.md](docs/OFFENE_AUFGABEN.md) | Was vor dem Start noch zu tun ist und was bewusst fehlt |
