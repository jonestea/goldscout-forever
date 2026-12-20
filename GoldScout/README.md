# GoldScout (WoW Forever) – v0.1.7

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
GoldScout hat einen eigenen **Reiter „GoldScout“** in der AH-Reiterleiste (hinter Blizzards und anderen Addon-Reitern).
- **Taschen:** handelbare Items mit Menge, empfohlenem Preis, Median, Trend und Tipp.
  **Klick legt das Item direkt in Blizzards Verkaufsfenster** – den Preis trägst du selbst ein.
- **Einkaufen:** Schnäppchen und Kaufempfehlungen mit Angebot, Median und Gewinn. Klick schreibt den Namen in die Suche.
- Oben steht, wie viele Tage Preisverlauf es gibt. Volle Empfehlungen ab Tag 4.

Die Tipps im Reiter „Taschen“:
| Tipp | Bedeutung |
|---|---|
| Jetzt! | Preis deutlich über Median – guter Moment |
| Verkaufen | Preis nachweislich normal (mit Median-Vergleich) |
| Händler | Händler zahlt mehr oder fast gleich viel – sicher statt Risiko (AH muss ≥ 15 % mehr bringen) |
| Bald | Preis fällt |
| Halten | Gerade wird verramscht |
| Noch offen | Zu wenig Preisverlauf für eine Bewertung |
| Lohnt kaum | Stapel unter 10 Silber Gesamtwert (`/gs minwert`) |

Falls der Reiter Probleme macht: `/gs ahmodus panel` schaltet auf das Seitenpanel rechts am AH um (`/reload`).

Maus über eine Zeile = Begründung. Klick = 30-Tage-Preisverlauf unten im Fenster.
Tooltips zeigen zusätzlich Marktpreis/Trend an Items und Gold pro Kill an Mobs.

## Befehle
- `/gs` oder `/goldscout` – Fenster öffnen/schließen
- `/gs minimap` – Minimap-Button ein-/ausblenden
- `/gs scan` – Scan manuell auslösen (AH muss offen sein)
- `/gs rabatt 25` – Kaufvorschläge erst ab 25 % unter Median
- `/gs gewinn 5` – Mindestgewinn 5 Silber pro Stück
- `/gs minwert 10` – Stapel unter 10 Silber als „Lohnt kaum“ markieren
- `/gs ahmodus tab|panel` – AH-Reiter oder Seitenpanel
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
