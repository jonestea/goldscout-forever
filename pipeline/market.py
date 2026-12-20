"""GoldScout Web – reine Marktlogik (kein Netzwerk, keine Dateien), damit sie testbar bleibt.

Begriffe
  Listing   (Stückpreis in Kupfer, Menge) eines Angebots
  Markt     Preis, zu dem man 20 % der angebotenen Einheiten bekommt (robust gegen Lockangebote)
  Tag       UTC-Tag als Zahl: unix_zeit // 86400
"""
import math
from collections import defaultdict
from statistics import median

HISTORY_DAYS = 30          # Tageswerte so lange behalten (Blizzard-API: max. 30 Tage)
BASE_DAYS = 14             # Median über die letzten 14 abgeschlossenen Tage
AH_CUT = 0.05
MAX_SNAPSHOT_GAP = 2.5 * 3600  # Verkäufe nur schätzen, wenn der letzte Abruf jünger ist


def summarize(listings):
    """[(stückpreis, menge), ...] -> [min, markt, menge, angebote] oder None."""
    if not listings:
        return None
    listings = sorted(listings)
    total = sum(q for _, q in listings)
    target = max(1, math.ceil(total * 0.2))
    acc, market = 0, listings[-1][0]
    for price, q in listings:
        acc += q
        if acc >= target:
            market = price
            break
    return [round(listings[0][0]), round(market), total, len(listings)]


def estimate_sold(prev, current):
    """Schätzt verkaufte Einheiten pro Item zwischen zwei Abrufen.

    prev, current: {auktions_id: (item_id, menge, restzeit)}
    - Angebot verschwunden und war nicht kurz vor Ablauf (SHORT) -> als verkauft gezählt
      (zurückgezogene Angebote lassen sich nicht unterscheiden, daher eher Obergrenze)
    - Angebot noch da, aber Menge kleiner (Commodities werden teilweise gekauft) -> Differenz
    """
    sold = defaultdict(int)
    for aid, (item, qty, time_left) in prev.items():
        cur = current.get(aid)
        if cur is None:
            if time_left != "SHORT":
                sold[item] += qty
        elif cur[1] < qty:
            sold[item] += qty - cur[1]
    return dict(sold)


def new_day_state(day):
    return {"day": day, "hours": 0, "items": {}}


def add_hour(today, summaries, sold):
    """Ein stündlicher Abruf fließt in den laufenden Tag ein.
    today["items"][item] = [liste_markt, min, summe_menge, anzahl_stunden, verkauft]"""
    today["hours"] += 1
    items = today["items"]
    for item, s in summaries.items():
        e = items.get(item)
        if e is None:
            e = items[item] = [[], s[0], 0, 0, 0]
        e[0].append(s[1])
        e[1] = min(e[1], s[0])
        e[2] += s[2]
        e[3] += 1
    for item, units in sold.items():
        e = items.get(item)
        if e is None:
            e = items[item] = [[], 0, 0, 0, 0]
        e[4] += units


def day_values(entry):
    """Laufender Tageseintrag -> [markt, min, menge, verkauft] oder None (keine Preise)."""
    markets, mn, qty_sum, hours, sold = entry
    if not markets:
        return None
    return [round(median(markets)), mn, round(qty_sum / hours), sold]


def finalize_day(history, today):
    """Abgeschlossenen Tag in den Verlauf schreiben. history[item][tag] = [markt, min, menge, verkauft]"""
    day = str(today["day"])
    for item, entry in today["items"].items():
        v = day_values(entry)
        if v:
            history.setdefault(item, {})[day] = v


def prune_history(history, today_day, keep=HISTORY_DAYS):
    cutoff = today_day - keep
    for item in list(history):
        h = history[item]
        for d in list(h):
            if int(d) < cutoff:
                del h[d]
        if not h:
            del history[item]


def item_stats(hist, today_entry, current, today_day):
    """Kennzahlen eines Items für die Web-App.

    hist: {tag(str): [markt, min, menge, verkauft]} (nur abgeschlossene Tage)
    today_entry: laufender Tageseintrag oder None
    current: [min, markt, menge, angebote] des letzten Abrufs oder None
    -> [markt, min, menge, angebote, median14, tage, trend, verkauft_pro_tag] (None = unbekannt)
    """
    hist = hist or {}
    base_vals = [hist[str(d)][0] for d in range(today_day - BASE_DAYS, today_day) if str(d) in hist]
    base = round(median(base_vals)) if base_vals else None

    today_market = None
    if today_entry and today_entry[0]:
        today_market = median(today_entry[0])
    recent = [hist[str(d)][0] for d in (today_day - 2, today_day - 1) if str(d) in hist]
    if today_market is not None:
        recent.append(today_market)
    older = [hist[str(d)][0] for d in range(today_day - BASE_DAYS, today_day - 2) if str(d) in hist]
    trend = None
    if recent and len(older) >= 2:
        trend = round((sum(recent) / len(recent)) / (sum(older) / len(older)) - 1, 4)

    sold_vals = [hist[str(d)][3] for d in range(today_day - 7, today_day) if str(d) in hist]
    sold_per_day = round(sum(sold_vals) / len(sold_vals), 1) if sold_vals else None

    m = n = q = listings = None
    if current:
        n, m, q, listings = current
    return [m, n, q, listings, base, len(base_vals), trend, sold_per_day]


def find_deals(listings_by_item, stats, deal_ratio=0.6, min_days=4, min_profit=100, limit=150):
    """Einzelne Angebote weit unter Median.
    -> [{item, qty, price (günstigstes), avg, base, profit (gesamt nach Gebühr)}]"""
    out = []
    for item, listings in listings_by_item.items():
        s = stats.get(item)
        if not s or s[4] is None or s[5] < min_days:
            continue
        base = s[4]
        limit_price = base * deal_ratio
        qty = cost = 0
        cheapest = None
        for price, q in listings:
            if price <= limit_price:
                qty += q
                cost += price * q
                cheapest = price if cheapest is None else min(cheapest, price)
        if qty:
            avg = cost / qty
            profit = (base * (1 - AH_CUT) - avg) * qty
            if profit >= min_profit:
                out.append({"item": item, "qty": qty, "price": round(cheapest), "avg": round(avg),
                            "base": base, "profit": round(profit)})
    out.sort(key=lambda d: -d["profit"])
    return out[:limit]


def chart_series(hist, today_entry, today_day):
    """Verlauf für das Diagramm: [[tag, markt, min, menge, verkauft], ...] inkl. laufendem Tag."""
    rows = [[int(d)] + v for d, v in (hist or {}).items()]
    if today_entry:
        v = day_values(today_entry)
        if v:
            rows.append([today_day] + v)
    rows.sort()
    return rows
