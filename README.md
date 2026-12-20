# GoldScout für WoW Forever

Zwei Teile:
- **Web-App** (`web/`, `pipeline/`): stündliche Auktionsdaten aller Forever-Auktionshäuser über die Blizzard-API,
  Preisverlauf, Kauf-/Verkaufsempfehlungen, Trends und Schnäppchen. Einrichtung: [web/README.md](web/README.md)
- **Addon** (`GoldScout/`): AH-Reiter mit Taschenvorschlägen direkt im Spiel.

Addon, das Goldquellen findet – aus Daten, die es selbst im Spiel sammelt:

- **Eigene Droptables:** Kills, Münzen, Drops und Kürschner-Ausbeute pro Mob → Gold pro Kill und Gold pro Stunde je Gebiet.
- **AH-Preisverlauf:** Manueller Vollscan im Auktionshaus, 30 Tage Verlauf pro Markt (Realm/Regelwerk + Fraktion).
- **Fertige Vorschläge:** Was gerade günstig einzukaufen ist, was du jetzt verkaufen solltest, Schnäppchen und Trends – jeweils mit Begründung.

Das Addon kauft und verkauft nichts automatisch, es analysiert nur.

## Installation

Die aktuelle ZIP unter **Releases** herunterladen und nach
`World of Warcraft\_forever_\Interface\AddOns\` entpacken. Im Spiel `/gs`.

Bedienung und Befehle: [GoldScout/README.md](GoldScout/README.md)

## Aufbau

| Datei | Aufgabe |
|---|---|
| `GoldScout/Core.lua` | Namespace, SavedVariables, Event-Verteilung, Slash-Befehle |
| `GoldScout/Analysis.lua` | Reine Rechenlogik (keine WoW-API) – Kauf/Verkauf/Trends/Schnäppchen/Farmwerte |
| `GoldScout/Loot.lua` | Kill- und Loot-Erfassung (Droptables) |
| `GoldScout/Auction.lua` | Manueller AH-Vollscan, Tageswerte, Button im AH-Fenster |
| `GoldScout/Tooltip.lua` | Preis/Trend an Items, Gold pro Kill an Mobs |
| `GoldScout/UI.lua` | Fenster mit Reitern und 30-Tage-Preisverlauf |

## Entwicklung

```bash
pip install lupa
python tests/run_tests.py GoldScout   # Syntax + Analyse-Logik
python tests/run_smoke.py             # alle Module gegen nachgebaute WoW-API
python tests/test_pipeline.py         # Web-Pipeline gegen nachgebaute Blizzard-API
node tests/test_analysis.js           # Bewertungslogik der Web-App
```

Die Tests laufen bei jedem Push automatisch (GitHub Actions).

**Neue Version veröffentlichen:** Version in `GoldScout/GoldScout.toc` und `ns.VERSION` in `Core.lua` erhöhen,
Eintrag in `CHANGELOG.md` ergänzen und nach `main` pushen. Die Release-Action testet, baut die ZIP
und legt Tag und Release automatisch an (Text aus dem CHANGELOG). Kein manuelles Taggen nötig.

## Status

Frühe Version, bisher nur gegen eine nachgebaute API getestet. Größte offene Frage: ob der Forever-Client
beim AH-Vollscan (`C_AuctionHouse.GetReplicateItemInfo`) dieselbe Rückgabe-Reihenfolge wie Retail liefert.
Wenn nicht, meldet das Addon das nach dem ersten Scan im Chat.

## Lizenz

Code: GPL-3.0 (`LICENSE`). Daten: siehe [LICENSE-DATA.md](LICENSE-DATA.md).
