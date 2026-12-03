# virtualBinder — Backend & catalogue Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Une base Supabase contenant tout le catalogue TCGdex (fr, en, ja, id, th) avec illustrateurs, raretés normalisées, illustrations regroupées et prix Cardmarket, tenue à jour chaque nuit, plus le schéma membres / collections / listes protégé par RLS.

**Architecture:** Migrations SQL versionnées dans `supabase/migrations/`, appliquées au projet Supabase `virtualbinder`. Un paquet Python `vbsync` (client TCGdex asynchrone + fonctions de transformation pures + écriture Postgres) lancé par GitHub Actions chaque nuit. L'app Flutter fait l'objet d'un second plan, écrit après celui-ci.

**Tech Stack:** Supabase (Postgres 17, Auth, RLS), Python 3.12, httpx, psycopg 3, pytest, respx, GitHub Actions.

**Spec:** `docs/superpowers/specs/2026-12-03-virtualbinder-design.md`

## Global Constraints

- Tout gratuit : offre gratuite Supabase (500 Mo base), GitHub Actions gratuit, TCGdex sans clé.
- Langues du catalogue : `fr`, `en`, `ja`, `id`, `th`. Langues « internationales » (même `tcgdex_id`, même illustration) : `en`, `fr`.
- La synchro ne modifie jamais une ligne `source = 'custom'` ni un lien `card_artwork.link_source = 'manual'`.
- Aucune donnée lisible sans être membre (profil existant) ; inscription uniquement avec un code d'invitation non utilisé.
- Aucun secret dans le dépôt (public) : URL de base et clés uniquement en secrets GitHub.
- États : `MT, NM, EX, GD, LP, PL, PO`. Variantes : `normal, reverse, holo, firstEdition`.
- Prix : Cardmarket EUR, `trend` / `avg30` et leurs équivalents `-holo` ; absent → `NULL` (affiché « — »).
- Commits en fin de message : `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. Carte sans bloc `pricing` ou sans `cardmarket` → prix `NULL`, pas d'erreur. (test Task 4)
2. Carte sans illustrateur (vieilles promos) → `illustrator NULL`, illustration à part, jamais rattachée automatiquement. (tests Task 4 et 5)
3. Une requête TCGdex qui échoue (404/5xx/timeout) au milieu d'un import → 3 essais puis la carte est sautée, l'import continue et le set reste incomplet pour être repris la nuit suivante. (test Task 7)
4. Même illustrateur écrit différemment (« Tetsuya Koizumi » / « tetsuya koizumi ») → même clé d'illustration. (test Task 5)
5. Inscription sans code ou avec un code déjà utilisé → refusée ; un utilisateur connecté sans profil ne lit rien. (test Task 3)

---

## File Structure

```
supabase/migrations/20261203000001_catalogue.sql   sets, cards, artworks, card_artwork
supabase/migrations/20261203000002_membres.sql     profiles, invites, trigger d'inscription, is_member/is_admin, RLS catalogue
supabase/migrations/20261203000003_collections.sql collections, items, lists, list_members, list_entries + RLS
supabase/tests/rls_test.sql                        assertions RLS dans une transaction annulée
sync/pyproject.toml
sync/vbsync/tcgdex.py      client HTTP TCGdex
sync/vbsync/mapping.py     JSON TCGdex → lignes (pur)
sync/vbsync/rarity.py      normalisation des raretés (pur)
sync/vbsync/artworks.py    décision de rattachement aux illustrations (pur)
sync/vbsync/db.py          lecture/écriture Postgres
sync/vbsync/cli.py         commandes import / link-artworks / prices
sync/tests/fixtures/*.json
sync/tests/test_*.py
.github/workflows/tests.yml
.github/workflows/sync.yml
```

---

### Task 1: Projet Supabase et migration catalogue

**Files:**
- Create: `supabase/migrations/20261203000001_catalogue.sql`, `README.md` (section « Backend »)

**Interfaces:**
- Produces: tables `sets`, `cards`, `artworks`, `card_artwork` (colonnes ci-dessous, utilisées par Tasks 2–8).

- [ ] **Step 1: Créer le projet** via l'outil Supabase `create_project` : nom `virtualbinder`, région `eu-west-3` (Paris), organisation `Pickles` (`lopnchveidyannbjahyd`), offre gratuite. Noter le `project_ref` dans le README.

- [ ] **Step 2: Écrire la migration**

```
sets(id text pk,                      -- '{lang}:{tcgdex_set_id}' ou uuid texte pour un set custom
     lang text not null, tcgdex_id text, name text not null, serie text,
     release_date date, card_count int, logo_url text,
     source text not null default 'tcgdex' check (source in ('tcgdex','custom')),
     created_by uuid, created_at timestamptz default now())
cards(id uuid pk default gen_random_uuid(),
      tcgdex_id text, lang text not null, set_id text not null references sets,
      local_id text, name text not null, illustrator text,
      rarity_raw text, rarity text not null default 'other',
      category text, hp int, types text[], dex_ids int[], image_url text,
      variants jsonb not null default '{}',
      cm_trend numeric, cm_avg30 numeric, cm_trend_holo numeric, cm_avg30_holo numeric,
      manual_price numeric, price_updated_at timestamptz,
      source text not null default 'tcgdex' check (source in ('tcgdex','custom')),
      created_by uuid, notes text, created_at timestamptz default now(),
      unique (tcgdex_id, lang))
artworks(id uuid pk default gen_random_uuid(), illustrator text, key text, created_at timestamptz default now())
card_artwork(card_id uuid pk references cards on delete cascade,
             artwork_id uuid not null references artworks on delete cascade,
             link_source text not null check (link_source in ('auto','manual')))
```
Index : `cards(set_id)`, `cards(lower(illustrator))`, `cards(lang)`, `artworks(key)`, `card_artwork(artwork_id)`, et un index trigram `cards using gin (name gin_trgm_ops)` (extension `pg_trgm`) pour la recherche par nom.

- [ ] **Step 3: Appliquer** via `apply_migration` (name `catalogue`), puis `list_tables` → attendu : les 4 tables présentes.

- [ ] **Step 4: Commit** `feat(db): schéma catalogue`

---

### Task 2: Membres, invitations, RLS catalogue

**Files:**
- Create: `supabase/migrations/20261203000002_membres.sql`

**Interfaces:**
- Consumes: tables Task 1.
- Produces: `profiles(id uuid pk references auth.users on delete cascade, pseudo text unique not null, is_admin bool not null default false, created_at)`, `invites(code text pk, created_by uuid, used_by uuid, used_at timestamptz)`, fonctions `public.is_member() returns boolean` et `public.is_admin() returns boolean` (`security definer`, `stable`, basées sur `auth.uid()`).

- [ ] **Step 1: Écrire la migration**
  - Trigger `after insert on auth.users` → fonction `handle_new_user()` (`security definer`) : lit `raw_user_meta_data->>'invite_code'` et `->>'pseudo'` ; si aucune ligne `invites` avec ce code et `used_by is null` → `raise exception 'invite_invalide'` (l'inscription échoue) ; sinon insère le profil et marque l'invitation utilisée.
  - RLS activée sur les 4 tables catalogue + `profiles` + `invites`.
  - `sets`, `cards`, `artworks`, `card_artwork` : `select` si `is_member()`.
  - `sets`, `cards` : `insert` si `is_member() and source = 'custom' and created_by = auth.uid()` ; `update`/`delete` si `source = 'custom' and (created_by = auth.uid() or is_admin())`.
  - `card_artwork`, `artworks` : `insert/update/delete` si `is_admin()` (liens manuels).
  - `profiles` : `select` si `is_member()` ; `update` de sa propre ligne sauf `is_admin`.
  - `invites` : `select/insert` si `is_member()` avec `created_by = auth.uid()`.
- [ ] **Step 2: Appliquer** (`apply_migration`, name `membres`).
- [ ] **Step 3: Commit** `feat(db): membres sur invitation et RLS catalogue`

---

### Task 3: Collections, listes, RLS et tests RLS

**Files:**
- Create: `supabase/migrations/20261203000003_collections.sql`, `supabase/tests/rls_test.sql`

**Interfaces:**
- Produces (pour le plan Flutter) :
```
collections(id uuid pk, owner_id uuid not null default auth.uid() references profiles on delete cascade,
            name text not null, parent_id uuid references collections on delete cascade, position int default 0)
items(id uuid pk, owner_id uuid not null default auth.uid() references profiles on delete cascade,
      card_id uuid not null references cards on delete restrict,
      collection_id uuid references collections on delete set null,
      quantity int not null default 1 check (quantity > 0),
      condition text not null default 'NM' check (condition in ('MT','NM','EX','GD','LP','PL','PO')),
      variant text not null default 'normal' check (variant in ('normal','reverse','holo','firstEdition')),
      graded bool not null default false, grade_company text, grade_value numeric,
      purchase_price numeric, notes text, photo_path text, created_at timestamptz default now())
lists(id uuid pk, owner_id uuid not null default auth.uid() references profiles on delete cascade, name text not null,
      kind text not null default 'free' check (kind in ('want','trade','free')),
      visibility text not null default 'private' check (visibility in ('private','members','shared')),
      created_at timestamptz default now())
list_members(list_id uuid references lists on delete cascade, user_id uuid references profiles on delete cascade,
             role text not null check (role in ('viewer','editor')), primary key (list_id, user_id))
list_entries(id uuid pk, list_id uuid not null references lists on delete cascade,
             card_id uuid not null references cards, quantity int not null default 1 check (quantity > 0),
             condition_min text, note text)
```
- RLS : `collections`/`items` lisibles par tout membre, modifiables par `owner_id = auth.uid()`. `lists` lisible si propriétaire, ou `visibility = 'members'`, ou présence dans `list_members` ; modifiable par le propriétaire. `list_entries` lisible comme sa liste ; modifiable par le propriétaire ou un `list_members.role = 'editor'`. `list_members` géré par le propriétaire de la liste.

- [ ] **Step 1: Écrire `supabase/tests/rls_test.sql`** : `begin;` … `rollback;`. En rôle `postgres` : créer deux invitations, insérer deux utilisateurs dans `auth.users` avec `raw_user_meta_data` `{"invite_code": …, "pseudo": …}` (A et B), puis tenter un troisième avec un code déjà utilisé et un quatrième sans code. Puis `set local role authenticated; set local request.jwt.claims = '{"sub":"<A>"}'` et assertions en blocs `DO $$ … raise exception 'ECHEC: …' $$` :
  - inscription avec code utilisé → exception `invite_invalide` ; sans code → `invite_invalide`
  - A insère un item et une collection → OK ; A met à jour l'item de B → 0 ligne touchée
  - A lit les items de B → visibles
  - liste `private` de B invisible pour A ; visible après ajout de A dans `list_members` ; A `viewer` ne peut pas insérer d'entrée, A `editor` peut
  - A insère une carte `source='tcgdex'` → refusé ; `source='custom'` → OK
  - claims d'un uuid sans profil → `select count(*) from cards` = 0
  - Fin : `select 'RLS OK';`
- [ ] **Step 2: Exécuter avant la migration** via `execute_sql` → attendu : erreur (tables `items` absentes).
- [ ] **Step 3: Écrire et appliquer la migration** (name `collections`).
- [ ] **Step 4: Ré-exécuter le test** → attendu : `RLS OK`, et aucune ligne créée (transaction annulée).
- [ ] **Step 5: `get_advisors` (security)** → attendu : aucune table publique sans RLS.
- [ ] **Step 6: Commit** `feat(db): collections, listes et RLS testée`

---

### Task 4: Transformation TCGdex → lignes (pur)

**Files:**
- Create: `sync/pyproject.toml`, `sync/vbsync/__init__.py`, `sync/vbsync/rarity.py`, `sync/vbsync/mapping.py`, `sync/tests/fixtures/card_en_full.json`, `card_ja_no_pricing.json`, `card_no_illustrator.json`, `set_en.json`, `sync/tests/test_mapping.py`, `sync/tests/test_rarity.py`

**Interfaces:**
- Produces:
  - `normalize_rarity(raw: str | None) -> str`
  - `@dataclass(frozen=True) SetRow(id, lang, tcgdex_id, name, serie, release_date: date | None, card_count: int | None, logo_url)`
  - `@dataclass(frozen=True) CardRow(tcgdex_id, lang, set_id, local_id, name, illustrator, rarity_raw, rarity, category, hp, types: list[str], dex_ids: list[int], image_url, variants: dict, cm_trend, cm_avg30, cm_trend_holo, cm_avg30_holo)`
  - `@dataclass(frozen=True) Prices(cm_trend, cm_avg30, cm_trend_holo, cm_avg30_holo)` (tous `float | None`)
  - `set_to_row(data: dict, lang: str) -> SetRow` ; `card_to_row(data: dict, lang: str) -> CardRow` ; `prices_from(data: dict) -> Prices`

Fixtures : JSON réalistes écrits à la main d'après le format TCGdex (`id, localId, name, illustrator, rarity, category, hp, types, dexId, image, variants{normal,reverse,holo,firstEdition}, set{id,name,cardCount{total,official}}, pricing{cardmarket{unit,trend,avg30,trend-holo,avg30-holo,…}}`). Le jeu `set_en.json` : `id, name, serie{id,name}, releaseDate, cardCount{total}, logo, cards[{id,localId,name,image}]`.

- [ ] **Step 1: Tests de rareté** (`test_rarity.py`), table exacte à couvrir (comparaison en minuscules, espaces rognés) :

| Canonique | Valeurs brutes |
|---|---|
| `common` | Common, Commune, C |
| `uncommon` | Uncommon, Peu Commune, U |
| `rare` | Rare, R |
| `holo_rare` | Rare Holo, Holo Rare |
| `double_rare` | Double rare, RR |
| `triple_rare` | RRR |
| `ultra_rare` | Ultra Rare, SR |
| `illustration_rare` | Illustration rare, AR |
| `special_illustration_rare` | Special illustration rare, SAR |
| `hyper_rare` | Hyper rare, UR |
| `secret_rare` | Secret Rare, Rare Secrète |
| `shiny` | Shiny rare, Shiny Ultra Rare, S, SSR |
| `ace_spec` | ACE SPEC Rare, ACE |
| `promo` | Promo, PR |
| `other` | toute autre valeur, `None`, `""` |

Test paramétré `test_normalize_rarity(raw, expected)` sur chaque ligne + `normalize_rarity("  ultra RARE ") == "ultra_rare"`.

- [ ] **Step 2: Tests de mapping** (`test_mapping.py`)
  - `test_card_full` : `card_to_row(card_en_full, "en")` → `set_id == "en:swsh3"`, `illustrator == "Tetsuya Koizumi"`, `rarity == "uncommon"`, `dex_ids == [162]`, `image_url == "<image>/high.webp"`, `cm_trend`/`cm_trend_holo` égaux aux valeurs du fixture.
  - `test_card_without_pricing` : fixture JA sans `pricing` → les 4 prix `None`.
  - `test_card_without_illustrator` → `illustrator is None`, pas d'exception.
  - `test_set_row` : `id == "en:<id>"`, `release_date == date(…)`, `card_count == cardCount.total`.
- [ ] **Step 3: Lancer** `cd sync && pip install -e .[test] && pytest -q` → attendu : FAIL (import impossible).
- [ ] **Step 4: Implémenter** `rarity.py` et `mapping.py` (illustrateur : `strip()`, chaîne vide → `None`).
- [ ] **Step 5: Lancer** `pytest -q` → attendu : tout PASS.
- [ ] **Step 6: Commit** `feat(sync): transformation des cartes TCGdex`

---

### Task 5: Rattachement aux illustrations (pur)

**Files:**
- Create: `sync/vbsync/artworks.py`, `sync/tests/test_artworks.py`

**Interfaces:**
- Consumes: `CardRow` (Task 4).
- Produces:
  - `INTERNATIONAL = {"en", "fr"}` ; `LANG_ORDER = ["en", "fr", "ja", "id", "th"]`
  - `artwork_key(illustrator: str | None, dex_ids: list[int], category: str | None) -> str | None` : `None` si illustrateur absent ou `dex_ids` vide ; sinon `"{illustrateur en minuscules, espaces multiples réduits}|{dex triés joints par ','}|{category en minuscules}"`.
  - `@dataclass Existing(artwork_id: str)` ; `@dataclass New(key: str | None)`
  - `decide(lang: str, tcgdex_id: str | None, key: str | None, intl_artwork: str | None, candidates: list[str]) -> Existing | New`

Règles : langue internationale → `Existing(intl_artwork)` si fourni, sinon `New(key)`. Autre langue → `key is None` → `New(None)` ; exactement un candidat → `Existing(candidat)` ; sinon `New(key)`.

- [ ] **Step 1: Tests**
  - `test_key_normalizes_case_and_spaces` : `artwork_key("Tetsuya  Koizumi ", [162], "Pokemon") == artwork_key("tetsuya koizumi", [162], "pokemon")`
  - `test_key_none_without_illustrator` / `test_key_none_without_dex`
  - `test_fr_joins_en` : `decide("fr", "swsh3-136", k, "A1", []) == Existing("A1")`
  - `test_ja_single_candidate` → `Existing`
  - `test_ja_ambiguous` (2 candidats) → `New(k)` ; `test_ja_no_candidate` → `New(k)` ; `test_trainer_no_key` → `New(None)`
- [ ] **Step 2: Lancer** → FAIL. **Step 3: Implémenter.** **Step 4: Lancer** → PASS.
- [ ] **Step 5: Commit** `feat(sync): rattachement aux illustrations`

---

### Task 6: Client TCGdex

**Files:**
- Create: `sync/vbsync/tcgdex.py`, `sync/tests/test_tcgdex.py`

**Interfaces:**
- Produces: `class TcgdexClient(base_url="https://api.tcgdex.net/v2", concurrency=8, retries=3, timeout=20.0)` utilisable en `async with` ; méthodes `async list_sets(lang) -> list[dict]`, `async get_set(lang, set_id) -> dict`, `async get_card(lang, card_id) -> dict | None` (`None` après échec des essais ou 404), `async get_cards(lang, ids: list[str]) -> list[dict]` (parallèle, borné par un sémaphore, ignore les `None`).

- [ ] **Step 1: Tests (respx)**
  - `test_get_card_retries_then_succeeds` : 2 réponses 503 puis 200 → dict retourné, 3 appels.
  - `test_get_card_gives_up` : 503 permanent → `None`, 3 appels.
  - `test_get_card_404` → `None`, 1 appel.
  - `test_get_cards_skips_failures` : 3 ids dont 1 en 404 → 2 dicts.
- [ ] **Step 2: Lancer** → FAIL. **Step 3: Implémenter** (backoff 1 s, 2 s entre essais ; `User-Agent: virtualBinder-sync`). **Step 4: Lancer** → PASS.
- [ ] **Step 5: Commit** `feat(sync): client TCGdex avec reprises`

---

### Task 7: Écriture en base et commandes

**Files:**
- Create: `sync/vbsync/db.py`, `sync/vbsync/cli.py`, `sync/tests/test_db.py`, `sync/tests/test_cli.py`, `sync/tests/conftest.py`

**Interfaces:**
- Consumes: Tasks 4–6, tables Task 1.
- Produces:
  - `class Db(dsn: str)` : `card_count(set_id) -> int`, `upsert_set(SetRow)`, `upsert_cards(list[CardRow]) -> int` (`on conflict (tcgdex_id, lang) do update`, jamais sur `source='custom'`), `unlinked_cards(lang) -> list[tuple[card_id, tcgdex_id, key]]`, `intl_artwork(tcgdex_id) -> str | None`, `artworks_with_key(key) -> list[str]`, `link(card_id, Existing | New)`, `cards_needing_prices(weekday: int) -> list[tuple[card_id, tcgdex_id, lang]]`, `update_prices(card_id, Prices)`.
  - CLI `python -m vbsync.cli <commande>`, DSN lu dans `SUPABASE_DB_URL` :
    - `import [--lang L …]` : pour chaque langue de `LANG_ORDER`, chaque set de `list_sets` dont `card_count(set_id) < cardCount.total` → `get_set`, `get_cards`, `upsert_set`, `upsert_cards`. Journalise les cartes sautées.
    - `link-artworks` : langues dans `LANG_ORDER`, cartes sans lien → `decide` → `link` (lien `auto`).
    - `prices` : `cards_needing_prices(jour de la semaine 0–6)` = cartes présentes dans `items` ou `list_entries` **plus** les cartes où `abs(hashtext(id::text)) % 7 = jour` ; prix lus sur `/en/cards/{tcgdex_id}` pour `en`/`fr`, sur la langue de la carte sinon ; `price_updated_at = now()`.

`conftest.py` : fixture `db` qui applique `20261203000001_catalogue.sql` sur le Postgres de test (`TEST_DB_URL`, en local `docker run postgres:17`, en CI service container) puis vide les tables entre tests.

- [ ] **Step 1: Tests**
  - `test_upsert_is_idempotent` : 2 × `upsert_cards` des mêmes lignes → `count(*)` inchangé, prix mis à jour.
  - `test_upsert_never_touches_custom` : carte `source='custom'` avec même `(tcgdex_id, lang)` inexistante côté TCGdex → inchangée après import.
  - `test_link_keeps_manual` : carte liée `manual` → absente de `unlinked_cards`.
  - `test_import_resumes_incomplete_set` (client factice) : 1re passe avec une carte en échec → set incomplet ; 2e passe → set complet, aucune autre requête pour les sets complets.
  - `test_link_artworks_fr_en_same_artwork` : carte en + fr même `tcgdex_id` → même `artwork_id`.
  - `test_prices_owned_cards_first` : carte présente dans `items` toujours dans `cards_needing_prices`, quel que soit le jour. (Pour ce test, `conftest` crée une table `items(card_id uuid)` minimale.)
- [ ] **Step 2: Lancer** `pytest -q` → FAIL. **Step 3: Implémenter.** **Step 4: Lancer** → PASS.
- [ ] **Step 5: Commit** `feat(sync): import, illustrations et prix en base`

---

### Task 8: GitHub Actions et premier remplissage

**Files:**
- Create: `.github/workflows/tests.yml`, `.github/workflows/sync.yml`, section « Synchro » du `README.md`

**Interfaces:**
- Consumes: CLI Task 7. Secret GitHub `SUPABASE_DB_URL` (chaîne de connexion du pooler Supabase, mode session).

- [ ] **Step 1: `tests.yml`** : sur push/PR, service `postgres:17`, `pip install -e sync[test]`, `pytest -q` avec `TEST_DB_URL`.
- [ ] **Step 2: `sync.yml`** : `schedule: cron "17 2 * * *"` (≈ 3 h 17 Paris) + `workflow_dispatch` avec entrée `langs` ; étapes `import`, `link-artworks`, `prices` ; `timeout-minutes: 340`.
- [ ] **Step 3: Pousser** ; attendu : `tests.yml` vert sur GitHub.
- [ ] **Step 4: Pickles ajoute le secret** `SUPABASE_DB_URL` (le README explique où le copier dans Supabase). Étape manuelle, à lui demander.
- [ ] **Step 5: Premier remplissage** : lancer `sync.yml` à la main pour `en`, puis `fr`, `ja`, `id`, `th`. Vérifier via `execute_sql` :
  - `select lang, count(*) from cards group by lang` → toutes les langues non vides
  - `select count(*) from cards where illustrator is not null` → majorité des cartes
  - `select count(*) from artworks a join card_artwork ca on ca.artwork_id = a.id group by a.id having count(*) > 1 limit 1` → au moins une illustration partagée
  - `select pg_size_pretty(pg_database_size(current_database()))` → bien sous 500 Mo
- [ ] **Step 6: Créer la première invitation** pour Pickles via `execute_sql` (code aléatoire, jamais commité) et la lui transmettre ; après son inscription, `update profiles set is_admin = true where pseudo = '<son pseudo>'`.
- [ ] **Step 7: Commit** `ci: tests et synchro nocturne`
