# Changelog

## 0.1.8
- Fix: GoldScout-Reiter war unsichtbar und riss Auctionators Reiter mit. Blizzards Reiter-Vorlage trägt den
  neuen Reiter beim Erzeugen selbst in `AuctionHouseFrame.Tabs` ein; GoldScout verankerte sich danach an sich selbst.
  Jetzt wird der vorherige Reiter vorher gemerkt, nichts doppelt eingetragen und bei Fehlern sauber aufgeräumt.

## 0.1.7
- GoldScout ist jetzt ein **echter Reiter** im Auktionshaus (wie Auctionator & Co.) mit breiter Ansicht:
  Menge, Preis, Median, Trend, Tipp bzw. Angebot, Gewinn. Begründung der Zeile unter der Maus direkt sichtbar.
  Das Seitenpanel bleibt als Ausweichmodus (`/gs ahmodus panel`).
- Fix: Ohne genug Preisverlauf hieß es fälschlich „Verkaufen – normaler Preis“. Jetzt „Noch offen“ mit „Tag X von 4“;
  „Verkaufen“ nur noch mit Median-Vergleich.
- Neu „Lohnt kaum“ für Stapel unter 10 Silber (`/gs minwert`).
- „Händler“ schon, wenn das AH nach Gebühr weniger als 15 % mehr bringt (Gebühr, Wartezeit, Unterbiet-Risiko).
- Anzeige, an wie vielen Tagen schon Preise gesammelt wurden.

## 0.1.6
- Auctionator-Anbindung: GoldScout übernimmt automatisch die Preise aus Auctionators Scans
  (offizielle API `Auctionator.API.v1`, Update-Rückruf nach Vollscan/Suche). Kein doppeltes Scannen nötig.
- Übernommen wird nur, was Auctionator heute gesehen hat; ein eigener GoldScout-Scan von heute hat Vorrang.
- Neue Items werden beim Tooltip-Anzeigen direkt aus Auctionator geholt.
- Befehle `/gs auctionator` (an/aus) und `/gs import` (jetzt übernehmen).
- Analyse kommt mit unbekannten Angebotsmengen zurecht.

## 0.1.5
- Neues Panel im Auktionshaus (Button „GoldScout“ neben den AH-Reitern), taint-sicher ohne Eingriff in Blizzards Reiter.
- Reiter „Taschen“: alle handelbaren Items mit empfohlenem Preis und Tipp; Klick legt das Item ins Verkaufsfenster.
- Reiter „Einkaufen“: Schnäppchen und Kaufempfehlungen; Klick schreibt den Namen in die AH-Suche.
- Preisempfehlung: 1 Kupfer unterbieten, außer es wird gerade verramscht – dann knapp unter Median.

## 0.1.4
- Minimap-Button (Linksklick: Fenster, Rechtsklick: AH-Scan, verschiebbar), `/gs minimap` zum Ein-/Ausblenden.
- Eintrag im Addon-Menü der Minimap.
- Hinweis im Chat, falls das Fenster vor dem Einloggen-Abschluss geöffnet wird.

## 0.1.3
- Fix: `ADDON_ACTION_FORBIDDEN` beim Laden. WoW Forever sperrt `COMBAT_LOG_EVENT_UNFILTERED` für Addons;
  dadurch brach das Loot-Modul ab und es wurde kein Loot erfasst.
- Kills werden jetzt beim Looten gezählt (eine selbst gelootete Leiche = ein Kill).
- Mob-Namen kommen aus Ziel/Mouseover beim Looten oder aus dem Tooltip.
- Tooltip-Erweiterungen sind gegen Fehler abgesichert.

## 0.1.2
- Diagnose für „GoldScout has been blocked from an action“: Das Addon zeichnet die blockierte
  Blizzard-Funktion, die letzte eigene Aktion und den Kampfstatus auf. Anzeigen mit `/gs fehler`.

## 0.1.1
- AH-Scan startet nur noch manuell: Button „GoldScout-Scan“ im AH-Fenster (mit 15-Min.-Countdown) oder `/gs scan`.
- Hinweis im Chat, wenn heute noch nicht gescannt wurde.

## 0.1.0
- Erste Version: Loot-Tracking (Droptables), AH-Vollscan mit 30-Tage-Verlauf,
  Reiter Kaufen / Verkaufen / Schnäppchen / Trends / Mobs / Gebiete, Tooltips.
