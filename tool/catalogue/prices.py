"""Relève chaque nuit les prix Cardmarket des cartes du catalogue.

Cardmarket publie son guide des prix (`price_guide_6.json`) et sa liste de cartes
(`products_singles_6.json`), indexés par fiche Cardmarket (`idProduct`). Pour savoir quelle
fiche correspond à quelle carte du catalogue, on demande à TCGdex, une carte à la fois, et
on garde la réponse : le lien ne change pas. Quelques cartes par nuit seulement, pour rester
léger pour TCGdex.

TCGdex se trompe parfois : cartes en double (M-Léviator EX normal et full art) sans lien,
deux cartes sur une même fiche (Phyllali GX normal et arc-en-ciel), extension décalée. On ne
croit un lien que si la fiche porte le nom de la carte et n'est donnée qu'à elle. Cardmarket
crée ses fiches dans l'ordre des numéros : les cartes de même nom d'une extension prennent
les fiches de même nom, rangées par ordre de création, si les comptes tombent juste. Dans le
doute, pas de prix.

Sortie : `prix.json.gz` = {"date", "prices": {id TCGdex: [tendance, tendance reverse]}},
et `liens-cardmarket.json`, la mémoire des liens d'une nuit à l'autre.
"""

import argparse
import datetime
import gzip
import json
import pathlib
import re
import sys
import urllib.request

import build

CARDMARKET = "https://downloads.s3.cardmarket.com/productCatalog"
BUDGET = 5000
RECHECK_DAYS = 30
LATE_DAYS = 180


def download(url):
    req = urllib.request.Request(url, headers={"User-Agent": "virtualBinder"})
    with urllib.request.urlopen(req, timeout=120) as res:
        return json.load(res)


def card_ids(catalogue):
    """[(id, set, numéro, nom)] des cartes d'un catalogue compact (voir build.pack)."""
    out = []
    for row in catalogue["cards"]:
        set_id = catalogue["sets"][row[0]][0]
        card_id = row[6] if len(row) > 6 else f"{set_id}-{row[1]}"
        out.append((card_id, set_id, row[1], row[2]))
    return out


def to_check(ids, memory, today, budget=BUDGET):
    """Les cartes à demander à TCGdex cette nuit : jamais vues d'abord, puis celles sans
    lien vues il y a plus de RECHECK_DAYS jours."""
    checked, links = memory["checked"], memory["links"]
    never = [i for i in ids if i not in checked]
    stale = [
        i
        for i in ids
        if i in checked and i not in links and (today - datetime.date.fromisoformat(checked[i])).days > RECHECK_DAYS
    ]
    return (never + stale)[:budget]


def remember(memory, answers, today):
    """Range les réponses de TCGdex : {id: fiche TCGdex ou None}."""
    for card_id, card in answers.items():
        memory["checked"][card_id] = today.isoformat()
        market = ((card or {}).get("pricing") or {}).get("cardmarket") or {}
        product = market.get("idProduct")
        if product:
            memory["links"][card_id] = product
        else:
            memory["links"].pop(card_id, None)


def key(name):
    """« MGyarados EX [Blast Geyser] » et « M Gyarados EX » donnent la même clé."""
    return re.sub(r"[^0-9a-z]", "", name.split("[")[0].lower().replace("é", "e"))


def number_order(number):
    digits = re.match(r"\d+", number)
    return (0, int(digits.group()), number) if digits else (1, 0, number)


def trusted_links(cards, links, products):
    """Les liens TCGdex qu'on peut croire : la fiche existe, porte le nom de la carte, et
    n'est donnée à aucune autre carte. TCGdex se trompe parfois (deux cartes sur une même
    fiche, une extension entière décalée) : dans le doute, pas de lien."""
    names = {c[0]: key(c[3]) for c in cards}
    shared = {}
    for card_id, product in links.items():
        shared[product] = shared.get(product, 0) + 1
    return {
        card_id: product
        for card_id, product in links.items()
        if product in products
        and shared[product] == 1
        and card_id in names
        and key(products[product]["name"]) == names[card_id]
    }


def expansion_by_names(set_cards, names_in, share=0.8):
    """Pour un set que TCGdex ne relie pas du tout à Cardmarket (promos, kits) : l'extension
    Cardmarket qui contient le plus de ses noms de cartes, si elle en contient au moins
    [share] et qu'aucune autre n'en contient autant."""
    wanted = {key(c[3]) for c in set_cards}
    if len(wanted) < 3:
        return None
    scores = sorted(((len(wanted & names), e) for e, names in names_in.items()), reverse=True)
    if not scores or scores[0][0] < share * len(wanted):
        return None
    if len(scores) > 1 and scores[1][0] == scores[0][0]:
        return None
    return scores[0][1]


def resolve(cards, memory, products):
    """{id: fiche Cardmarket} pour les cartes du catalogue.

    Par set : l'extension Cardmarket est celle de la plupart des liens sûrs. Les cartes de
    même nom (normale, full art, arc-en-ciel…) prennent les fiches de même nom de
    l'extension, rangées par numéro d'un côté et par ordre de création de l'autre, si les
    comptes tombent juste et si aucun lien sûr ne dit autre chose. Sinon seuls les liens
    sûrs comptent. Un set n'est traité qu'une fois toutes ses cartes demandées à TCGdex."""
    checked = memory["checked"]
    sure = trusted_links(cards, memory["links"], products)
    by_set = {}
    for card in cards:
        by_set.setdefault(card[1], []).append(card)
    names_in = {}
    for p in products.values():
        names_in.setdefault(p["idExpansion"], set()).add(key(p["name"]))
    found = {}
    for set_cards in by_set.values():
        if any(c[0] not in checked for c in set_cards):
            found.update({c[0]: sure[c[0]] for c in set_cards if c[0] in sure})
            continue
        expansions = {}
        for card in set_cards:
            if card[0] in sure:
                expansion = products[sure[card[0]]]["idExpansion"]
                expansions[expansion] = expansions.get(expansion, 0) + 1
        if expansions:
            expansion = max(expansions, key=expansions.get)
        else:
            expansion = expansion_by_names(set_cards, names_in)
            if expansion is None:
                continue
        pool = [p for p in products.values() if p["idExpansion"] == expansion]
        dates = sorted(p["dateAdded"] for p in pool if not p["dateAdded"].startswith("0000"))
        first = datetime.datetime.fromisoformat(dates[0]) if dates else None
        groups = {}
        for card in set_cards:
            groups.setdefault(key(card[3]), []).append(card)
        for name, group in groups.items():
            group = sorted(group, key=lambda c: number_order(c[2]))
            free = sorted((p for p in pool if key(p["name"]) == name), key=lambda p: p["idProduct"])
            if len(free) > len(group) and first:
                # Une fiche ajoutée longtemps après la sortie est une réédition, pas une des nôtres.
                free = [
                    p
                    for p in free
                    if p["dateAdded"].startswith("0000")
                    or (datetime.datetime.fromisoformat(p["dateAdded"]) - first).days <= LATE_DAYS
                ]
            paired = {c[0]: p["idProduct"] for c, p in zip(group, free)} if len(free) == len(group) else None
            if paired is not None and all(paired[c] == sure[c] for c in paired if c in sure):
                found.update(paired)
            else:
                found.update({c[0]: sure[c[0]] for c in group if c[0] in sure})
    return found


def positive(value):
    return value if isinstance(value, (int, float)) and value > 0 else None


def robust(g, suffix=""):
    """Le prix d'une fiche : la médiane de la tendance, du prix moyen et des moyennes sur 7
    et 30 jours. La tendance Cardmarket est parfois cassée (Kaimorse ex des Gardiens du
    Pouvoir : 0,02 € pour des ventes autour de 25 €) ; une médiane résiste à un chiffre fou."""
    values = sorted(
        v for v in (positive(g.get(f"{name}{suffix}")) for name in ("trend", "avg", "avg7", "avg30")) if v
    )
    if not values:
        return None
    middle = len(values) // 2
    return values[middle] if len(values) % 2 else round((values[middle - 1] + values[middle]) / 2, 2)


def price_table(links, guide):
    """{id: [normale, reverse]}, chacun la médiane des chiffres Cardmarket (voir robust)."""
    rows = {}
    for card_id, product in links.items():
        g = guide.get(product)
        if not g:
            continue
        normal = robust(g)
        reverse = robust(g, "-holo")
        if normal or reverse:
            rows[card_id] = [normal, reverse]
    return rows


def sealed_catalogue(cards, links, products, sealed, guide):
    """Les produits scellés Cardmarket rangés par set TCGdex : {set: [[fiche, nom, genre]]},
    et leurs prix {"cm:fiche": [prix, None]}. L'extension Cardmarket d'un set est celle de
    la plupart de ses cartes reliées. Les produits d'aucun set (coffrets, collections, tins
    que Cardmarket range dans des extensions fourre-tout) vont sous la clé "" ."""
    votes = {}
    for card in cards:
        product = products.get(links.get(card[0]))
        if product:
            per_set = votes.setdefault(product["idExpansion"], {})
            per_set[card[1]] = per_set.get(card[1], 0) + 1
    set_of = {expansion: max(sets, key=sets.get) for expansion, sets in votes.items()}
    by_set, rows = {}, {}
    for p in sorted(sealed.values(), key=lambda p: p["idProduct"]):
        set_id = set_of.get(p["idExpansion"], "")
        kind = (p.get("categoryName") or "").replace("Pokémon ", "")
        by_set.setdefault(set_id, []).append([p["idProduct"], p["name"], kind])
        price = robust(guide.get(p["idProduct"]) or {})
        if price:
            rows[f"cm:{p['idProduct']}"] = [price, None]
    return by_set, rows


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("out", type=pathlib.Path)
    args = parser.parse_args()
    today = datetime.date.today()
    memory_path = args.out / "liens-cardmarket.json"
    memory = json.loads(memory_path.read_text()) if memory_path.exists() else {"checked": {}, "links": {}}
    catalogue = json.loads(gzip.decompress((args.out / "en.json.gz").read_bytes()))
    cards = card_ids(catalogue)

    client = build.Client()
    asked = to_check([c[0] for c in cards], memory, today)
    def ask(card_id):
        try:
            return client.get(f"en/cards/{card_id}")
        except RuntimeError:
            return None

    with build.ThreadPoolExecutor(client.workers) as pool:
        answers = dict(zip(asked, pool.map(ask, asked)))
    remember(memory, answers, today)
    memory_path.write_text(json.dumps(memory, separators=(",", ":"), sort_keys=True))

    products = {p["idProduct"]: p for p in download(f"{CARDMARKET}/productList/products_singles_6.json")["products"]}
    guide = {g["idProduct"]: g for g in download(f"{CARDMARKET}/priceGuide/price_guide_6.json")["priceGuides"]}
    links = resolve(cards, memory, products)
    prices = price_table(links, guide)
    sealed = {p["idProduct"]: p for p in download(f"{CARDMARKET}/productList/products_nonsingles_6.json")["products"]}
    by_set, sealed_prices = sealed_catalogue(cards, links, products, sealed, guide)
    prices.update(sealed_prices)
    raw_sealed = json.dumps({"date": today.isoformat(), "sets": by_set}, separators=(",", ":")).encode()
    (args.out / "scelle.json.gz").write_bytes(gzip.compress(raw_sealed, 9, mtime=0))
    if len(prices) < 100:
        sys.exit(f"Seulement {len(prices)} prix : on garde ceux d'hier")
    out = {"date": today.isoformat(), "prices": prices}
    raw = json.dumps(out, separators=(",", ":")).encode()
    (args.out / "prix.json.gz").write_bytes(gzip.compress(raw, 9, mtime=0))
    print(
        f"cartes {len(cards)}, demandées {len(asked)}, liens TCGdex {len(memory['links'])}, "
        f"retenus {len(links)}, prix {len(prices)} dont scellé {len(sealed_prices)}",
        flush=True,
    )


if __name__ == "__main__":
    main()
