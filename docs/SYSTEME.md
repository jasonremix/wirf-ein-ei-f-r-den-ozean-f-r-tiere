# Implementierte Systeme

Diese Übersicht folgt den Abschnitten des Projekt-Briefings. Jede Funktion ist serverseitig
umgesetzt, über die Oberfläche bedienbar und durch Tests abgedeckt (siehe TESTPROTOKOLL.md).

## 1. Kern-Gameplay: Eier werfen

* **Katapult:** Jede Insel hat eine Katapult-Plattform. Jedes Katapult ist ein eigenes Modell
  mit schwingendem Arm und Ei-Schale.
  * 12 Katapulte, zwei pro Welt, vom Holzkatapult bis zum Quasar-Werfer.
  * 5 Upgrades pro Katapult: Spannkraft, Nachladen, Glück, Münzbonus, Aerodynamik.
* **Ablauf:**
  1. Laden (`F`/`R2`/Knopf). Der Server prüft Nähe zum Katapult, Nachladezeit und Eiervorrat.
  2. Ein Kraftmesser schwingt (Periode 1,6 s, Maximum bei 0,8 s).
  3. Mit `↑/↓` wird der Winkel eingestellt, „bester Winkel“ (`G`) setzt ihn automatisch.
  4. Eine Flugbahn-Vorschau mit 22 Punkten zeigt den Wurf, Wind ist sichtbar.
  5. Abwurf: Der Arm schwingt, das Ei fliegt sichtbar über den Ozean (Kamera folgt) und
     landet mit Platschen.
  6. Schlüpfen am Landepunkt (`Controllers/Hatch`): Das Ei taucht auf, wackelt und bekommt
     leuchtende Risse in der Farbe der Seltenheit. Dann platzt es auf (Splitter, Blitz,
     Partikel) und das Tier springt heraus. Es steht in der unteren Schalenhälfte auf dem Wasser,
     mit einem Namensschild (Name, Seltenheit, „NEU!“, eigenes Wurfglück). Die Kamera bleibt
     dabei nah am Ei.
* **Brut-Animation je Welt** (Seltenheit bestimmt die Spannung, `GameConfig.hatchDelay`:
  1,15 s bei Gewöhnlich bis 2,6 s bei Geheim; ab Legendär zusätzlich eine Lichtsäule):

  | Welt | Animation | Besonderheit |
  |---|---|---|
  | Tropisches Paradies | Wellen-Schaukeln | Blasen, Wasserfontäne |
  | Eiskönigreich | Eis-Zittern | Ei steckt im Eisblock, Eissplitter |
  | Wilder Dschungel | Blätter-Wirbel | dreht sich immer schneller, Blätter |
  | Vulkaninsel | Lava-Kochen | glüht rot auf, hüpft, Feuer |
  | Himmelskönigreich | Wolken-Schweben | schwebt auf Wolken hoch und plumpst zurück |
  | Galaxie-Ozean | Sternen-Portal | kreiselt über einem Portalring, Sterne |
  | Event-Eier | Party-Hüpfer | Regenbogen-Konfetti |

  Würfe anderer Spieler schlüpfen genauso, bei „Wenig Grafik“ nur mit Spritzer.
* **Glücks-Multiplikator:** Das Wurf-Panel zeigt `🍀 ×N`. Das ist Basisglück (Upgrade, Perk,
  Labor, Pass, Boost, Wetter) × Weitenbonus der vorhergesagten Weite. Der Wert steigt beim
  Aufladen mit der Kraft. Das tatsächliche Glück des Wurfs liefert der Server (`result.luck`).
  Es steht auf Namensschild, Schlüpf-Karte und Enthüllung.
* **Große Enthüllung** (`Notify.reveal`): bei einer neuen Art (Server merkt sich entdeckte
  Arten in `discovered`) und ab Legendär. Sie zeigt Strahlen, das Tier, Name, Seltenheit,
  Einkommen pro Sekunde, Glück, „NEU!“ und Konfetti. Tippen überspringt sie, sonst schließt
  sie nach 3,5 s (ab Legendär 5,5 s). Die Ansage an alle Spieler kommt erst, wenn das Ei
  aufplatzt.
* **Wegweiser** (`Controllers/Guide`): Leuchtende weiße Pfeile führen vom Spawn am Baufeld
  vorbei zum Katapult, mit Hinweistext. Ein gestrichelter Kreis markiert die Wurfzone. Sichtbar
  für die ersten 30 Würfe, solange man nicht am Katapult steht. Abschaltbar über „Ziele &
  Tipps“.
* **Serverseitige Berechnung** (`ThrowActions`):
  * Die Flugbahn wird physikalisch simuliert (`Ballistics`): Schwerkraft, Luftwiderstand
    geteilt durch die Ei-Aerodynamik, Wind, ±3 % Streuung.
  * Die Kraft misst der Server selbst. Die Client-Zeit wird nur innerhalb von ±0,25 s
    Toleranz übernommen (Latenzausgleich).
  * Daraus folgen: Weite, Münzen (Weite × Weltfaktor × Boni), Gems für Rekorde, XP mit
    Levelaufstieg, Event-Marken und ein Glücksbonus durch Weite für den Schlupf.
* **Rekorde:** Bestweite gesamt und pro Welt, Rekord-Gems, Ankündigung seltener Schlüpfe an
  alle Spieler, Bestenliste.
* **Level:** XP aus Würfen und Schlüpfen, Gems bei jedem Aufstieg, Levelanzeige über dem Kopf.

## 2. Tiere

* **78 Tiere** in **9 Seltenheiten**: Gewöhnlich, Ungewöhnlich, Selten, Episch, Legendär,
  Mythisch, Göttlich, Geheim, Exklusiv.
  * 11 Tiere pro Welt, dazu Event-Tiere.
  * Jedes Tier hat ein eigenes prozedurales Modell mit Körperform, Farben und Accessoires.
* Jedes Tier hat eine eindeutige ID (`p<Zähler>`) und Eigenschaften: Art, Evolutionsstufe,
  gesperrt, ausgerüstet, Station.
* **Inventar:**
  * 60 Plätze, erweiterbar durch Tierheim, Perk und Gamepass (max. 1500).
  * Funktionen: Seiten, Sortierung, Sperren, Mehrfach-Löschen.
  * Auto-Löschen nach Seltenheit; gesperrte Tiere sind geschützt.
* **Ausrüsten:** 3 Begleiter (bis 12 mit Perk und Gamepass) folgen dem Spieler und erhöhen
  die Wurfkraft. „Beste ausrüsten“ wählt automatisch.
* **Platzieren:** Tiere auf Stationen erzeugen passiv Münzen. „Stationen füllen“ verteilt die
  stärksten Tiere.
* **Evolution:** 5 gleiche Tiere ergeben die nächste Stufe (Normal → Gold → Diamant →
  Regenbogen, Faktor 1/3/8/20).
* **Darstellung:** Idle-Animationen auf der Insel, Folge-Animation, Enthüllung seltener
  Schlüpfe, Seltenheitsfarben und Partikel.

## 3. Tycoon-Insel pro Spieler

* Bis zu 200 Grundstücke pro Server (Inselstadt aus 25 × 8 Plätzen pro Welt). Jeder Spieler erhält beim Beitreten eine eigene Insel.
  Ein voller Server weist neue Spieler höflich ab.
* **Gebäude:**
  * Tierstationen: bis 20, je bis Stufe 10.
  * Einzelgebäude, je bis Stufe 15: Eier-Labor (brütet Eier), Futterhaus (Einkommen),
    Schatzhaus (Offline), Tierheim (Plätze), Leuchtturm (Wurfmünzen), Gästehaus (Trinkgeld).
* **Erweiterungen:** 7 Inselstufen, 10×10 bis 22×22 Felder, mehr Stationen.
* **Dekorationen:** 21 Dekorationen mit Charme. Charme erhöht das Einkommen.
* **Bauen:** Eigenes Raster mit Kollisionsprüfung auf dem Server. Objekte lassen sich
  platzieren, drehen, verschieben und entfernen, mit Maus, Touch oder Gamepad.
* **Besucher:**
  * Andere Inseln besuchen; der Besitzer erhält einmal pro Besucher und Tag Trinkgeld.
  * Likes (alle 20 h), Inselliste mit Charme und Likes.
* **Rechte:**
  * Zugriff „alle“, „nur Freunde“ oder „niemand“.
  * „Freunde dürfen mitbauen“: Freunde platzieren Dekorationen aus dem Vorrat des Besitzers.
  * Spieler bannen; Gebannte werden sofort von der Insel entfernt.

## 4. Sechs Welten

| Welt                | Freischaltung (Weite / Level / Rebirths / Münzen) | Münz-/Einkommensfaktor |
|---------------------|---------------------------------------------------|------------------------|
| Tropisches Paradies | –                                                 | 1 / 1                  |
| Eiskönigreich       | 320 m / 8 / 0 / 25 000                            | 8 / 20                 |
| Wilder Dschungel    | 700 m / 18 / 0 / 1,2 Mio.                         | 60 / 350               |
| Vulkaninsel         | 1 500 m / 30 / 1 / 60 Mio.                        | 450 / 6 000            |
| Himmelskönigreich   | 3 200 m / 42 / 3 / 3 Mrd.                         | 3 500 / 100 000        |
| Galaxie-Ozean       | 6 500 m / 55 / 6 / 150 Mrd.                       | 28 000 / 1,8 Mio.      |

* Jede Welt hat:
  * eigenes Biom: Ozeanfarbe, Meeresboden, Hafen-Hub, Requisiten und Lichtstimmung.
  * eigene Tiere, 3 Eier und 2 Katapulte.
  * eigene Musik: prozeduraler Sequenzer mit Tempo, Tonleiter und Muster pro Welt; optional
    eigene Musik-IDs.
* Die Insel zieht beim Weltwechsel mit um. Portale im Hub teleportieren zwischen den Welten.

## 5. Wirtschaft

* **Währungen:** Münzen, Gems, Rebirth-Punkte, Event-Marken.
* **Einnahmen:** Wurfweite, passives Stationseinkommen (Einsammeln am Kristall, über HUD oder
  automatisch per Gamepass), Offline-Einnahmen (2 h Speicher bei 40 %, verbesserbar),
  Trinkgeld, Labor-Eier, Tagesbelohnung, Rekorde, Levelaufstiege.
* **Ausgaben:** Eier, Katapulte, Upgrades, Stationen, Gebäude, Erweiterungen, Dekorationen,
  Tränke, Kosmetik, Perks.
* Jede Transaktion wird auf dem Server geprüft: genug Geld, Freischaltung, Grenzen.
  Zahlen werden auf endliche Werte bereinigt.
* Balancing siehe BALANCING.md.

## 6. Mehrspieler

* **Öffentliche Server** mit 8 privaten Inselplätzen, Besuche, Freundesrechte.
* **Handel** (`TradeService`, `TradeLogic`):
  1. Anfrage, dann Annahme.
  2. Beide stellen ein Angebot zusammen: bis 9 Tiere und Gems.
  3. Beide bestätigen, danach läuft ein Countdown von 4 s. Jede Änderung setzt ihn zurück.
  4. Die Ausführung ist atomar mit erneuter Prüfung beider Profile. Empfangene Tiere bekommen
     neue IDs. Danach wird sofort gespeichert.
  * Mindestens Level 3 und 30 s Spielzeit, Abklingzeit zwischen Anfragen.
  * Während eines Handels sind Löschen, Evolution, Rebirth und Weltwechsel gesperrt.
* **Bestenlisten:** weiteste Würfe, reichste Spieler, meiste Rebirths, beliebteste Inseln. Global über
  OrderedDataStores, angezeigt im Hub und im Menü.
* **Duplikationsschutz:** Sitzungssperre über Server hinweg, Neuprüfung bei der
  Handelsausführung, idempotente Kaufbelege, Speichern nach Handel und Kauf.
* **Exploit-Schutz:** Aktions-Whitelist, Typ- und Wertprüfung, Ratenbegrenzung,
  Flut-Kick, Geschwindigkeits- und Teleportprüfung mit Zurücksetzen, Verstoßzähler, alle
  Berechnungen auf dem Server.

## 7. Weitere Systeme

* **Tagesbelohnungen:** 7-Tage-Serie (Münzen, Gems, Labor-Eier, Glückstrank). Die Serie
  bricht nach 48 h ab. Die Münzen skalieren mit dem Fortschritt.
* **Offline-Belohnungen:** Pop-up beim Beitreten, gegen Gems verdoppelbar.
* **Events:** 4 Events im Wochenwechsel (Winterzauber, Ozean-Festival, Gruselnacht,
  Frühlingsfest). Jedes Event bietet Münzbonus, Event-Marken aus Würfen, ein Event-Ei und
  exklusive Tiere.
* **Rebirth:** Setzt Münzen, Upgrades und normale Eier zurück. Tiere, Welten, Insel und Gems
  bleiben. Pro Rebirth gibt es +50 % Münzen und Rebirth-Punkte für 7 dauerhafte Perks.
* **Tränke:** Münzen ×2, Glück ×2, Kraft ×1,25; zeitlich begrenzt, bis zu 4 h im Voraus stapelbar.
* **Codes** (Menü 🎟️):
  * Spieler geben einen Code ein, der Server prüft ihn (`RedeemCode`).
  * Jeder Code gilt pro Spieler einmal und wird sofort gespeichert (`profile.codes`).
  * Optional gibt es ein Ablaufdatum und einen Creator-Namen.
  * Belohnungen: Gems, Münzpaket (richtet sich nach Einkommen und Bestweite, ohne
    Wetter-Faktoren) und Tränke.
  * Die Liste steht nur auf dem Server (`src/server/Config/Codes.luau`), Spieler können
    unveröffentlichte Codes also nicht auslesen.
  * Groß-/Kleinschreibung, Leerzeichen und Bindestriche spielen keine Rolle.
  * Gegen Raten hilft eine Ratenbegrenzung.
  * Start-Codes: `WILLKOMMEN`, `EIERREGEN`, `OZEAN`, `GALAXIE` und `WINTER2026` (gilt bis
    8.1.2027).
* **Weltweites Wetter und Admin-Events** (`Config/LiveEvents.luau`, `LiveEventService`):

  | Event | Wirkung | Dauer | automatisch |
  |---|---|---|---|
  | 🌧️ Münzregen | Münzen ×3 | 10 Min. | ca. 6× pro Tag |
  | 🌪️ Rückenwind-Sturm | Wurfkraft +25 % | 8 Min. | ca. 3,6× pro Tag |
  | 🌈 Regenbogen | Glück ×5 | 8 Min. | ca. 3,7× pro Tag |
  | 🌌 Galaxie-Nacht | Glück ×100 | 5 Min. | ca. 1× pro Tag |
  | ✨ Goldrausch | Münzen ×10 | 5 Min. | nur per Admin |

  * **Zeitplan:** Pro Stunde gibt es mit 60 % Chance ein Event zu einer zufälligen Minute. Es
    wird aus der UTC-Zeit berechnet, deshalb haben alle Server ohne Absprache dasselbe Wetter.
  * **Admin-Events:** Der Ersteller des Spiels bekommt im Menü den Knopf 🛠️ Admin. Damit
    startet er jedes Event für 3 bis 30 Minuten oder beendet es. Weitergegeben wird das per
    MessagingService an alle Server und zusätzlich über den MemoryStore. So übernehmen auch
    neu startende Server das Event, und verpasste Nachrichten werden alle 30 s nachgeholt.
    Ein Admin-Event hat Vorrang vor dem Zeitplan.
  * **Wirkung:** Auf alle Würfe und das Tiereinkommen. Nicht auf Offline-Einnahmen, Käufe und
    Codes.
  * **Darstellung:** Ansage beim Start, Anzeige mit Restzeit, Partikel (Regen, Böen,
    Regenbogen-Funken, Sterne, Gold) und eine Farbtönung. „Wenig Grafik“ reduziert die
    Partikel.
  * **Ansagen bei viel Glück:** Ab Glück ×10 werden nur noch geheime Tiere allen angesagt,
    damit die Ansagen nicht überlaufen.
* **Kosmetik:** 29 Gegenstände in 4 Slots: Titel, Flugspur, Ei-Skin, Katapult-Skin.
  Freischaltung über Erfolge (Level, Würfe, Weite, Schlüpfe, Rebirths, Handel), Gems,
  Events oder VIP.
* **Monetarisierung:**
  * 9 Gamepässe: VIP (Lounge, +25 % Münzen, Krone), 2× Münzen, Super-Glück,
    +150 Tierplätze, +3 Ausrüstung, Auto-Einsammeln, Auto-Wurf, schnelles Nachladen,
    Offline-Profi.
  * 6 Entwicklerprodukte: 4 Gem-Pakete, Münzregen, Glücks-Paket.
  * IDs eintragen: siehe SETUP.md.

## 8. Oberfläche

* **HUD:**
  * Anzeigen: Währungen, Level und XP, Wurf-Panel (Kraftmesser, Winkel, Wind, Ei-Auswahl,
    Nachladen), nächstes Ziel.
  * Knöpfe: Einsammeln, Teleports (Zuhause, Katapult, Hub), Bauen, Event-Anzeige,
    Handelsanfragen.
* **13 Menüs:**
  * Eier-Shop mit Chancen
  * Tiere: Inventar, Evolution, Stationen
  * Werkstatt: Katapulte und Upgrades
  * Insel: Bauen, Gebäude, Dekorationen, Besucher, Rechte
  * Weltkarte
  * Shop: Gamepässe, Produkte, Tränke
  * Kosmetik
  * Rebirth mit Perks
  * Täglich
  * Events
  * Handel
  * Bestenlisten
  * Einstellungen: Musik und Effekte mit Lautstärke, Grafik, Flugbahn, Kamera, Hinweise,
    andere Haustiere, Auto-Wurf
* **Geräte:** PC, Smartphone und Tablet (Touch-Knöpfe, skalierende Layouts, Safe-Area),
  Konsole (Gamepad-Belegung, Auswahl-Navigation, große Schaltflächen).
* Toasts, Bestätigungsdialoge, Enthüllungen seltener Tiere, Fortschrittsziele.
