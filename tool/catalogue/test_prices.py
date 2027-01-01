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
        found = prices.resolve(cards, memory({"xy9-26": 100}), PRODUCTS)
        # La fiche ajoutée en 2018 est une réédition : écartée, les comptes tombent juste.
        self.assertEqual(found["xy9-27"], 288202)
        self.assertEqual(found["xy9-115"], 288290)
        # Une seule carte pour deux fiches de même date : dans le doute, rien.
        self.assertNotIn("xy9-77", found)

    def test_no_pairing_before_every_card_was_asked(self):
        cards = prices.card_ids(CATALOGUE)
        found = prices.resolve(cards, memory({"xy9-26": 100}, checked=("xy9-26",)), PRODUCTS)
        self.assertEqual(found, {"xy9-26": 100})

    def test_shared_product_is_not_trusted(self):
        # TCGdex donne la même fiche à la normale et à la full art : ordre des numéros.
        cards = prices.card_ids(CATALOGUE)
        found = prices.resolve(cards, memory({"xy9-26": 100, "xy9-27": 288202, "xy9-115": 288202}), PRODUCTS)
        self.assertEqual((found["xy9-27"], found["xy9-115"]), (288202, 288290))

    def test_link_to_another_name_is_not_trusted(self):
        cards = prices.card_ids(CATALOGUE)
        sure = prices.trusted_links(cards, {"xy9-26": 100, "xy9-77": 288202}, PRODUCTS)
        self.assertEqual(sure, {"xy9-26": 100})

    def test_a_sure_link_beats_the_order(self):
        # Un lien sûr qui contredit l'ordre de création : on ne garde que les liens sûrs.
        cards = prices.card_ids(CATALOGUE)
        found = prices.resolve(cards, memory({"xy9-26": 100, "xy9-27": 288290}), PRODUCTS)
        self.assertEqual(found.get("xy9-27"), 288290)
        self.assertNotIn("xy9-115", found)

    def test_set_without_links_found_by_names(self):
        catalogue = {
            "sets": [["bwp", "BW Black Star Promos", "bw", "BW", "2011-03-01", 101]],
            "cards": [[0, "BW87", "Leafeon", 0, 0, 1], [0, "BW88", "Flareon", 0, 0, 1], [0, "BW89", "Vaporeon", 0, 0, 1]],
        }
        promos = {
            p["idProduct"]: p
            for p in [
                product(1, "Leafeon [Quick Attack | Energy Assist]", expansion=7),
                product(2, "Flareon [Sand Attack | Flare Slash]", expansion=7),
                product(3, "Vaporeon [Water Gun | Aurora Beam]", expansion=7),
                product(4, "Leafeon [Leaf Blade]", expansion=8),
            ]
        }
        cards = prices.card_ids(catalogue)
        found = prices.resolve(cards, memory({}, checked=("bwp-BW87", "bwp-BW88", "bwp-BW89")), promos)
        self.assertEqual(found, {"bwp-BW87": 1, "bwp-BW88": 2, "bwp-BW89": 3})

    def test_no_expansion_when_names_are_too_few(self):
        names_in = {7: {"leafeon"}, 8: {"leafeon", "flareon"}}
        cards = [("a", "s", "1", "Leafeon"), ("b", "s", "2", "Flareon"), ("c", "s", "3", "Mew"), ("d", "s", "4", "Eevee")]
        self.assertIsNone(prices.expansion_by_names(cards, names_in))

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

    def test_a_broken_trend_does_not_win(self):
        # Kaimorse ex des Gardiens du Pouvoir, guide du 2027-01-01.
        walrein = {"avg": 24.17, "trend": 0.02, "avg7": 28.05, "avg30": 164.38,
                   "avg-holo": None, "trend-holo": 25.62, "avg7-holo": 23.12, "avg30-holo": 18.55}
        self.assertEqual(prices.robust(walrein), 26.11)
        self.assertEqual(prices.robust(walrein, "-holo"), 23.12)


class SealedTest(unittest.TestCase):
    def test_sealed_products_by_set_with_prices(self):
        cards = prices.card_ids(CATALOGUE)
        sealed = {
            9: {"idProduct": 9, "name": "BREAKpoint Elite Trainer Box", "idExpansion": 1687, "categoryName": "Pokémon Elite Trainer Boxes"},
            8: {"idProduct": 8, "name": "BREAKpoint Booster", "idExpansion": 1687, "categoryName": "Pokémon Booster"},
            7: {"idProduct": 7, "name": "Pokémon Day 2026 Collection", "idExpansion": 99, "categoryName": "Pokémon Box Set"},
        }
        guide = {9: {"trend": 80, "avg": 90, "avg7": 85}, 7: {"trend": 23, "avg": 24, "avg7": 23}}
        by_set, rows = prices.sealed_catalogue(cards, {"xy9-26": 100}, PRODUCTS, sealed, guide)
        self.assertEqual(by_set, {
            "": [[7, "Pokémon Day 2026 Collection", "Box Set"]],
            "xy9": [[8, "BREAKpoint Booster", "Booster"], [9, "BREAKpoint Elite Trainer Box", "Elite Trainer Boxes"]],
        })
        self.assertEqual(rows, {"cm:7": [23, None], "cm:9": [85, None]})


if __name__ == "__main__":
    unittest.main()
