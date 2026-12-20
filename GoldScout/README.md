# GoldScout (WoW Forever) – v0.1.6

Findet Goldquellen aus zwei Datenquellen, die das Addon selbst sammelt:
deine eigenen Droptables (beim Looten) und den Preisverlauf im Auktionshaus (beim AH-Besuch).

## Installation
1. Den Ordner `GoldScout` nach `World of Warcraft\_forever_\Interface\AddOns\` kopieren.
2. Spiel starten (oder `/reload`), in der Addon-Liste aktivieren.
3. Öffnen: **Minimap-Button** (Goldmünze, Linksklick), Eintrag im **Addon-Menü** der Minimap, oder `/gs` bzw. `/goldscout`.
   Rechtsklick auf den Minimap-Button startet den AH-Scan.

## Routine
- **Einmal am Tag im Auktionshaus scannen:** Button „GoldScout-Scan“ oben rechts im AH-Fenster
  oder `/gs scan`. Es wird nie automatisch gescannt. Blizzard erlaubt den Vollscan nur alle
  15 Minuten – der Button zeigt den Countdown. Daraus entsteht der Preisverlauf.
- **Normal farmen und looten.** Kills, Münzen, Drops und Kürschner-Ausbeute werden pro Mob mitgeschrieben.
- Ab ca. **4 Tagen** Preisdaten erscheinen Kauf- und Trendvorschläge, ab **10 Kills** taucht ein Mob im Ranking auf.

## Mit Auctionator
Ist Auctionator installiert, übernimmt GoldScout automatisch dessen Scan-Preise – du scannst nur noch mit Auctionator.
- Übernommen wird nach jedem Auctionator-Vollscan (und nach Suchen), nur Preise von heute.
- Geprüft werden alle Items, die GoldScout kennt (Preisverlauf, Taschen, Mob-Drops); neue Items kommen beim Tooltip dazu.
- Auctionators Schnittstelle liefert nur den Tiefstpreis, keine Mengen und keine Einzelangebote.
  Für den Reiter **Schnäppchen** und Mengenangaben braucht es weiterhin ab und zu einen GoldScout-Scan.
- `/gs auctionator` schaltet die Übernahme an/aus, `/gs import` übernimmt sofort.

## Reiter
| Reiter | Was er dir sagt |
|---|---|
| Kaufen | Items, die gerade deutlich unter ihrem 14-Tage-Median liegen, mit Gewinn nach 5 % AH-Gebühr. Fallende Preise werden konservativ gerechnet und mit (!) markiert. |
| Verkaufen | Was in deinen Taschen gerade teuer ist, ins Rutschen kommt oder beim Händler mehr bringt als im AH. |
| Schnäppchen | Einzelne Angebote aus dem letzten Scan unter 60 % des Medians – manuell im AH kaufen. |
| Trends | Größte Preisbewegungen der letzten Tage mit Handlungstipp. |
| Mobs | Gold pro Kill je Mob (Münzen + Drops + Kürschnern), bewertet mit AH-Preis oder Händlerpreis. |
| Gebiete | Gold pro Stunde je Gebiet, gemessen an deiner echten Farmzeit. |

## Im Auktionshaus
Neben den AH-Reitern gibt es den Button **GoldScout**. Er öffnet ein Panel rechts am AH-Fenster:
- **Taschen:** alle handelbaren Items mit Preisdaten, mit empfohlenem Preis und Tipp
  (Jetzt! / Verkaufen / Bald / Halten / Händler). **Klick legt das Item direkt in Blizzards Verkaufsfenster.**
  Den empfohlenen Preis trägst du selbst ein – er steht in der Zeile und im Chat.
- **Einkaufen:** Schnäppchen und Kaufempfehlungen. Klick schreibt den Namen in die AH-Suche, dann Enter.
- **Scannen:** startet den Vollscan.

Maus über eine Zeile = Begründung. Klick = 30-Tage-Preisverlauf unten im Fenster.
Tooltips zeigen zusätzlich Marktpreis/Trend an Items und Gold pro Kill an Mobs.

## Befehle
- `/gs` oder `/goldscout` – Fenster öffnen/schließen
- `/gs minimap` – Minimap-Button ein-/ausblenden
- `/gs scan` – Scan manuell auslösen (AH muss offen sein)
- `/gs rabatt 25` – Kaufvorschläge erst ab 25 % unter Median
- `/gs gewinn 5` – Mindestgewinn 5 Silber pro Stück
- `/gs kills 10` – Mindest-Kills fürs Mob-Ranking
- `/gs status` – Datenbestand anzeigen
- `/gs fehler` – von Blizzard blockierte Aktionen anzeigen (zur Fehlersuche)
- `/gs resetloot` – Loot-Daten löschen

## Gut zu wissen
- Preise werden **pro Markt** (Realm/Regelwerk + Fraktion) getrennt gespeichert, Droptables gelten überall.
- WoW Forever sperrt das Kampflog für Addons. Ein „Kill“ ist deshalb eine Leiche, die **du selbst lootest**.
  Im Duo mit Reihum-Loot zählen also nur deine Loots – die Dropchancen stimmen trotzdem.
  Leichen ganz ohne Beute kann man nicht looten; die Werte pro Kill sind dadurch minimal zu optimistisch.
- Das Addon kauft und verkauft **nichts automatisch** – es analysiert nur.
- Daten liegen in `WTF\Account\<Account>\SavedVariables\GoldScout.lua` und werden beim Ausloggen/`/reload` geschrieben.
