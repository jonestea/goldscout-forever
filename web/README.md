# GoldScout Web – Einrichtung

Die Web-App läuft komplett auf GitHub: Die Action **Marktdaten** holt stündlich die Auktionsdaten,
führt den Verlauf im Branch `data` fort und veröffentlicht die Seite über GitHub Pages.

## Einmalig einrichten

1. **Blizzard-API-Zugang:** https://develop.battle.net/access/clients → *Create Client*
   (Name z. B. „GoldScout“, Redirect-URL `http://localhost`, „Service URL“ darf leer bleiben).
2. **Secrets im Repo:** *Settings → Secrets and variables → Actions → New repository secret*
   - `BLIZZARD_CLIENT_ID`
   - `BLIZZARD_CLIENT_SECRET`
3. **GitHub Pages:** *Settings → Pages → Build and deployment → Source:* **GitHub Actions**.
4. **Erster Lauf:** *Actions → Marktdaten → Run workflow*. Danach läuft es jede Stunde (Minute 17).
5. Optional: Repo-Variable `REGIONS` (z. B. `eu,us`). Standard ist `eu`.

Die Seite liegt danach unter `https://<github-name>.github.io/goldscout-forever/`.

## Gut zu wissen

- Beim ersten Öffnen fragt die Seite, welches Auktionshaus deins ist. Die API nennt nur Fraktion und Nummer,
  nicht das Regelwerk. Der Haus-Finder vergleicht einen Preis, den du im Spiel siehst, mit allen Häusern.
- Kauf- und Trendempfehlungen gibt es ab 4 Tagen Preisverlauf. Verkäufe pro Tag sind geschätzt:
  verschwundene Angebote, die nicht kurz vor Ablauf standen, zählen als verkauft. Zurückgezogene Angebote
  lassen sich nicht unterscheiden, die Werte sind also eher eine Obergrenze.
- GitHub pausiert zeitgesteuerte Actions in öffentlichen Repos nach 60 Tagen ohne Commit. Dann einmal
  *Actions → Marktdaten → Enable workflow* klicken.

## Lokal ausprobieren (ohne API-Zugang)

```bash
python tests/make_demo.py /tmp/gs-demo      # Beispieldaten über die echte Pipeline
cp web/* /tmp/gs-demo/
cd /tmp/gs-demo && python -m http.server 8000
```
