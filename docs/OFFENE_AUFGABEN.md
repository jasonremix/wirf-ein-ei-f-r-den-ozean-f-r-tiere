# Offene Aufgaben

Stand: 17.12.2026. Alle Systeme aus dem Briefing sind umgesetzt und getestet (siehe
SYSTEME.md und TESTPROTOKOLL.md). Diese Liste enthält, was außerhalb des Codes noch zu tun
ist, was nur im echten Roblox geprüft werden kann und welche Grenzen bewusst gesetzt sind.

## 1. Vor der Veröffentlichung (nötig)

| # | Aufgabe | Wo | Folge, solange offen |
|---|---|---|---|
| 1 | ~~Gamepässe und Entwicklerprodukte anlegen~~ **erledigt 16.12.2026**: 9 Gamepässe und 6 Produkte per Open Cloud angelegt, IDs eingetragen | `src/shared/Config/Monetization.luau`, Preise in SETUP.md §4 | – |
| 2 | Für Tests **in Studio**: Studio-Zugriff auf API-Dienste aktivieren (Game Settings → Security). Auf den Live-Servern ist der DataStore immer verfügbar | Roblox Studio | Nur in Studio: Ohne Zugriff speichert das Spiel temporär und zeigt „Testmodus: Spielstände werden nicht gespeichert“. |
| 3 | ~~Max. Spieler setzen~~ **erledigt 16.12.2026**: Servergröße 200 = `GameConfig.MaxPlots` (Version 63) | – | – |
| 4 | Spieltest in Studio und auf echten Geräten (siehe §2) | Studio, Handy, Tablet, Konsole | Die Tests laufen ohne die Roblox-Engine (siehe TESTPROTOKOLL.md, „Was die Tests nicht abdecken“). |
| 5 | ~~Abzeichen anlegen~~ **erledigt 17.12.2026**: 5 Abzeichen mit Symbolen per Open Cloud angelegt (im Gratis-Kontingent), IDs eingetragen, Vergabe live seit Version 64 | `src/shared/Config/Badges.luau`, SETUP.md §4 | – |
| 6 | ~~Altes Abzeichen „Willkommen bei GAME ON“ klären~~ **erledigt 17.12.2026**: zu „Willkommen!“ umgebaut (neuer Name, Beschreibung und Symbol per Open Cloud), wird beim Beitritt vergeben (Version 65) | `src/shared/Config/Badges.luau` | – |

## 2. Im echten Roblox prüfen

Die automatischen Tests bilden die Roblox-API nach, aber nicht die Engine selbst. Diese Punkte
müssen einmal von Hand geprüft werden:

* **Darstellung und Bewegung:** Wurfanimation, Kamerafahrt, Landung im Wasser, Tieranimationen,
  Partikel und Beleuchtung je Welt.
* **Schlüpfen und Wegweiser:** Brut-Animation jeder Welt einmal ansehen: Risse auf der Schale,
  Eisblock, Portalring, Lichtsäule ab Legendär. Dann prüfen, ob das Tier gut sichtbar in der
  Schale steht und das Namensschild lesbar ist. Auf dem Handy die große Enthüllung antippen
  (überspringen). Die Pfeile auf der eigenen Insel ablaufen; sie sollten um Gebäude herum zum
  Katapult führen. Die Laternen und Pflanzen am Inselrand dürfen nicht im Weg stehen.
* **Steuerung:** Touch (Wurf-Knopf, Kraftmesser, Überlappung mit dem Joystick), Gamepad
  (Auswahl in Menüs, R1/L1 für den Winkel, A/B beim Bauen), ProximityPrompts auf allen Geräten.
* **Oberfläche:** Skalierung auf kleinen Handys (Safe Area, Notch) und auf dem Fernseher
  (Konsole, große Entfernung).
* **Größere Server:** Seit dem 29.12.2026 hat ein Server 4 Plätze. Wer wieder mehr will, erhöht
  `PlotColumns`/`PlotRows` und die Servergröße zusammen. Dann auf schwachen Handys in einem vollen
  Server Bildrate, Speicher und Netzwerk-Eingang prüfen. Bei Bedarf `StreamingTargetRadius` senken
  oder `GameConfig.Throw.ViewRadius` und `FarPerSecond` verkleinern.
* **Klänge:** Die Effekte nutzen eingebaute Klänge (`rbxasset://sounds/...`). Prüfen, ob alle
  auf jeder Plattform vorhanden sind; sonst eigene IDs in `Sound.Library` eintragen.
* **DataStore unter Last:** Autosave alle 60 s pro Spieler. Die Bestenlisten schreiben höchstens
  einmal pro Minute und Spieler (nur geänderte Werte) und lesen alle 120 s. Mit 4 Spielern bleibt das
  weit unter dem Budget (60 + 10 pro Spieler und Minute).
* **Käufe:** Je einen Gamepass und ein Produkt mit echten IDs in Studio testen (Testkäufe sind
  kostenlos). Im Live-Spiel mit einem zweiten Konto testen, denn das Ersteller-Konto besitzt alle
  Gamepässe automatisch.
* **Abzeichen:** Mit einem zweiten Konto beitreten und einmal werfen. „Willkommen!“ und dann
  „Erster Wurf“ sollten nach wenigen Sekunden erscheinen, als Roblox-Meldung und als Ansage im Spiel. Im Abzeichen-Fenster prüfen,
  ob die Symbole laden und die Knöpfe zum richtigen Menü führen. Die Testumgebung bildet den
  BadgeService nach, nicht den echten Dienst.
* **Effekte auf schwachen Handys:** Konfetti, Abschuss-Staub, Sichtfeld-Impuls und leuchtende
  seltene Eier einmal mit und ohne „Wenig Grafik“ ansehen.
* **Silvester-Feuerwerk:** Ein Server, der vor dem Update gestartet ist, kennt das Event noch
  nicht. Er zeigt weiter den Winterzauber, bis er neu startet. Zum Prüfen einen neuen Server
  betreten: Event-Fenster mit Feuerwerk-Ei, ab und zu Raketen über dem Meer. Mit dem Admin-Knopf
  lässt sich Neujahrs-Glück vorab testen (dichtes Feuerwerk). Zu Neujahr 00:00 MEZ sollte der
  Countdown auf allen Servern gleichzeitig laufen.
* **Admin-Events über mehrere Server:** Einmal ein Admin-Event starten, während ein zweites Konto
  auf einem anderen Server ist. Es sollte dort innerhalb weniger Sekunden erscheinen, spätestens
  nach 30 s. Die Testumgebung bildet MessagingService und MemoryStore nach, nicht die echten
  Dienste.

## 3. Bewusste Grenzen

* **Handel nur auf demselben Server.** Serverübergreifender Handel bräuchte MessagingService
  und eine zweite Sperre. Das ist bewusst nicht umgesetzt, weil es Dupe-Risiken bringt.
* **Kaum freier Texteingang.** Das einzige Textfeld ist die Code-Eingabe. Der Text wird nur
  vom Server mit der Code-Liste verglichen und niemandem angezeigt, deshalb braucht es keine
  TextService-Filterung. Wer später Text einbaut, den andere sehen, muss ihn filtern.
* **Nur Deutsch.** Alle Texte stehen direkt im Code bzw. in der Konfiguration, es gibt keine
  Lokalisierungstabellen.
* **Prozedurale Modelle.** Tiere, Katapulte, Gebäude und Welten bestehen aus Parts, es gibt keine
  Meshes und keine hochgeladenen Animationen. Musik ist ein Sequenzer pro Welt; eigene Musik ist
  optional (`music.assetId`).
* **Bestenlisten sind nicht live.** Sie werden alle 120 s neu gelesen.
* **Wochen-Events rotieren aus der Konfiguration.** Live und ohne Update steuerbar sind nur die
  Wetter-/Admin-Events (Admin-Fenster). Neue Codes brauchen eine neue Version.
* **Neujahr ist fest eingetragen.** Termin und Countdown gelten für 2027
  (`LiveEvents.NewYear`, `Schedule.Fixed`). Für das nächste Jahr Datum und Gruß
  (`Fireworks.countdownText`) anpassen und neu veröffentlichen.
* **Übernahme verwaister Sitzungen nach 75 s.** Wenn ein alter Server nicht mehr antwortet,
  übernimmt der neue nach `GameConfig.SessionForceSteal` Sekunden. Im schlimmsten Fall geht so
  höchstens der Fortschritt seit dem letzten Autosave (60 s) verloren, aber nichts wird
  verdoppelt.

## 4. Mögliche Erweiterungen

* Serverübergreifender Handel und Besuche (MessagingService, TeleportService)
* Lokalisierung (Englisch zuerst)
* Mesh-Modelle und eigene Animationen für seltene Tiere
* Auswertung mit AnalyticsService (Trichter: erster Wurf, erstes Tier, erste Welt, Rebirth)
* Weitere Welten: Die Konfiguration ist dafür vorbereitet (SETUP.md, „Neue Inhalte
  hinzufügen“), das Balancing-Ziel ist im Fortschrittstest festgelegt.
