"""Tests für die Web-Pipeline: Marktlogik + kompletter Lauf gegen eine nachgebaute Blizzard-API."""
import json
import os
import random
import shutil
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "pipeline"))
import market  # noqa: E402
import run  # noqa: E402

results = []


def check(cond, msg):
    if not cond:
        raise AssertionError("FAIL: " + msg)
    results.append("ok: " + msg)


# --- summarize -------------------------------------------------------------
s = market.summarize([(100, 10), (200, 50), (5000, 1)])
check(s == [100, 200, 61, 3], "summarize: min, Markt bei 20 % der Einheiten, Menge, Angebote")
check(market.summarize([]) is None, "summarize: leer")

# --- Verkäufe schätzen -------------------------------------------------------
prev = {"1": ("10", 5, "LONG"), "2": ("10", 3, "SHORT"), "3": ("11", 20, "VERY_LONG"), "4": ("12", 1, "MEDIUM")}
cur = {"3": ("11", 12, "VERY_LONG"), "4": ("12", 1, "MEDIUM")}
sold = market.estimate_sold(prev, cur)
check(sold == {"10": 5, "11": 8}, "Verkäufe: verschwunden (nicht SHORT) + Teilkauf, Ablauf nicht gezählt")

# --- Tagesverlauf --------------------------------------------------------------
hist = {}
today = market.new_day_state(100)
market.add_hour(today, {"10": [90, 100, 40, 4]}, {"10": 3})
market.add_hour(today, {"10": [80, 120, 20, 2]}, {"10": 2})
market.finalize_day(hist, today)
check(hist["10"]["100"] == [110, 80, 30, 5], "Tageswert: Median Markt, Tagesminimum, Ø Menge, Summe Verkäufe")
market.prune_history({"10": {"1": [1, 1, 1, 1]}}, 100)

# --- Kennzahlen ----------------------------------------------------------------
h = {str(d): [1000, 950, 30, 10] for d in range(86, 100)}
st = market.item_stats(h, None, [580, 600, 40, 5], 100)
check(st[4] == 1000 and st[5] == 14 and st[7] == 10, "Kennzahlen: Median 14 Tage, Tage, Verkäufe/Tag")
check(st[0] == 600 and st[1] == 580, "Kennzahlen: aktueller Markt und Minimum")
h2 = {str(d): [2000, 1900, 30, 5] for d in range(86, 98)}
h2["98"] = [1200, 1100, 30, 5]
h2["99"] = [1100, 1000, 30, 5]
st2 = market.item_stats(h2, [[1000], 900, 30, 1, 0], [900, 1000, 30, 3], 100)
check(st2[6] is not None and st2[6] < -0.15, "Trend: fallender Preis erkannt")
check(market.item_stats({}, None, [5, 5, 1, 1], 100)[4] is None, "ohne Verlauf kein Median")

# --- Schnäppchen ----------------------------------------------------------------
deals = market.find_deals({"10": [(500, 4), (1000, 30)]}, {"10": st})
check(len(deals) == 1 and deals[0]["qty"] == 4 and deals[0]["price"] == 500, "Schnäppchen unter 60 % des Medians")


# --- Kompletter Lauf gegen nachgebaute API ---------------------------------------
class FakeAPI:
    """3 Häuser; Haus 113 hat jede Stunde Angebote, von denen einige verschwinden (verkauft)."""
    def __init__(self, region, hour):
        self.region, self.hour = region, hour
        random.seed(hour)

    def get(self, path, namespace, locale="en_US"):
        if path.endswith("/auctions/"):
            return {"auctions": [
                {"key": {"href": "https://eu.api.blizzard.com/data/wow/ruleset/2/auctions/110?namespace=x"}, "name": "Alliance Auction House", "id": 110},
                {"key": {"href": "https://eu.api.blizzard.com/data/wow/ruleset/2/auctions/113?namespace=x"}, "name": "Horde Auction House", "id": 113},
                {"name": "Blackwater Auction House", "id": 118},
            ]}
        if path.startswith("/data/wow/item/"):
            iid = int(path.rsplit("/", 1)[1])
            if iid == 999:
                return None
            return {"name": f"Item {iid}", "quality": {"type": "COMMON"}, "sell_price": {"value": 25}}
        if "/auctions/118" in path:
            return {"auctions": []}
        if path.endswith("/commodities"):
            # Commodity: Menge sinkt stündlich (Teilkäufe)
            return {"auctions": [{"id": 9000, "item": {"id": 2589}, "quantity": max(1, 200 - self.hour * 3), "unit_price": 30, "time_left": "VERY_LONG"}]}
        hid = 110 if "/110" in path else 113
        out = []
        # Ab Tag 5 wird Item 2318 billig angeboten (Kaufgelegenheit)
        cheap = self.hour >= 24 * 5
        for i in range(10):
            aid = self.hour * 100 + i if i < 5 else 50 + i   # 5 Angebote wechseln jede Stunde (verkauft), 5 bleiben
            price = 500 if cheap else 1000 + random.randint(-50, 50)
            out.append({"id": aid + hid * 100000, "item": {"id": 2318}, "quantity": 5, "buyout": price * 5, "time_left": "LONG"})
        out.append({"id": 777 + hid, "item": {"id": 999}, "quantity": 1, "buyout": 1000, "time_left": "LONG"})
        out.append({"id": 778 + hid, "item": {"id": 4306}, "quantity": 1, "bid": 50, "time_left": "LONG"})  # nur Gebot
        return {"auctions": out}


tmp = tempfile.mkdtemp()
try:
    store, out = os.path.join(tmp, "store"), os.path.join(tmp, "out")
    t0 = 20000 * 86400
    for hour in range(0, 24 * 5 + 2):
        run.run(lambda region, h=hour: FakeAPI(region, h), ["eu"], store, out, now=t0 + hour * 3600 + 60)

    houses = json.load(open(os.path.join(out, "eu", "houses.json")))["houses"]
    check([h["id"] for h in houses] == [110, 113, 118], "Häuser aus Index (href und id)")
    check(houses[1]["faction"] == "Horde" and houses[2]["faction"] == "Blackwater", "Fraktion aus Name")
    st = json.load(open(os.path.join(out, "eu", "113", "stats.json")))["items"]
    s2318 = st["2318"]
    check(s2318[5] == 5 and s2318[4] is not None and abs(s2318[4] - 1000) <= 60, "5 Tage Verlauf, Median ~1000")
    check(s2318[0] == 500, "aktueller Markt nach Preisrutsch")
    check(s2318[7] is not None and s2318[7] > 0, "Verkäufe pro Tag geschätzt")
    check("4306" not in st, "reine Gebote werden ignoriert")
    check(st["2589"][7] is not None and st["2589"][7] > 0, "Commodity-Teilkäufe als Verkäufe")
    deals = json.load(open(os.path.join(out, "eu", "113", "deals.json")))["deals"]
    check(any(d["item"] == "2318" for d in deals), "Schnäppchen für Item 2318")
    chart = json.load(open(os.path.join(out, "eu", "113", "chart", str(2318 % 64) + ".json")))
    check(len(chart["2318"]) == 6, "Diagramm: 5 Tage + laufender Tag")
    items = json.load(open(os.path.join(out, "eu", "items.json")))
    check(items["2318"] == ["Item 2318", "COMMON", 25] and items["999"] == [None, None, None], "Item-Namen-Cache")
    check(not os.path.exists(os.path.join(out, "eu", "118", "stats.json")), "leeres Haus ohne Dateien")
    size = sum(os.path.getsize(os.path.join(dp, f)) for dp, _, fs in os.walk(store) for f in fs)
    check(size < 200_000, f"Arbeitsstand klein ({size} Bytes)")
finally:
    shutil.rmtree(tmp)

print("\n".join(results))
print("ALLE PIPELINE-TESTS OK")
