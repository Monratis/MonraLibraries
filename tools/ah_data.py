"""Writes Data/AHData.lua: the cheapest price of every item on every WoW Forever auction house.

Run by the publishing workflow with BLIZZARD_CLIENT_ID and BLIZZARD_CLIENT_SECRET set:
    python3 tools/ah_data.py Data/AHData.lua

The reader is Libs/AHData.lua.
Keys: "123" is an item without bonus IDs, "123+12754" one with them (random suffixes); values are copper per piece.
"""
import base64
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

REGIONS = ("eu", "us")
MIN_ITEMS = 1000  # fewer keys in a whole region: the answer is broken, nothing may be published
TRIES = 4
# the faction houses of Normal, PvP, RP and RP-PvP always have auctions: one of them (nearly) empty is a broken answer
REQUIRED_HOUSES = (110, 111, 113, 114, 119, 120, 123, 124)
MIN_HOUSE_ITEMS = 100


def request(url, headers, data=None):
    for attempt in range(1, TRIES + 1):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, data=data, headers=headers), timeout=180) as answer:
                return json.load(answer)
        except urllib.error.HTTPError as error:
            if error.code == 404:
                return None
            if attempt == TRIES or (error.code < 500 and error.code != 429):
                raise
        except (urllib.error.URLError, TimeoutError, ConnectionError, json.JSONDecodeError):
            if attempt == TRIES:
                raise
        time.sleep(5 * attempt)


def token():
    client = os.environ.get("BLIZZARD_CLIENT_ID", "")
    secret = os.environ.get("BLIZZARD_CLIENT_SECRET", "")
    if not client or not secret:
        sys.exit("BLIZZARD_CLIENT_ID / BLIZZARD_CLIENT_SECRET are not set")
    basic = base64.b64encode(f"{client}:{secret}".encode()).decode()
    answer = request("https://oauth.battle.net/token", {"Authorization": "Basic " + basic},
                     urllib.parse.urlencode({"grant_type": "client_credentials"}).encode())
    return answer["access_token"]


def add(prices, auctions):
    """Keeps the cheapest price per piece of every item (and of every variant of it)."""
    for auction in auctions or ():
        item = auction.get("item") or {}
        each = auction.get("unit_price")
        if each is None and auction.get("buyout"):
            each = auction["buyout"] // max(1, auction.get("quantity") or 1)
        if not item.get("id") or not each:  # (bid only: nothing to buy it for)
            continue
        key = "+".join(str(n) for n in [item["id"]] + sorted(item.get("bonus_lists") or []))
        if key not in prices or each < prices[key]:
            prices[key] = each


def region_houses(region, headers, get=request):
    """house ID -> {key: copper}, the empty houses left out."""
    base = f"https://{region}.api.blizzard.com/data/wow/ruleset"
    query = f"?namespace=dynamic-forever-{region}"
    houses = {}
    for ruleset in get(f"{base}/index{query}", headers)["rulesets"]:
        listed = get(f"{base}/{ruleset['id']}/auctions/{query}", headers) or {}
        for house in listed.get("auctions", ()):
            number = house["id"]
            if number in houses:  # (every ruleset lists the same houses)
                continue
            url = f"{base}/{ruleset['id']}/auctions/{number}"
            prices = {}
            add(prices, (get(url + query, headers) or {}).get("auctions"))
            add(prices, (get(url + "/commodities" + query, headers) or {}).get("auctions"))
            houses[number] = prices
            print(f"{region} house {number}: {len(prices)} prices", flush=True)
    return {number: prices for number, prices in houses.items() if prices}


def broken_houses(houses):
    """The required houses that came back missing or nearly empty."""
    return [number for number in REQUIRED_HOUSES if len(houses.get(number, ())) < MIN_HOUSE_ITEMS]


def lua(regions, at):
    out = ["-- Auction house prices from Blizzard Entertainment's Game Data API. Generated, do not edit.",
           "local lib = MonraAHData", "if not lib then return end"]
    for region, houses in regions.items():
        out.append(f'lib.Load("{region}", {at}, {{')
        for number in sorted(houses):
            packed = ";".join(f"{key}:{price}" for key, price in sorted(houses[number].items()))
            out.append(f'[{number}] = "{packed}",')
        out.append("})")
    return "\n".join(out) + "\n"


def main(path):
    headers = {"Authorization": "Bearer " + token()}
    at = int(time.time())
    regions = {}
    for region in REGIONS:
        houses = region_houses(region, headers)
        total = sum(len(prices) for prices in houses.values())
        if total < MIN_ITEMS:
            sys.exit(f"{region}: only {total} prices, not publishing")
        broken = broken_houses(houses)
        if broken:
            sys.exit(f"{region}: houses {broken} missing or nearly empty, not publishing")
        regions[region] = houses
    text = lua(regions, at)
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    with open(path, "w", encoding="ascii", newline="\n") as handle:
        handle.write(text)
    print(f"{path}: {len(text)} bytes")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "Data/AHData.lua")
