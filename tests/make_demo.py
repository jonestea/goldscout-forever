"""Erzeugt Beispieldaten für die Web-App über die echte Pipeline (nachgebaute API).
python tests/make_demo.py <ausgabeordner>   -> <ausgabeordner>/data/...
"""
import math
import os
import random
import shutil
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "pipeline"))
import run  # noqa: E402

# (id, name, qualität, händler, grundpreis, verlauf)
ITEMS = [
    (2589, "Linen Cloth", "COMMON", 13, 30, "flat"),
    (4306, "Silk Cloth", "COMMON", 150, 240, "flat"),
    (4338, "Mageweave Cloth", "COMMON", 250, 1100, "falling"),
    (14047, "Runecloth", "COMMON", 400, 1200, "rising"),
    (4234, "Heavy Leather", "COMMON", 100, 320, "flat"),
    (4304, "Thick Leather", "COMMON", 150, 520, "dip"),
    (8170, "Rugged Leather", "COMMON", 250, 900, "dip"),
    (15417, "Devilsaur Leather", "COMMON", 1000, 45000, "rising"),
    (12804, "Powerful Mojo", "COMMON", 500, 6500, "flat"),
    (13463, "Dreamfoil", "COMMON", 200, 2400, "dip"),
    (7910, "Star Ruby", "UNCOMMON", 1000, 18000, "flat"),
    (8153, "Wildvine", "COMMON", 150, 1500, "rising"),
    (12811, "Righteous Orb", "UNCOMMON", 2500, 42000, "flat"),
    (11176, "Dream Dust", "COMMON", 0, 3500, "falling"),
    (7078, "Essence of Fire", "COMMON", 1000, 14000, "flat"),
    (7972, "Ichor of Undeath", "COMMON", 100, 1300, "rising"),
    (2836, "Coarse Stone", "COMMON", 15, 60, "flat"),
    (15409, "Refined Deeprock Salt", "COMMON", 0, 9000, "flat"),
    (9061, "Goblin Rocket Fuel", "COMMON", 250, 5500, "dip"),
    (13444, "Major Mana Potion", "COMMON", 1000, 22000, "rising"),
]


def price_for(base, kind, day, hour):
    t = day + hour / 24
    if kind == "rising":
        f = 1 + 0.06 * max(0, t - 6)
    elif kind == "falling":
        f = max(0.45, 1 - 0.08 * max(0, t - 5))
    elif kind == "dip":
        f = 0.55 if t >= 9 else 1
    else:
        f = 1
    return max(1, round(base * f * (1 + 0.04 * math.sin(t * 3))))


class DemoAPI:
    def __init__(self, region, day, hour):
        self.day, self.hour = day, hour
        random.seed(day * 100 + hour)

    def get(self, path, namespace, locale="en_US"):
        if path.endswith("/auctions/"):
            return {"auctions": [
                {"id": 110, "name": "Alliance Auction House"}, {"id": 113, "name": "Horde Auction House"},
                {"id": 116, "name": "Blackwater Auction House"}, {"id": 112, "name": "Alliance Auction House"}]}
        if path.startswith("/data/wow/item/"):
            iid = int(path.rsplit("/", 1)[1])
            for i in ITEMS:
                if i[0] == iid:
                    return {"name": i[1], "quality": {"type": i[2]}, "sell_price": i[3]}
            return None
        hid = int(path.split("/auctions/")[1].split("/")[0])
        if hid == 112:
            return {"auctions": []}
        if path.endswith("/commodities"):
            return {"auctions": []}
        out = []
        scale = {110: 1.0, 113: 1.08, 116: 1.3}[hid]
        aid = 0
        for iid, _, _, _, base, kind in ITEMS:
            p = price_for(base * scale, kind, self.day, self.hour)
            n = 18
            for k in range(n):
                aid += 1
                keep = k < 10   # 10 Angebote bleiben, 8 wechseln stündlich (verkauft)
                uid = hid * 10_000_000 + iid * 100 + k if keep else hid * 10_000_000 + 5_000_000 + (self.day * 24 + self.hour) * 1000 + aid
                unit = round(p * (1 + 0.03 * k))
                if kind == "dip" and k == 0 and self.day >= 9:
                    unit = round(base * scale * 0.4)   # ein echtes Schnäppchen
                out.append({"id": uid, "item": {"id": iid}, "quantity": 5, "buyout": unit * 5, "time_left": "LONG"})
        return {"auctions": out}


def main(target):
    store = os.path.join(target, "_store")
    out = os.path.join(target, "data")
    shutil.rmtree(target, ignore_errors=True)
    t0 = 20440 * 86400
    for day in range(0, 11):
        for hour in range(0, 24, 2):
            run.run(lambda region, d=day, h=hour: DemoAPI(region, d, h), ["eu"], store, out, now=t0 + day * 86400 + hour * 3600 + 120)
    shutil.rmtree(store)


if __name__ == "__main__":
    main(sys.argv[1])
