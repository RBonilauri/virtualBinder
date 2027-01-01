# CLAUDE.md — virtualBinder

Répondre à Pickles **en français, sans emoji**.

App Android (Flutter) pour sa collection de cartes Pokémon, 0 € par mois, utilisable sans réseau. Style « sobre » choisi le 2026-12-28 : fond gris clair, encre, la couleur seulement sur les classeurs.

## Règles

- **Dépôt public** : jamais son tableur, sa collection, un prénom d'ami ni un secret. Les essais avec ses vraies données vont dans `test/zz_*`, ignoré par git.
- La collection est un fichier JSON sur le téléphone (`AppFiles`). Toute modification passe par `LibraryNotifier`. Ne jamais remplacer une collection illisible par une vide. Changer le format = augmenter `Library.format` et savoir lire l'ancien.
- Prix et provenance sont séparés. Un prix absent s'affiche comme non noté, jamais 0.
- Reconnaissance des cartes (`Catalog.match`) : dans le doute, aucune carte plutôt qu'une mauvaise.
- Prix Cardmarket (`versionKind`, règles de Pickles) : normale et holo = prix de la page de la carte ; reverse, tampon et 1re édition = prix reverse (option de la même page) ; Ball et cosmos = page Cardmarket à part, pas encore relevée. Valeur d'une carte = tendance × part selon l'état (`conditionShare`, état non noté = NM). Prix payé et valeur restent deux chiffres distincts. Sans prix Cardmarket, une carte vaut son prix payé (règle de Pickles pour les cartes obscures, promos chinoises ou indonésiennes : revente au moins au prix d'achat) ; `isEstimate` la marque, la fiche le dit, et elle ne compte pas dans les écarts.
- Relevé de prix nocturne (`tool/catalogue/prices.py`, après le catalogue) : guide des prix Cardmarket rattaché aux cartes par l'`idProduct` que donne TCGdex, gardé dans `liens-cardmarket.json` (5000 cartes demandées par nuit, sans lien redemandé après 30 jours). Lien TCGdex cru seulement si la fiche porte le nom de la carte et n'est donnée qu'à elle (TCGdex se trompe : fiches partagées, extensions décalées). Cartes de même nom d'une extension : fiches de même nom rangées par ordre de création, appariées par numéro, si les comptes tombent juste et qu'aucun lien sûr ne contredit ; fiches ajoutées plus de 180 jours après la sortie écartées. Set sans aucun lien sûr (promos BW, Gym, kits) : extension Cardmarket trouvée par les noms, si elle en contient au moins 80 % et qu'aucune autre n'en contient autant. Prix d'une fiche = médiane de tendance, prix moyen, moyennes 7 et 30 jours (la tendance seule est parfois cassée : Kaimorse ex Gardiens du Pouvoir à 0,02 €). Publie `prix.json.gz` sur la branche `catalogue` ; l'app le lit une fois par jour et demande à TCGdex les cartes qu'il ne connaît pas.
- Les prix des cartes possédées se relèvent seuls à l'ouverture (au plus un jour d'âge) ; tirer l'écran vers le bas relance catalogue, prix et recherche de mise à jour (`Refresher`).
- Reflets (`shineOf`, `ShineLayer`, `ShineCard`) : la version notée passe avant la rareté du catalogue. Effet complet (inclinaison et doigt) sur la fiche seulement ; éclat fixe à 50 % dans les classeurs, cartes possédées seulement. Animations réduites : reflet fixe. L'inclinaison passe par `tiltProvider`, remplacé dans les tests. Couleurs en incrustation (overlay), éclat en superposition (screen), plus forts près de la lumière, bords fondus par dégradés (pas de MaskFilter, inefficace ici). Réglage « Reflets sur les cartes » dans Options (`shineOnProvider`). `test/tools/shine_render_test.dart` vérifie qu'un reflet au repos ne blanchit pas la carte ; avec RENDU=1 il écrit des PNG dans build/reflets.
- Classeurs : cartes posées sur le fond, sans page simulée ; 3 colonnes ou 2 (`columnsProvider`, gardé dans `reglages.json`). Étagère : largeur des tranches selon le nombre de cartes (`spineWidth`, au plus 1,2 fois la plus petite, choix de Pickles), chaque rangée pleine prend toute la largeur, la place libre partagée à parts égales (`packShelves`).
- Accueil : propriétaires = `Person` (Moi, et les collections partagées RY, RL… ; une carte appartient à un seul), pastilles en haut plus « Tout » (`everyone`, additionne tout, pas d'onglet à soi, ajouts au premier propriétaire). Titre « propriétaire · volet ». Rangées des propriétaires et des volets sur toute la largeur, parts égales (`FillRow`), défilement de côté si elles ne tiennent pas. Icônes recherche, « À chercher », options ; carte blanche comme son tableur : nombre de cartes ou de produits en grand (doubles comptés), dessous achat | revente (+ écart « sur les n cartes payées », seules celles au prix Cardmarket connu), un appui ouvre « Chiffres ». Volets (`shelfTabProvider`) juste au-dessus du contenu, pour chaque propriétaire : « Collection » (ses classeurs), « Vrac » (`asideTab`, cartes ni dans un classeur ni dans un onglet à soi, ni scellées ; ex « Hors collection », renommé car trop long), « Scellé » (`sealedTab`, `Item.sealed` = genre dans `sealedKinds`, `isCard` = ni objet ni scellé ; valeur = prix payé tant que le scellé Cardmarket n'est pas relié), puis ses onglets à soi : listes de cartes à plat (`CardList`, `Item.listIds`, une carte y entre par une étiquette et garde ses classeurs ; « + » crée, appui long renomme ou supprime). Les onglets-collection à classeurs (`CardList.shelf`, `Binder.listId`, 1.9.0) se lisent encore mais ne se créent plus : les collections partagées sont des propriétaires. Options : « Transformer mes onglets en propriétaires » (`listsToOwners`, même nom = même propriétaire, cartes dans son vrac, retour arrière possible). Sauvegarde au format 4.
- Tri « Les plus rares » (classeurs et onglets à plat) : `rarityRank` lit la rareté du catalogue (FR, EN, JA) ou le code du tableur (C, U, R, HR = holo rare, SIR…) ; à rareté égale, par date de sortie.
- Fiche : bloc « Informations » (extension, sortie, numéro « 73/111 » via `numberLabel`, rareté, illustrateur, langue, version, état, exemplaires, classeurs, date d'ajout).
- Import : R = à lui, L et Y = les deux autres personnes, PANIER = au panier, LISTE = cherchée, le reste = manquante.
- `material_ui` remplace `package:flutter/material.dart` : ne pas mélanger.
- Cartes de l'app Pocket (série `tcgp`) exclues.

## Pas encore fait

Voir la collection des amis à distance. Il faut un projet Supabase, et les deux places gratuites sont prises (pickles_v1, majungle). Ne pas utiliser ces deux projets.

## Commandes

- `flutter analyze`, `flutter test`
- `python -m unittest test_build` dans `tool/catalogue`
- Livrer : monter `version:` dans `pubspec.yaml`, fusionner dans `main`. Voir `docs/signature.md`.
