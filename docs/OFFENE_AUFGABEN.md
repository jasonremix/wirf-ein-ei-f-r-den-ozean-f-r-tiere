# Offene Aufgaben

Stand: 16.12.2026. Alle Systeme aus dem Briefing sind umgesetzt und getestet (siehe
SYSTEME.md und TESTPROTOKOLL.md). Diese Liste enthält, was außerhalb des Codes noch zu tun
ist, was nur im echten Roblox geprüft werden kann und welche Grenzen bewusst gesetzt sind.

## 1. Vor der Veröffentlichung (nötig)

| # | Aufgabe | Wo | Folge, solange offen |
|---|---|---|---|
| 1 | 9 Gamepässe und 6 Entwicklerprodukte im Creator Dashboard anlegen und die IDs eintragen | `src/shared/Config/Monetization.luau` (alle 15 IDs stehen auf `0`), Liste und Preisvorschläge in SETUP.md §4 | Der Shop zeigt für diese Artikel „noch nicht eingerichtet“. Sonst funktioniert alles, auch ohne Käufe. |
| 2 | Studio-Zugriff auf API-Dienste aktivieren (Game Settings → Security) | Roblox Studio | Ohne Zugriff speichert das Spiel nur temporär und zeigt den Hinweis „Testmodus: Spielstände werden nicht gespeichert“. |
| 3 | Max Players auf **8** setzen (= Anzahl der Inseln, `GameConfig.MaxPlots`) | Game Settings → Places | Bei mehr Plätzen wird der 9. Spieler mit einer Meldung abgewiesen. Das ist sicher, aber unschön. |
| 4 | Spieltest in Studio und auf echten Geräten (siehe §2) | Studio, Handy, Tablet, Konsole | Die Tests laufen ohne die Roblox-Engine (siehe TESTPROTOKOLL.md, „Was die Tests nicht abdecken“). |

## 2. Im echten Roblox prüfen

Die automatischen Tests bilden die Roblox-API nach, aber nicht die Engine selbst. Diese Punkte
müssen einmal von Hand geprüft werden:

* **Darstellung und Bewegung:** Wurfanimation, Kamerafahrt, Landung im Wasser, Tieranimationen,
  Partikel und Beleuchtung je Welt.
* **Steuerung:** Touch (Wurf-Knopf, Kraftmesser, Überlappung mit dem Joystick), Gamepad
  (Auswahl in Menüs, R1/L1 für den Winkel, A/B beim Bauen), ProximityPrompts auf allen Geräten.
* **Oberfläche:** Skalierung auf kleinen Handys (Safe Area, Notch) und auf dem Fernseher
  (Konsole, große Entfernung).
* **Leistung:** Bis zu 8 Inseln mit prozeduralen Gebäuden und Tieren, StreamingEnabled ist aus.
  Bildrate auf schwachen Handys messen; bei Bedarf Detailstufen oder Streaming einführen.
* **Klänge:** Die Effekte nutzen eingebaute Klänge (`rbxasset://sounds/...`). Prüfen, ob alle
  auf jeder Plattform vorhanden sind; sonst eigene IDs in `Sound.Library` eintragen.
* **DataStore unter Last:** Autosave alle 60 s pro Spieler. Die Bestenlisten schreiben höchstens
  einmal pro Minute und Spieler (nur geänderte Werte) und lesen alle 120 s. Mit 8 Spielern sind
  das rechnerisch etwa 40 von 140 Schreibvorgängen pro Minute. Das sollte im Live-Betrieb trotzdem
  einmal in der Developer Console (DataStores) beobachtet werden.
* **Käufe:** Je einen Gamepass und ein Produkt mit echten IDs in Studio testen (Testkäufe sind
  kostenlos).

## 3. Bewusste Grenzen

* **Handel nur auf demselben Server.** Serverübergreifender Handel bräuchte MessagingService
  und eine zweite Sperre. Das ist bewusst nicht umgesetzt, weil es Dupe-Risiken bringt.
* **Kein freier Texteingang.** Es gibt keine Textfelder (Namen von Tieren, Chat-Nachrichten
  usw.), deshalb braucht es keine TextService-Filterung. Wer später Text einbaut, muss ihn
  filtern.
* **Nur Deutsch.** Alle Texte stehen direkt im Code bzw. in der Konfiguration, es gibt keine
  Lokalisierungstabellen.
* **Prozedurale Modelle.** Tiere, Katapulte, Gebäude und Welten bestehen aus Parts, es gibt keine
  Meshes und keine hochgeladenen Animationen. Musik ist ein Sequenzer pro Welt; eigene Musik ist
  optional (`music.assetId`).
* **Bestenlisten sind nicht live.** Sie werden alle 120 s neu gelesen.
* **Events rotieren wöchentlich aus der Konfiguration.** Es gibt kein Live-Ops-Werkzeug, um sie
  ohne Update zu ändern.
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
