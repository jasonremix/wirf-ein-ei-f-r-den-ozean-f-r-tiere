# Balancing

Alle Zahlen stehen in `src/shared/Config`, alle Formeln in `src/shared/Logic/Formulas.luau`
und `Stats.luau`. Die Werte werden automatisch geprüft:

* `tests/specs/balance.spec.luau`: Jede Welt ist mit dem Katapult der Vorwelt (halbe
  Upgrades) erreichbar, und jedes neue Katapult übertrifft das vorherige.
* `tests/specs/zz_progression.spec.luau`: Ein Bot spielt 160 Stunden aktive Spielzeit mit
  einfacher, gieriger Strategie (beste Käufe, bester Winkel, 90 % Kraft) und misst die
  Meilensteine.

## Wurf

| Größe            | Formel / Wert                                                                    |
|------------------|----------------------------------------------------------------------------------|
| Kraftmesser      | `0,35 + 0,65 · (0,5 − 0,5 · cos(2π · t / 1,6 s))`; Maximum bei 0,8 s              |
| Physik           | 9,81 m/s², Luftwiderstand 0,02/s geteilt durch Ei-Aerodynamik, Wind ±1,6 m/s², ±3 % Streuung |
| Münzen pro Wurf  | `Weite · Weltfaktor · Münzmultiplikator` (mindestens 1)                         |
| Münzmultiplikator | Rebirths (+50 %/Rebirth) · Perk Goldader · Gamepässe (2×, VIP +25 %) · Münztrank · Event · Upgrade „Münzbonus“ · Leuchtturm (+6 %/Stufe) · ausgerüstete Tiere (+Kraft %) |
| Rekord-Gems      | `2 + ⌊log10(Weite)⌋`, bei mindestens 1 % Verbesserung                           |
| XP               | `4 + √Weite + 3 · Seltenheitsstufe des Schlupfs`; Aufstieg braucht `50 · Level^1,9` |
| Glück durch Weite | `1 + 0,35 · log10(1 + Weite / 50)`                                              |
| Nachladen        | 3,0 s · (1 − Upgrade)^Stufe · Perk · Gamepass (−35 %), mindestens 0,8 s           |

## Welten (Freischaltung, Faktoren)

| Welt                | Bestweite | Level | Rebirths | Münzen  | Münzfaktor | Einkommensfaktor |
|---------------------|-----------|-------|----------|---------|------------|------------------|
| Tropisches Paradies | –         | 1     | 0        | –       | 1          | 1                |
| Eiskönigreich       | 320 m     | 8     | 0        | 25 000  | 8          | 20               |
| Wilder Dschungel    | 700 m     | 18    | 0        | 1,2 Mio | 60         | 350              |
| Vulkaninsel         | 1 500 m   | 30    | 1        | 60 Mio  | 450        | 6 000            |
| Himmelskönigreich   | 3 200 m   | 42    | 3        | 3 Mrd   | 3 500      | 100 000          |
| Galaxie-Ozean       | 6 500 m   | 55    | 6        | 150 Mrd | 28 000     | 1,8 Mio          |

Erreichbarkeit (Ausgabe des Balancing-Tests):

```
Eiskönigreich      braucht  320 m | erreichbar ~  383 m mit Kokos-Schleuder
Wilder Dschungel   braucht  700 m | erreichbar ~  907 m mit Frost-Trebuchet
Vulkaninsel        braucht 1500 m | erreichbar ~ 2034 m mit Tempel-Balliste
Himmelskönigreich  braucht 3200 m | erreichbar ~ 4466 m mit Magma-Kanone
Galaxie-Ozean      braucht 6500 m | erreichbar ~ 9592 m mit Sturm-Trebuchet
```

## Kosten

| Posten               | Formel                                                         |
|----------------------|----------------------------------------------------------------|
| Katapult-Upgrade     | `upgradeBase(Katapult) · Faktor(Upgrade) · Wachstum^Stufe`     |
| Tierstation          | `Basispreis · Wachstum^Anzahl`                                 |
| Stations-Upgrade     | skaliert mit der höchsten freigeschalteten Welt (gegen Billig-Exploits) |
| Gebäude              | Stufe 1 = Kauf, danach Upgrade-Preise pro Stufe                |
| Inselerweiterung     | 0 / 2 500 / 150 000 / 15 Mio / 1,5 Mrd / 150 Mrd / 15 Bio      |
| Rebirth              | `5 Mio · 8^Rebirths` Münzen; gibt `1 + ⌊Rebirths/2⌋` Rebirth-Punkte |
| Perk                 | `Basis · (Stufe + 1)` Rebirth-Punkte                           |
| Eier (Münzen)        | 0 / 350 / 7 500 (Welt 1) bis 12 Bio (Welt 6), Faktor ~8–20 je Ei |

## Passives Einkommen

* Tier auf Station: `Basiseinkommen(Art, Seltenheit) · Evolution (1/3/8/20) · (1 + 15 % ·
  (Stationsstufe − 1))`.
* Gesamtfaktor: gemeinsamer Münzmultiplikator · Futterhaus (+10 %/Stufe) · Charme der
  Dekorationen (gedeckelt).
* **Offline:** 2 h Speicher bei 40 %. Das Schatzhaus gibt +2 h und +3 % pro Stufe, der Perk
  „Zinseszins“ erhöht die Rate. Der Gamepass „Offline-Profi“ gibt +12 h bei 100 %. Maximal
  24 h; Verdoppeln kostet 15 Gems.
* **Besucher-Trinkgeld:** `max(50, Einkommen/s · 45) · (1 + 25 % · Gästehaus)`, einmal pro
  Besucher und Tag.

## Ergebnis der Fortschritts-Simulation

Gieriger Bot ohne Gamepässe, Würfe mit 90 % Kraft, Stand von `zz_progression.spec.luau`:

```
  0,2 h  Welt 2 Eiskönigreich
  1,7 h  Welt 3 Wilder Dschungel
  2,1 h  Rebirth 1
  5,6 h  Welt 4 Vulkaninsel
  5,7 h  Rebirth 2
  6,2 h  Rebirth 3
 11,5 h  Welt 5 Himmelskönigreich
 11,7 h  Rebirth 4
 12,4 h  Rebirth 5
 19,6 h  Rebirth 6
 20,3 h  Welt 6 Galaxie-Ozean
 Ende (160 h): 212 705 Würfe, Bestweite 17 013 m, Level 135, 6 Rebirths, alle 12 Katapulte
```

Die erste Welt wird in Minuten abgeschlossen. Danach wachsen die Abstände bis zur letzten
Welt nach rund 20 Stunden aktiver Spielzeit. Mit passivem Einkommen, Offline-Einnahmen,
Tagesbelohnungen und Events verteilt sich das auf mehrere Wochen normaler Sitzungen. Der
Test schlägt fehl, wenn Welt 2 nicht innerhalb von 3 h erreicht wird, die Galaxie früher
als nach 10 h oder später als nach 60 h aktiver Spielzeit erreicht wird oder die Welten
außer der Reihe freigeschaltet werden.

## Anpassen

1. Werte in `src/shared/Config/*.luau` ändern.
2. `lune run tests/run.luau balance` und `lune run tests/run.luau zz_progression` ausführen.
3. Für Zwischenstände pro Spielstunde `DIAG = true` in `zz_progression.spec.luau` setzen.
