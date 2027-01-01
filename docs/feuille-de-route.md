# virtualBinder — feuille de route (au 2027-01-01)

## Livré
- 1.1.0 : valeur du jour (Cardmarket via TCGdex) selon l'état, prix relevés seuls chaque jour, tirer pour rafraîchir, plus-value dans les stats.
- 1.2.0 : prix par version (règles ci-dessous), tris « Celles qui ont le plus monté » et « Par date de sortie », top 5 des hausses.
- 1.2.1 : classeurs rangés par date de sortie par défaut.
- 1.2.2 : ordre complet des classeurs (date de l'extension, extension, numéro dans l'ordre naturel, version, nom) ; une carte hors catalogue prend la date de son extension quand le catalogue la connaît, sinon elle va à la fin.
- 1.3.0 : reflets selon la version et la rareté.
- 1.4.0 : classeurs sans page simulée, 2 ou 3 colonnes, bloc « Informations » sur la fiche, tranches de largeur variable.
- 1.4.1 : reflets plus discrets, bords fondus, réglage « Reflets sur les cartes ».
- 1.5.0 : volets « Collection » et « Hors collection » (une carte sans classeur est hors collection), en-tête revu, tranches moins écartées.
- 1.5.1 : en-tête façon tableur (cartes en grand, achat | revente dessous), tranches à 1,2 fois au plus.
- 1.6.0 : prix depuis le guide Cardmarket chaque nuit (cartes en double comme M-Léviator EX full art comprises), message juste quand une carte n'a aucun prix.
- 1.7.0 : onglets à soi en plus de Collection et Hors collection (listes de cartes à plat, « À vendre », « Prêtées »…).
- 1.7.1 : doubles comptés dans le nombre de cartes, écart de l'en-tête expliqué, tris des classeurs dans les onglets à plat.
- 1.7.2 : « Hors collection » sans les cartes rangées dans un onglet à soi.
- 1.8.0 : tri « Les plus rares » dans les classeurs et les onglets.
- 1.8.1 : recherche, nom exact d'abord (« N » de la Collection Classique 30ᵉ Anniversaire était noyée sous les noms en N).
- 1.8.2 : sans prix Cardmarket, une carte vaut son prix payé (cartes obscures), sans compter dans les écarts.
- 1.9.0 : « + » demande le genre d'onglet : collection à classeurs (collections partagées) ou cartes à plat.
- 1.9.1 : prix Cardmarket = médiane de la tendance, du prix moyen et des moyennes 7 et 30 jours (695 tendances Cardmarket cassées, dont Kaimorse ex Gardiens du Pouvoir à 0,02 €).
- 1.10.0 : propriétaires (Moi, RY, RL, RV…) avec chacun Collection, Vrac (ex Hors collection) et Scellé ; pastille « Tout » ; onglets transformables en propriétaires depuis Options.
- 1.10.1 : rangées des propriétaires et des volets sur toute la largeur (défilent de côté si elles ne tiennent pas).
- 1.11.0 : prix Cardmarket du scellé (5 316 produits publiés chaque nuit) ; ETB, boosters et displays reliés d'office quand le produit est évident, choix dans le formulaire sinon.
- 1.11.1 : rangées sans mot coupé (« Tou t », « Collectio n ») : largeur de chaque bouton selon son texte.
- 1.12.0 : scellé cherché dans tout Cardmarket (environ 5 300 produits), même hors extension (First Partner, Jour Pokémon, Ultra-Premium, boîtes Pokémon Center), noms français des Pokémon compris ; genre « Collection » ; genre, extension et fiche remplis d'après le produit choisi.
- 1.12.1 : genre « Bundle » (6 boosters, rangés par Cardmarket parmi les displays) ; « bundle », « lot » ou « pack de 6 boosters » les trouvent.
- 1.13.0 : entonnoir à gauche de la mosaïque, dans les classeurs et les onglets à plat (vrac, onglets à soi) : nom, extension, numéro ou illustrateur, rareté, valeur du jour, extension, langue, version, état, provenance, doubles.
- 1.14.0 : tri « Par numéro de Pokédex » dans les classeurs et les onglets à plat (numéros TCGdex ajoutés au catalogue de la nuit).
- 1.15.0 : en-tête de classeur, coût des cartes cherchées au prix Cardmarket du jour (affiché seulement s'il y en a).

## Règles de prix
| Version | Prix Cardmarket |
|---|---|
| Normale, Holo | page de la carte (tendance principale) |
| Reverse, Tampon, 1re édition | prix reverse (option de la même page) |
| Ball (Poké Ball, Master Ball seulement) | page à part dans l'extension « <Set> Additionals » : V1 = Poké Ball, V2 = Master Ball |
| Cosmos récente | promo numérotée à part (ex. Seel MEP116), déjà au catalogue |
| Cosmos ancienne | à déterminer |
| Réimpression tamponnée d'une extension spéciale (ex. Trick or Trade « BOO BST 089 » = Nosferapti 089 de Styles de combat avec le tampon citrouille) | page à part dans l'extension Cardmarket spéciale, jamais le prix de la carte d'origine |

Valeur = tendance × part selon l'état : MT/NM 100 %, EX 85 %, GD 70 %, LP 60 %, PL 45 %, PO 30 %. Dans le doute : pas de prix Cardmarket ; la carte vaut alors son prix payé s'il est noté (cartes obscures, règle de Pickles du 2027-01-01).

## Constats
- Cardmarket publie chaque nuit `price_guide_6.json` et `products_singles_6.json` (downloads.s3.cardmarket.com/productCatalog/…). Les noms de produits ne disent pas la version ; les versions d'une carte partagent `idMetacard`.
- TCGdex sans image : FR 17 % (7,6 % après repli EN), JA 70 %, ID/TH environ 60 %. Pas de promos japonaises XY-P, SM-P, S-P ni des anciennes « P ».
- TCGdex n'a pas les extensions Trick or Trade : ce sont des réimpressions tamponnées, même illustration que la carte d'origine.
- McDonald's 2022 : 15 cartes chez TCGdex.
- Japonais anciens : l'extension ★VS (2001) est au catalogue, mais les noms diffèrent souvent du tableur ; l'import refuse alors de relier.
- Liens TCGdex vers Cardmarket (2026-12-31) : sur 20 359, 1 466 cartes partagent une fiche avec une autre (Phyllali GX 13 et 157) et 246 pointent vers une fiche d'un autre nom (extension ex « Team Magma vs Team Aqua » décalée, Yanmega Prime vers le Yanmega ordinaire). Règle de vérification en place ; piste suivante : comparer aussi les attaques (les noms Cardmarket les donnent entre crochets).

## À faire, dans l'ordre
1. Catalogue d'extras construit chaque nuit depuis Bulbapedia (promos japonaises XY-P, SM-P, S-P, P anciennes, PLAY ; Topsun, Cardass, Lamincards ; promos régionales ; Trick or Trade et autres réimpressions tamponnées, reliées à la carte d'origine pour l'image et l'illustrateur ; McDonald's manquants), images comprises.
2. Deuxième source d'images pour FR/EN : TCGdex, puis image EN TCGdex, puis pokemontcg.io.
3. Prix des versions à part (Ball via l'extension Additionals, Trick or Trade via son extension) : le relevé nocturne existe depuis la 1.6.0, reste la table d'extensions spéciales. En attente d'une vérification de Pickles sur Cardmarket : la sonde du 2026-12-30 trouve pour Black Bolt une extension de 175 produits avec deux versions par carte (Victini 012 : 0,06 € puis 8,87 €), pour Trick or Trade 2022 une extension de 30 produits (Nosferapti BST 089 : 0,23 €), et pour Évolutions Prismatiques une seule version supplémentaire par carte. Prévu : une table d'extensions Cardmarket spéciales tenue dans le dépôt et validée par Pickles.
4. Relier en un geste : sur une carte non reliée, la fiche propose les cartes du catalogue de même extension et même numéro, à confirmer d'un appui.
5. Images des rééditions sans image (Collection Classique 30ᵉ Anniversaire : aucune image chez TCGdex) depuis la carte d'origine.
6. Images de remplacement JA/ID/TH depuis la version internationale (même Pokémon, même illustrateur), avec mention.
7. Formulaire à la main sans photo obligatoire.
8. Sous-titre de fiche qui répète le numéro.

## Vrac et scellé
Vrac (ex Hors collection) livré en 1.5.0, renommé en 1.10.0. Scellé depuis la 1.10.0 : valeur = prix payé. Prix Cardmarket du scellé depuis la 1.11.0. Pistes : vendre depuis ces volets (lien avec la compta Cardmarket), origine « Booster » proposée d'office à l'ajout en vrac.
