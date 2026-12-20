"""GoldScout Web – stündlicher Abruf aller Auktionshäuser einer Region.

Umgebung
  REGIONS         z. B. "eu" oder "eu,us"            (Standard: eu)
  STORE           Arbeitsstand: Verlauf + letzter Abruf (wird im Branch "data" gehalten)
  OUT             Ausgabe für die Webseite (wird mit GitHub Pages veröffentlicht)
  ITEM_LOOKUPS    max. neue Item-Namen pro Lauf      (Standard: 2500)
  BLIZZARD_CLIENT_ID / BLIZZARD_CLIENT_SECRET

Ausgabe (OUT)
  meta.json                                  Zeitpunkt, Regionen
  <region>/houses.json                       Häuser mit Name, Fraktion, Angebotszahl
  <region>/items.json                        {item: [name, qualität, händlerpreis]}
  <region>/<haus>/stats.json                 {item: [markt, min, menge, angebote, median14, tage, trend, verkauft/tag]}
  <region>/<haus>/deals.json                 Schnäppchen aus dem letzten Abruf
  <region>/<haus>/chart/<id % 64>.json       Tagesverlauf für Diagramme
"""
import gzip
import json
import os
import sys
import time
from collections import defaultdict

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import market  # noqa: E402

RULESET = 2           # Häuser sind unter jedem Regelwerk dieselben
CHART_SHARDS = 64
LOOKUP_BUDGET = int(os.environ.get("ITEM_LOOKUPS", "2500"))


# ---------------------------------------------------------------------------
# Dateien
# ---------------------------------------------------------------------------
def load_json(path, default):
    try:
        if path.endswith(".gz"):
            with gzip.open(path, "rt", encoding="utf-8") as f:
                return json.load(f)
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except FileNotFoundError:
        return default


def save_json(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    text = json.dumps(data, separators=(",", ":"), ensure_ascii=False)
    if path.endswith(".gz"):
        with gzip.open(path, "wt", encoding="utf-8") as f:
            f.write(text)
    else:
        with open(path, "w", encoding="utf-8") as f:
            f.write(text)


# ---------------------------------------------------------------------------
# API-Antworten lesen
# ---------------------------------------------------------------------------
def parse_houses(index):
    houses = []
    for h in (index or {}).get("auctions", []) or (index or {}).get("auction_houses", []):
        hid = h.get("id")
        if hid is None and h.get("key", {}).get("href"):
            hid = int(h["key"]["href"].split("/auctions/")[1].split("?")[0].strip("/"))
        if hid is None:
            continue
        name = h.get("name") or f"Auktionshaus {hid}"
        if isinstance(name, dict):
            name = name.get("en_US") or next(iter(name.values()), f"Auktionshaus {hid}")
        faction = "Blackwater" if "Blackwater" in name else "Horde" if "Horde" in name else "Allianz" if "Alliance" in name else "?"
        houses.append({"id": int(hid), "name": name, "faction": faction})
    return houses


def parse_auctions(*payloads):
    """-> (listings_by_item {item: [(stückpreis, menge)]}, snapshot {auktions_id: (item, menge, restzeit)})"""
    listings = defaultdict(list)
    snapshot = {}
    for data in payloads:
        for a in (data or {}).get("auctions", []):
            item = (a.get("item") or {}).get("id")
            qty = a.get("quantity") or 1
            if "unit_price" in a:
                unit = a["unit_price"]
            elif a.get("buyout"):
                unit = a["buyout"] / qty
            else:
                continue  # nur Gebot, kein Sofortkauf
            if not item or not unit:
                continue
            item = str(item)
            listings[item].append((unit, qty))
            if a.get("id") is not None:
                snapshot[str(a["id"])] = (item, qty, a.get("time_left"))
    return listings, snapshot


# ---------------------------------------------------------------------------
# Ein Haus verarbeiten
# ---------------------------------------------------------------------------
def process_house(api, region, house, store, out, now):
    hid = house["id"]
    a = api.get(f"/data/wow/ruleset/{RULESET}/auctions/{hid}", "dynamic-forever")
    c = api.get(f"/data/wow/ruleset/{RULESET}/auctions/{hid}/commodities", "dynamic-forever")
    listings, snapshot = parse_auctions(a, c)
    house["auctions"] = len(snapshot) or sum(len(v) for v in listings.values())
    if not listings:
        return set()

    base_dir = os.path.join(store, region, str(hid))
    state = load_json(os.path.join(base_dir, "state.json.gz"), {})
    history = load_json(os.path.join(base_dir, "history.json.gz"), {})
    today_day = int(now // 86400)

    # Verkäufe seit dem letzten Abruf
    sold = {}
    prev = {k: tuple(v) for k, v in state.get("prev", {}).items()}
    if prev and now - state.get("ts", 0) <= market.MAX_SNAPSHOT_GAP:
        sold = market.estimate_sold(prev, snapshot)

    # Tageswechsel
    today = state.get("today") or market.new_day_state(today_day)
    if today["day"] != today_day:
        market.finalize_day(history, today)
        today = market.new_day_state(today_day)
    summaries = {item: market.summarize(l) for item, l in listings.items()}
    market.add_hour(today, summaries, sold)
    market.prune_history(history, today_day)

    # Kennzahlen, Schnäppchen, Diagramme
    stats = {}
    for item in set(summaries) | set(history):
        stats[item] = market.item_stats(history.get(item), today["items"].get(item), summaries.get(item), today_day)
    deals = market.find_deals(listings, stats)
    charts = defaultdict(dict)
    for item in stats:
        series = market.chart_series(history.get(item), today["items"].get(item), today_day)
        if series:
            charts[int(item) % CHART_SHARDS][item] = series

    hout = os.path.join(out, region, str(hid))
    save_json(os.path.join(hout, "stats.json"), {"updated": int(now), "day": today_day, "items": stats})
    save_json(os.path.join(hout, "deals.json"), {"updated": int(now), "deals": deals})
    for shard in range(CHART_SHARDS):
        save_json(os.path.join(hout, "chart", f"{shard}.json"), charts.get(shard, {}))

    save_json(os.path.join(base_dir, "state.json.gz"),
              {"ts": int(now), "prev": {k: list(v) for k, v in snapshot.items()}, "today": today})
    save_json(os.path.join(base_dir, "history.json.gz"), history)
    house["items"] = len(summaries)
    house["sold_known"] = bool(prev)
    print(f"[{region}] {house['name']} ({hid}): {house['auctions']} Angebote, {len(summaries)} Items, "
          f"{len(deals)} Schnäppchen, Verkäufe geschätzt: {'ja' if sold else 'nein'}")
    return set(stats)


# ---------------------------------------------------------------------------
# Item-Namen (Cache, schrittweise aufgefüllt)
# ---------------------------------------------------------------------------
def update_items(api, cache, wanted, budget):
    missing = [i for i in wanted if i not in cache]
    for item in missing[:budget]:
        d = api.get(f"/data/wow/item/{item}", "static-forever")
        if not d:
            cache[item] = [None, None, None]
            continue
        sp = d.get("sell_price")
        if isinstance(sp, dict):
            sp = sp.get("value")
        q = (d.get("quality") or {}).get("type")
        name = d.get("name")
        if isinstance(name, dict):
            name = name.get("en_US")
        cache[item] = [name, q, sp]
    return max(0, len(missing) - budget)


def run(api_factory, regions, store, out, now=None):
    now = now or time.time()
    for region in regions:
        api = api_factory(region)
        houses = parse_houses(api.get(f"/data/wow/ruleset/{RULESET}/auctions/", "dynamic-forever"))
        if not houses:
            print(f"[{region}] Keine Auktionshäuser gefunden.")
            continue
        seen = set()
        for house in houses:
            try:
                seen |= process_house(api, region, house, store, out, now)
            except Exception as e:  # ein Haus darf die anderen nicht blockieren
                print(f"[{region}] Haus {house['id']}: Fehler {e}")
                house["error"] = str(e)
        cache_path = os.path.join(store, region, "items.json")
        cache = load_json(cache_path, {})
        left = update_items(api, cache, sorted(seen, key=int), LOOKUP_BUDGET)
        save_json(cache_path, cache)
        save_json(os.path.join(out, region, "items.json"), cache)
        save_json(os.path.join(out, region, "houses.json"), {"updated": int(now), "houses": houses})
        print(f"[{region}] Item-Namen: {len(cache)} bekannt, {left} noch offen")
    save_json(os.path.join(out, "meta.json"), {"updated": int(now), "regions": regions})


if __name__ == "__main__":
    from blizzard import Blizzard
    regions = [r.strip() for r in os.environ.get("REGIONS", "eu").split(",") if r.strip()]
    run(Blizzard, regions, os.environ.get("STORE", "store"), os.environ.get("OUT", "_site/data"))
