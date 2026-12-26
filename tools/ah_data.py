"""Writes Data/AHData.lua: the cheapest price of every item on every WoW Forever auction house.

Run by the publishing workflow with BLIZZARD_CLIENT_ID and BLIZZARD_CLIENT_SECRET set:
    python3 tools/ah_data.py Data/AHData.lua

The reader is Libs/AHData.lua.
Each house carries the time Blizzard read it (the Last-Modified header), not the time it was fetched.

Keys: "123" is an item without bonus IDs, "123+12754" one with them (random suffixes); values are copper per piece.
"""
import base64
import email.utils
import http.client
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
# (each of the two answers of such a house, the items and the commodities, has at least this many prices)
MIN_PART_ITEMS = 100
ASSUMED_AGE = 3600  # no usable Last-Modified: the auction house is read about once an hour
MAX_SNAPSHOT_AGE = 86400  # a date further back is taken as this: a garbage one must not expire the data


def snapshot(header, fetched):
    """When Blizzard read the prices: never after the fetch, nor more than a day before it."""
    try:
        at = int(email.utils.parsedate_to_datetime(header).timestamp())
    except (TypeError, ValueError, OverflowError, AttributeError):
        print("::warning::no usable Last-Modified header, an hour old is assumed", flush=True)
        return fetched - ASSUMED_AGE
    if at < fetched - MAX_SNAPSHOT_AGE:
        print(f"::warning::Last-Modified is over a day old: {header}", flush=True)
    return max(fetched - MAX_SNAPSHOT_AGE, min(at, fetched))


def request(url, headers, data=None, missing_ok=False):
    """(the JSON answer, its Last-Modified header). (None, None) is a 404 the caller allows."""
    for attempt in range(1, TRIES + 1):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, data=data, headers=headers), timeout=180) as answer:
                return json.load(answer), answer.headers.get("Last-Modified")
        except urllib.error.HTTPError as error:
            if error.code == 404 and missing_ok:
                return None, None
            if attempt == TRIES or (error.code < 500 and error.code not in (404, 429)):
                print(f"HTTP {error.code}: {url}", flush=True)
                raise
        except (urllib.error.URLError, http.client.HTTPException, TimeoutError, ConnectionError, json.JSONDecodeError):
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
                     urllib.parse.urlencode({"grant_type": "client_credentials"}).encode())[0]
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
    """(house ID -> {key: copper}, house ID -> snapshot time, the broken houses); the empty houses left out."""
    base = f"https://{region}.api.blizzard.com/data/wow/ruleset"
    query = f"?namespace=dynamic-forever-{region}"
    houses, times, broken, seen = {}, {}, [], set()
    for ruleset in get(f"{base}/index{query}", headers)[0]["rulesets"]:
        listed = get(f"{base}/{ruleset['id']}/auctions/{query}", headers, missing_ok=True)[0] or {}
        for house in listed.get("auctions", ()):
            number = house["id"]
            if number in seen:  # (every ruleset lists the same houses)
                continue
            seen.add(number)
            url = f"{base}/{ruleset['id']}/auctions/{number}"
            required = number in REQUIRED_HOUSES
            prices, ages, counts = {}, [], []
            for part in ("", "/commodities"):
                fetched = int(time.time())
                answer, modified = get(url + part + query, headers, missing_ok=not required)
                found = {}
                add(found, (answer or {}).get("auctions"))
                counts.append(len(found))
                if found:  # (an empty answer says nothing about the age of the prices)
                    ages.append(snapshot(modified, fetched))
                for key, price in found.items():
                    prices[key] = min(price, prices.get(key, price))
            if prices:
                houses[number], times[number] = prices, min(ages)
            if required and min(counts) < MIN_PART_ITEMS:
                broken.append(number)
            when = time.strftime("%Y-%m-%d %H:%M:%S UTC", time.gmtime(min(ages))) if ages else "-"
            print(f"{region} house {number}: {counts[0]} + {counts[1]} prices, snapshot {when}", flush=True)
    broken += [number for number in REQUIRED_HOUSES if number not in seen]
    return houses, times, sorted(broken)


def lua(regions):
    """regions: region -> (houses, times)."""
    out = ["-- Auction house prices from Blizzard Entertainment's Game Data API. Generated, do not edit.",
           "local lib = MonraAHData", "if not lib then return end"]
    for region, (houses, times) in regions.items():
        out.append(f'lib.Load("{region}", {max(times.values())}, {{')
        for number in sorted(houses):
            packed = ";".join(f"{key}:{price}" for key, price in sorted(houses[number].items()))
            out.append(f'[{number}] = "{packed}",')
        out.append("}, {" + ", ".join(f"[{number}] = {times[number]}" for number in sorted(times)) + "})")
    return "\n".join(out) + "\n"


def main(path):
    headers = {"Authorization": "Bearer " + token()}
    regions = {}
    for region in REGIONS:
        houses, times, broken = region_houses(region, headers)
        total = sum(len(prices) for prices in houses.values())
        if total < MIN_ITEMS:
            sys.exit(f"{region}: only {total} prices, not publishing")
        if broken:
            sys.exit(f"{region}: houses {broken} missing or incomplete, not publishing")
        regions[region] = (houses, times)
    text = lua(regions)
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    with open(path, "w", encoding="ascii", newline="\n") as handle:
        handle.write(text)
    print(f"{path}: {len(text)} bytes")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "Data/AHData.lua")
