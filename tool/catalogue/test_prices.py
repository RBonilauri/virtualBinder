import datetime
import unittest

import prices

CATALOGUE = {
    "sets": [["xy9", "BREAKpoint", "xy", "XY", "2016-02-03", 122]],
    "cards": [
        [0, "26", "Gyarados", 0, 0, 1],
        [0, "27", "M Gyarados EX", 0, 0, 1],
        [0, "115", "M Gyarados EX", 0, 0, 1],
        [0, "77", "M Scizor EX", 0, 0, 1],
    ],
}


def product(pid, name, added="2016-02-01 17:58:54", expansion=1687):
    return {"idProduct": pid, "name": name, "idExpansion": expansion, "dateAdded": added}


PRODUCTS = {
    p["idProduct"]: p
    for p in [
        product(100, "Gyarados [Reckless Charge]"),
        product(288202, "MGyarados EX [Blast Geyser]"),
        product(288290, "MGyarados EX [Blast Geyser]", "2016-02-01 18:04:48"),
        product(363687, "MGyarados EX [Blast Geyser]", "2018-09-06 16:45:29"),
        product(288252, "MScizor EX [Iron Crusher]"),
        product(288295, "MScizor EX [Iron Crusher]"),
    ]
}


def memory(links, checked=("xy9-26", "xy9-27", "xy9-115", "xy9-77")):
    return {"links": dict(links), "checked": {c: "2026-12-31" for c in checked}}


class PricesTest(unittest.TestCase):
    def test_card_ids(self):
        catalogue = {"sets": [["s", "S", "", "", "", 0]], "cards": [[0, "1", "A", 0, 0, 1], [0, "2", "B", 0, 0, 1, "autre"]]}
        self.assertEqual(prices.card_ids(catalogue), [("s-1", "s", "1", "A"), ("autre", "s", "2", "B")])

    def test_twins_paired_by_number_and_creation_order(self):
        cards = prices.card_ids(CATALOGUE)
        found = prices.pair_twins(cards, memory({"xy9-26": 100}), PRODUCTS)
        # La fiche ajoutée en 2018 est une réédition : écartée, les comptes tombent juste.
        self.assertEqual(found["xy9-27"], 288202)
        self.assertEqual(found["xy9-115"], 288290)
        # Une seule carte pour deux fiches de même date : dans le doute, rien.
        self.assertNotIn("xy9-77", found)

    def test_no_pairing_before_every_card_was_asked(self):
        cards = prices.card_ids(CATALOGUE)
        found = prices.pair_twins(cards, memory({"xy9-26": 100}, checked=("xy9-26",)), PRODUCTS)
        self.assertEqual(found, {})

    def test_linked_products_are_not_reused(self):
        cards = prices.card_ids(CATALOGUE)
        found = prices.pair_twins(cards, memory({"xy9-26": 100, "xy9-27": 288202}), PRODUCTS)
        # Restent 288290 et 363687 (tardive) pour une carte : 288290.
        self.assertEqual(found, {"xy9-115": 288290})

    def test_to_check_new_first_then_old_unlinked(self):
        today = datetime.date(2026, 12, 31)
        mem = {"checked": {"a": "2026-11-01", "b": "2026-12-30", "c": "2026-11-01"}, "links": {"c": 5}}
        self.assertEqual(prices.to_check(["a", "b", "c", "d"], mem, today), ["d", "a"])

    def test_remember(self):
        mem = {"checked": {}, "links": {"x": 9}}
        today = datetime.date(2026, 12, 31)
        prices.remember(mem, {"a": {"pricing": {"cardmarket": {"idProduct": 7}}}, "x": {"pricing": {"cardmarket": None}}, "z": None}, today)
        self.assertEqual(mem["links"], {"a": 7})
        self.assertEqual(set(mem["checked"]), {"a", "x", "z"})

    def test_price_table(self):
        guide = {
            1: {"trend": 29.84, "trend-holo": 11.34},
            2: {"trend": 0, "avg30": 4.5, "trend-holo": 0, "avg30-holo": None},
            3: {"trend": None, "trend-holo": None},
        }
        self.assertEqual(prices.price_table({"a": 1, "b": 2, "c": 3, "d": 4}, guide), {"a": [29.84, 11.34], "b": [4.5, None]})


if __name__ == "__main__":
    unittest.main()
