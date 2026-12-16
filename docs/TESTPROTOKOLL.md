# Testprotokoll

Stand: 16.12.2026. Letzter vollständiger Lauf: **8 Spec-Dateien, 156 bestanden, 0
fehlgeschlagen** (ca. 50 s). selene: 0 Fehler, 0 Warnungen. StyLua: sauber. Rojo-Build:
erfolgreich.

## Ausführen

```bash
lune run tests/run.luau              # alles
lune run tests/run.luau integration  # nur Dateien, deren Name den Filter enthält
selene src
stylua --check src tests
rojo build -o build/WirfEinEi.rbxlx
```

Der Testläufer endet mit Exit-Code 1, wenn ein Test fehlschlägt.

## Testebenen

| Datei | Tests | Ebene | Inhalt |
|---|---:|---|---|
| `logic.spec.luau` | 33 | Einheit | Ballistik, Formeln, Formatierung, Zufall, Raster, Layout, Datenschema und Migration, Wertebereiche |
| `config.spec.luau` | 14 | Einheit | Konsistenz der Konfiguration: 7+ Seltenheiten, 6 Welten in Reihenfolge, gültige Tiere, jedes Welt-Tier aus einem Ei erhältlich, Ei-Chancen ergeben je 100 %, Event-Verweise, Kosten steigen, 7 Tagesbelohnungen, alle Gamepass- und Produkt-IDs eingetragen und eindeutig |
| `domain.spec.luau` | 48 | Domäne | Wurf, Schlüpfen, Tiere, Insel, Wirtschaft und Handel als reine Funktionen auf Profilen |
| `balance.spec.luau` | 2 | Balancing | Jede Weltschwelle ist mit dem besten Katapult der Vorwelt erreichbar; ein neues Katapult ist nicht übermäßig stärker als das alte mit halben Upgrades |
| `zz_progression.spec.luau` | 1 | Balancing | Simulierter Spieler über 160 h: Welten in Reihenfolge, Galaxie zwischen 10 h und 60 h |
| `visual.spec.luau` | 10 | Modelle | Alle Tiere in allen Entwicklungsstufen, Eier mit Skins, Katapulte, Gebäude, Dekorationen, Requisiten und die sechs Welten werden gebaut; Insel synchronisiert Änderungen inkrementell |
| `client.spec.luau` | 21 | Client | Client-Kern, Oberfläche, alle Menüs und Controller headless; jeder Knopf wird bedient; VIP-Chat-Tag |
| `integration.spec.luau` | 27 | Integration | Echter Server und echter Client in einer simulierten Roblox-Welt (siehe unten) |

Die Lune-Roblox-Bibliothek prüft dabei Klassen, Eigenschaftsnamen und Enums gegen die echte
Reflexionsdatenbank. Tippfehler in Eigenschaften fallen also auf.

## Integrationsumgebung (`tests/integration.luau`)

* Instanzbaum wie nach `rojo build`; jeder Server bekommt eigene Module, eigenen Workspace und
  eigene Remotes.
* Virtuelle Zeit: `task.spawn/defer/delay/wait/cancel`, `os.clock/os.time` und
  `GetServerTimeNow` laufen über einen Scheduler. Stunden lassen sich so in Millisekunden
  simulieren.
* Remotes kopieren jeden Wert wie Roblox: Funktionen, Metatabellen, Zyklen, gemischte oder
  lückenhafte Tabellen und Nicht-String-Schlüssel führen zum Fehler.
* DataStore mit Roblox-Regeln (JSON-Rundreise, UTF-8, NaN/inf verboten), gezielte Fehler
  (`failNext`, `failAll`) und Bestenlisten mit sortierten Seiten.
* Mehrere Server teilen sich denselben DataStore. Dazu kommen Serverabsturz, BindToClose,
  Kicks, Freundschaften, Gamepass-Besitz und Produktkäufe.

### Szenarien

| Bereich | Szenario |
|---|---|
| Testumgebung | Remote- und DataStore-Werte wie Roblox · virtuelle Zeit in Reihenfolge |
| Beitritt | neuer Spieler: Profil, Insel, Sitzung und Client-Zustand |
| Werfen | Wurf über den Client-Katapult (Laden, Kraftmesser, Abwurf, Belohnung) · Wurf-Schutz (Entfernung, Nachladezeit, gefälschte Zeitmessung, NaN/inf/999 als Winkel) · Eier werden verbraucht, danach zurück zum kostenlosen Ei |
| Wirtschaft und Insel | Eier kaufen, Upgrade, Station bauen, Tier einsetzen, Einkommen einsammeln über den Client · jeder Spieler bekommt eine Insel, ein voller Server weist höflich ab, freie Inseln werden wiederverwendet · Freunde dürfen mitbauen, Fremde nicht, Bann wirkt sofort |
| Handel | zwei Spieler tauschen Tiere und Gems über die Handels-Oberfläche, beide Stände sofort gespeichert · Änderung im Countdown und Verlassen brechen ab |
| Speichern und Sitzungen | Verlassen → Speichern → neuer Server lädt denselben Stand · Sitzungssperre ohne Datenverlust · schneller Serverwechsel · Migration von Version 1 · Serverabsturz mit verwaister Sperre · DataStore-Fehler mit Wiederholungen · temporärer Speicher ohne DataStore-Zugriff · BindToClose speichert alle · Offline-Einnahmen und tägliche Belohnung über die Zeit |
| Käufe | Entwicklerprodukt wird pro Kauf genau einmal gutgeschrieben · Gamepass wirkt sofort und nach Neubeitritt |
| Sicherheit | ungültige Argumente, unbekannte Aktionen, Ratenbegrenzung · Anfrage-Flut führt zum Kick · Geschwindigkeits-Hack wird zurückgesetzt |
| Mehrspieler | Würfe anderer Spieler und Rettung aus dem Wasser kommen beim Client an |
| Bestenlisten | Rekordwürfe landen in der globalen Bestenliste |
| Oberfläche | alle Menüs öffnen und jeden Knopf bedienen (228 Klicks, rund 37 Aktionsarten): keine ungültige Anfrage, kein Serverfehler, keine Sicherheitsmeldung, danach erfolgreiches Speichern |

## In Phase 6 gefundene und behobene Fehler

| Fehler | Gefunden durch | Behebung |
|---|---|---|
| Nach einem Serverabsturz blieb die Sitzungssperre bis zu 30 min bestehen; der Spieler konnte so lange nicht spielen | Szenario „Serverabsturz“ | Sperre nach 600 s ungültig; antwortet der alte Server nicht, übernimmt der neue nach 75 s (`SessionForceSteal`); Autosave alle 60 s |
| Ein 9. Spieler ohne freie Insel löste Folgefehler im PlayerService aus | Szenario „voller Server“ | Höflicher Kick mit Meldung, PlayerService bricht früh ab |
| Verzögerter CharacterAdded-Handler griff auf eine zerstörte Spielfigur bzw. einen bereits gegangenen Spieler zu | Szenario „voller Server“ | Prüfung von `player.Parent` und `character.Parent` vor der Arbeit |
| Testläufer: echte `task.delay`-Aufräumarbeiten aus den Client-Tests liefen nach der Auswertung auf bereits zurückgesetzter Oberfläche und brachten Lune zum Absturz (Exit-Code blieb 0) | Vollständiger Lauf | Testläufer beendet den Prozess direkt nach der Auswertung. Das Spiel selbst ist nicht betroffen. |

Zusätzlich angepasst: Positionen der Spielfigur werden über `CFrame.Position` gelesen. Das ist
in Roblox gleichwertig, in der Testumgebung aber zuverlässig. Fehler aus früheren Phasen stehen
in der Git-Historie (Commits „Phase 2“ bis „Phase 5“).

## Was die Tests nicht abdecken

* Die Roblox-Engine selbst: Physik, Rendering, Netzwerklatenz, echte Eingabegeräte
* Den echten DataStore-Dienst (Budgets, Drosselung) und den echten MarketplaceService
* Wie sich das Spiel anfühlt (Tempo, Lesbarkeit, Spaß)

Diese Punkte stehen als Prüfliste in OFFENE_AUFGABEN.md §2.
