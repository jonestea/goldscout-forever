"""Minimaler Client für die Blizzard Battle.net API (nur Standardbibliothek).

WoW Forever ist von Blizzard nicht dokumentiert. Bekannte Endpunkte (Community-Stand Dez. 2026):
  Namespaces  dynamic-forever-<region>, static-forever-<region>
  Häuser      /data/wow/ruleset/{ruleset}/auctions/            (Index, Schrägstrich am Ende nötig)
  Auktionen   /data/wow/ruleset/{ruleset}/auctions/{house}      und  .../{house}/commodities
  Items       /data/wow/item/{id}
Die Häuser sind unter jedem Regelwerk dieselben.
"""
import base64
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request


class Blizzard:
    def __init__(self, region):
        self.region = region
        self.token = self._token()

    @staticmethod
    def _token():
        cid = os.environ.get("BLIZZARD_CLIENT_ID")
        sec = os.environ.get("BLIZZARD_CLIENT_SECRET")
        if not cid or not sec:
            sys.exit("BLIZZARD_CLIENT_ID / BLIZZARD_CLIENT_SECRET fehlen (Repo-Secrets anlegen, siehe web/README.md).")
        req = urllib.request.Request(
            "https://oauth.battle.net/token",
            data=b"grant_type=client_credentials",
            headers={"Authorization": "Basic " + base64.b64encode(f"{cid}:{sec}".encode()).decode()},
        )
        with urllib.request.urlopen(req, timeout=30) as r:
            return json.load(r)["access_token"]

    def get(self, path, namespace, locale="en_US", retries=3):
        url = f"https://{self.region}.api.blizzard.com{path}?" + urllib.parse.urlencode(
            {"namespace": f"{namespace}-{self.region}", "locale": locale})
        for attempt in range(retries):
            req = urllib.request.Request(url, headers={"Authorization": f"Bearer {self.token}"})
            try:
                with urllib.request.urlopen(req, timeout=180) as r:
                    return json.load(r)
            except urllib.error.HTTPError as e:
                if e.code == 404:
                    return None
                if e.code in (429, 500, 502, 503, 504) and attempt < retries - 1:
                    time.sleep(3 * (attempt + 1))
                    continue
                raise
            except (urllib.error.URLError, TimeoutError):
                if attempt < retries - 1:
                    time.sleep(3 * (attempt + 1))
                    continue
                raise
        return None
