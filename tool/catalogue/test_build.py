import unittest

import build


class Fake:
    def __init__(self, pages):
        self.pages = pages

    def get(self, path):
        return self.pages.get(path)

    def many(self, paths):
        return [self.get(p) for p in paths]


PAGES = {
    "fr/sets": [{"id": "xy11"}, {"id": "perdu"}],
    "fr/sets/xy11": {
        "id": "xy11",
        "name": "Offensive Vapeur",
        "serie": {"id": "xy", "name": "XY"},
        "releaseDate": "2016-08-03",
        "cardCount": {"total": 116, "official": 114},
        "cards": [
            {"id": "xy11-50", "localId": "50", "name": "Lugulabre", "image": "https://assets.tcgdex.net/fr/xy/xy11/50"},
            {"id": "xy11-51", "localId": "51", "name": "Sans image"},
            {"id": "special", "localId": "52", "name": "Autre", "image": "https://ailleurs/52"},
        ],
    },
    "fr/illustrators": ["Tomokazu Komiya", "A/B"],
    "fr/illustrators/Tomokazu%20Komiya": {"name": "Tomokazu Komiya", "cards": [{"id": "xy11-50"}]},
    "fr/illustrators/A%2FB": {"name": "A/B", "cards": [{"id": "special"}]},
    "fr/rarities": ["Rare"],
    "fr/rarities/Rare": {"name": "Rare", "cards": [{"id": "xy11-50"}]},
}


class BuildTest(unittest.TestCase):
    def test_complete(self):
        data = build.build_lang(Fake(PAGES), "fr")
        self.assertEqual(data["sets"], [["xy11", "Offensive Vapeur", "xy", "XY", "2016-08-03", 114]])
        self.assertEqual(data["illustrators"], ["A/B", "Tomokazu Komiya"])
        self.assertEqual(data["cards"][0], [0, "50", "Lugulabre", 1, 0, 1])
        self.assertEqual(data["cards"][1], [0, "51", "Sans image", -1, -1, 0])
        self.assertEqual(data["cards"][2], [0, "52", "Autre", 0, -1, "https://ailleurs/52", "special"])

    def test_refuse_un_catalogue_qui_fond(self):
        data = build.build_lang(Fake(PAGES), "fr")
        build.check(data, 3)
        with self.assertRaises(RuntimeError):
            build.check(data, 100)
        with self.assertRaises(RuntimeError):
            build.check({"lang": "fr", "cards": []}, 0)


if __name__ == "__main__":
    unittest.main()
