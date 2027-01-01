"""Fabrique le catalogue de cartes à partir de TCGdex (https://tcgdex.dev).

Une langue = un fichier `<langue>.json.gz`, plus un `meta.json`. Pour rester
léger pour TCGdex, on ne lit pas chaque carte une à une : les sets donnent les
cartes, puis les listes par illustrateur et par rareté les complètent.
"""

import argparse
import datetime
import gzip
import hashlib
import json
import pathlib
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor

API = "https://api.tcgdex.net/v2"
ASSETS = "https://assets.tcgdex.net"
LANGS = ["fr", "en", "ja", "id", "th"]


class Client:
    def __init__(self, workers=6, tries=4):
        self.workers = workers
        self.tries = tries

    def get(self, path):
        """Le JSON de `path`, ou None si TCGdex ne l'a pas."""
        url = f"{API}/{path}"
        for attempt in range(self.tries):
            try:
                req = urllib.request.Request(url, headers={"User-Agent": "virtualBinder"})
                with urllib.request.urlopen(req, timeout=40) as res:
                    return json.load(res)
            except urllib.error.HTTPError as e:
                if e.code == 404:
                    return None
                error = e
            except (urllib.error.URLError, TimeoutError, json.JSONDecodeError, ConnectionError) as e:
                error = e
            time.sleep(2**attempt)
        raise RuntimeError(f"{url} : {error}")

    def many(self, paths):
        with ThreadPoolExecutor(self.workers) as pool:
            return list(pool.map(self.get, paths))


def label(value):
    """Les listes TCGdex donnent selon les cas du texte ou un objet."""
    if isinstance(value, dict):
        return value.get("name") or value.get("id")
    return value


def by_attribute(client, lang, endpoint):
    """{id de carte: valeur} pour les illustrateurs ou les raretés."""
    names = [n for n in map(label, client.get(f"{lang}/{endpoint}") or []) if n]
    pages = client.many([f"{lang}/{endpoint}/{urllib.parse.quote(str(n), safe='')}" for n in names])
    found = {}
    for name, page in zip(names, pages):
        cards = page.get("cards", []) if isinstance(page, dict) else page or []
        for card in cards:
            found[card["id"]] = str(name).strip()
    return found


def by_dex(client, lang):
    """{id de carte: numéro de Pokédex} ; une carte à deux Pokémon (Reshiram & Dracaufeu GX)
    prend le plus petit. Sans ces pages, pas de tri par Pokédex, mais le catalogue reste."""
    try:
        numbers = [n for n in client.get(f"{lang}/dex-ids") or [] if isinstance(n, int)]
        pages = client.many([f"{lang}/dex-ids/{n}" for n in numbers])
    except RuntimeError as e:
        print(f"::warning::{lang} Pokédex : {e}", flush=True)
        return {}
    found = {}
    for number, page in zip(numbers, pages):
        for card in (page or {}).get("cards", []):
            found[card["id"]] = min(number, found.get(card["id"], number))
    return found


def build_lang(client, lang):
    briefs = client.get(f"{lang}/sets") or []
    sets = [s for s in client.many([f"{lang}/sets/{urllib.parse.quote(b['id'], safe='')}" for b in briefs]) if s]
    illustrators = by_attribute(client, lang, "illustrators")
    rarities = by_attribute(client, lang, "rarities")
    return pack(lang, sets, illustrators, rarities, by_dex(client, lang))


def pack(lang, sets, illustrators, rarities, dex=None):
    """Format compact : un set = [id, nom, id de série, série, sortie, nombre officiel de cartes] ;
    une carte = [set, numéro, nom, illustrateur, rareté, image] ; "dex" = {numéro de Pokédex :
    rangs des cartes dans "cards"}, à part pour que les anciennes versions de l'app lisent encore."""
    dex = dex or {}
    by_number = {}
    sets = sorted(sets, key=lambda s: (s.get("releaseDate") or "", s["id"]))
    names = sorted(set(illustrators.values()))
    kinds = sorted(set(rarities.values()))
    name_at = {n: i for i, n in enumerate(names)}
    kind_at = {n: i for i, n in enumerate(kinds)}
    out_sets, cards = [], []
    for index, s in enumerate(sets):
        serie = s.get("serie") or {}
        official = (s.get("cardCount") or {}).get("official") or 0
        out_sets.append([s["id"], s.get("name") or s["id"], serie.get("id") or "", serie.get("name") or "", s.get("releaseDate") or "", official])
        for card in s.get("cards") or []:
            number = str(card["localId"])
            usual = f"{ASSETS}/{lang}/{serie.get('id')}/{s['id']}/{number}"
            image = card.get("image")
            row = [
                index,
                number,
                card.get("name") or "?",
                name_at.get(illustrators.get(card["id"]), -1),
                kind_at.get(rarities.get(card["id"]), -1),
                0 if not image else 1 if image == usual else image,
            ]
            # L'identifiant se déduit du set et du numéro, sauf exceptions.
            if card["id"] != f"{s['id']}-{number}":
                row.append(card["id"])
            if card["id"] in dex:
                by_number.setdefault(str(dex[card["id"]]), []).append(len(cards))
            cards.append(row)
    return {"lang": lang, "sets": out_sets, "illustrators": names, "rarities": kinds, "cards": cards, "dex": by_number}


def check(new, old_count):
    """Un catalogue qui fond d'un coup est une panne de TCGdex, pas une mise à jour."""
    count = len(new["cards"])
    if count == 0 or count < old_count * 0.95:
        raise RuntimeError(f"{new['lang']} : {count} cartes contre {old_count} avant, on garde l'ancien")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("out", type=pathlib.Path)
    parser.add_argument("--langs", nargs="*", default=LANGS)
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    meta_path = args.out / "meta.json"
    meta = json.loads(meta_path.read_text()) if meta_path.exists() else {"format": 1, "langs": {}}
    client, failed = Client(), []
    for lang in args.langs:
        try:
            data = build_lang(client, lang)
            check(data, meta["langs"].get(lang, {}).get("cards", 0))
        except (RuntimeError, KeyError, TypeError) as e:
            print(f"::warning::{lang} : {e}", flush=True)
            failed.append(lang)
            continue
        raw = json.dumps(data, ensure_ascii=False, separators=(",", ":")).encode()
        (args.out / f"{lang}.json.gz").write_bytes(gzip.compress(raw, 9, mtime=0))
        drawn = sum(1 for c in data["cards"] if c[3] >= 0)
        meta["langs"][lang] = {
            "cards": len(data["cards"]),
            "sets": len(data["sets"]),
            "illustrated": drawn,
            "sha256": hashlib.sha256(raw).hexdigest(),
        }
        print(lang, meta["langs"][lang], flush=True)
    meta["updated"] = datetime.datetime.now(datetime.UTC).strftime("%Y-%m-%dT%H:%M:%SZ")
    meta_path.write_text(json.dumps(meta, indent=1))
    if len(failed) == len(args.langs):
        sys.exit("Aucune langue n'a pu être lue")


if __name__ == "__main__":
    main()
