import contextlib
import io
import os
import sys
import unittest
import urllib.error
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "tools"))
import ah_data  # noqa: E402

EARLY, EARLY_AT = "Sat, 26 Dec 2026 11:18:00 GMT", 1798283880
LATE = "Sat, 26 Dec 2026 12:18:00 GMT"


def quiet(function, *args):
    with contextlib.redirect_stdout(io.StringIO()):
        return function(*args)


class Data(unittest.TestCase):
    def test_cheapest_per_piece_and_variant(self):
        prices = {}
        ah_data.add(prices, [
            {"item": {"id": 5}, "buyout": 100, "quantity": 2},
            {"item": {"id": 5}, "buyout": 90, "quantity": 1},
            {"item": {"id": 5, "bonus_lists": [9, 3]}, "buyout": 10},
            {"item": {"id": 6}, "unit_price": 7, "quantity": 20},
            {"item": {"id": 7}, "bid": 3, "quantity": 1},
        ])
        self.assertEqual(prices, {"5": 50, "5+3+9": 10, "6": 7})

    def test_houses_listed_once_empty_left_out(self):
        def get(url, headers, missing_ok=False):
            if "/index?" in url:
                return {"rulesets": [{"id": 1}, {"id": 2}]}, None
            if "/auctions/?" in url:
                return {"auctions": [{"id": 116}, {"id": 112}]}, None
            if "/116?" in url:
                return {"auctions": [{"item": {"id": 1}, "buyout": 5}, {"item": {"id": 2}, "buyout": 9}]}, LATE
            if "/commodities" in url and "/116" in url:
                return {"auctions": [{"item": {"id": 2}, "unit_price": 3}]}, EARLY
            return None, None  # (404)

        # (fetched two hours after the older answer: the fixed dates would otherwise grow "over a day old")
        with mock.patch.object(ah_data.time, "time", return_value=EARLY_AT + 7200):
            houses, times, broken = quiet(ah_data.region_houses, "eu", {}, get)
        self.assertEqual(houses, {116: {"1": 5, "2": 3}})
        self.assertEqual(times, {116: EARLY_AT})  # the older of the two answers
        self.assertEqual(broken, sorted(ah_data.REQUIRED_HOUSES))  # none of them listed

    def test_both_parts_of_a_required_house(self):
        full = [{"item": {"id": n}, "unit_price": 1} for n in range(1, ah_data.MIN_PART_ITEMS + 1)]
        strict = []

        def get(url, headers, missing_ok=False):
            if "/index?" in url:
                return {"rulesets": [{"id": 1}]}, None
            if "/auctions/?" in url:
                return {"auctions": [{"id": n} for n in ah_data.REQUIRED_HOUSES + (112,)]}, None
            number = int(url.split("/auctions/")[1].split("?")[0].split("/")[0])
            if not missing_ok:
                strict.append(number)
            if number == 112:
                return {}, None
            if number == 111 and "/commodities" in url:
                return {}, None
            if number == 114 and "/commodities" not in url:
                return {"auctions": full[:1]}, None
            return {"auctions": full}, None  # (no header)

        houses, times, broken = quiet(ah_data.region_houses, "eu", {}, get)
        self.assertEqual(broken, [111, 114])
        self.assertNotIn(112, houses)
        self.assertNotIn(112, times)
        self.assertEqual(sorted(strict), sorted(ah_data.REQUIRED_HOUSES * 2))

    def test_snapshot(self):
        fetched = EARLY_AT + 100
        self.assertEqual(quiet(ah_data.snapshot, EARLY, fetched), EARLY_AT)
        self.assertEqual(quiet(ah_data.snapshot, None, fetched), fetched - 3600)
        self.assertEqual(quiet(ah_data.snapshot, "garbage", fetched), fetched - 3600)
        self.assertEqual(quiet(ah_data.snapshot, LATE, fetched), fetched)
        self.assertEqual(quiet(ah_data.snapshot, "Thu, 01 Jan 1970 00:00:00 GMT", fetched), fetched - 86400)

    def test_not_found(self):
        error = urllib.error.HTTPError("u", 404, "no", None, None)
        with mock.patch("urllib.request.urlopen", side_effect=error) as opened, mock.patch("time.sleep"):
            self.assertEqual(ah_data.request("http://x", {}, missing_ok=True), (None, None))
            self.assertEqual(opened.call_count, 1)
            with self.assertRaises(urllib.error.HTTPError):
                quiet(ah_data.request, "http://x", {})
            self.assertEqual(opened.call_count, 1 + ah_data.TRIES)

    def test_lua(self):
        text = ah_data.lua({"eu": ({111: {"2": 3, "1": 5}, 114: {"1": 1}}, {111: 40, 114: 42})})
        self.assertIn('lib.Load("eu", 42, {\n[111] = "1:5;2:3",\n[114] = "1:1",\n}, {[111] = 40, [114] = 42})', text)


if __name__ == "__main__":
    unittest.main()
