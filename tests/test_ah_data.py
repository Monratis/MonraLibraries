import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "tools"))
import ah_data  # noqa: E402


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
        def get(url, headers):
            if "/index?" in url:
                return {"rulesets": [{"id": 1}, {"id": 2}]}
            if "/auctions/?" in url:
                return {"auctions": [{"id": 111}, {"id": 112}]}
            if "/111?" in url:
                return {"auctions": [{"item": {"id": 1}, "buyout": 5}]}
            if "/commodities" in url and "/111/" in url:
                return {"auctions": [{"item": {"id": 2}, "unit_price": 3}]}
            return None  # (404)

        self.assertEqual(ah_data.region_houses("eu", {}, get), {111: {"1": 5, "2": 3}})

    def test_broken_houses(self):
        full = {str(n): 1 for n in range(ah_data.MIN_HOUSE_ITEMS)}
        houses = {number: full for number in ah_data.REQUIRED_HOUSES}
        self.assertEqual(ah_data.broken_houses(houses), [])
        del houses[111]
        houses[114] = {"1": 1}
        self.assertEqual(ah_data.broken_houses(houses), [111, 114])

    def test_lua(self):
        text = ah_data.lua({"eu": {111: {"2": 3, "1": 5}}}, 42)
        self.assertIn('lib.Load("eu", 42, {\n[111] = "1:5;2:3",\n})', text)


if __name__ == "__main__":
    unittest.main()
