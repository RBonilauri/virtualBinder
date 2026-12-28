# virtualBinder — design

Date : 2026-12-03 · Statut : validé par Pickles (2026-12-03)

> **Mise à jour du 2026-12-28 : ce qui a été construit (version 1.0) diffère sur ces points.**
>
> - **Pas de Supabase pour l'instant** : les deux projets gratuits sont pris (pickles_v1, majungle). La collection est un fichier sur le téléphone, avec sauvegarde et restauration. Les comptes, la vue des collections des amis à distance, les listes partagées en écriture et la version web pour iPhone viendront avec un projet Supabase.
> - **Catalogue** : fabriqué chaque nuit par GitHub Actions depuis TCGdex (FR, EN, JA, ID, TH), publié sur la branche `catalogue`, téléchargé par l'app.
> - **Plusieurs personnes dans une même app** : Pickles tient aussi les collections de son frère et d'un ami.
> - **Statut par ligne** : je l'ai, au panier, je la cherche, manquante. **Prix et provenance séparés.** Une carte peut être dans plusieurs classeurs. Les objets (cartes postales, peluches…) sont acceptés.
> - **Import du tableur** (.xlsx, un onglet par classeur).
> - **Prix Cardmarket** : relevés à la demande par l'app, pour les versions normale, reverse et holo.
> - **Style** : version « sobre ».
> - **Mises à jour** : releases GitHub, proposées dans l'app.

## 1. Intention

Pickles collectionne les cartes Pokémon, beaucoup **par illustrateur**, et possède des éditions que les outils existants ignorent (promo Indomaret en indonésien, Topsun, Cardass, Lamincards, promos Build-A-Bear / Toys"R"Us…). Il veut une app pour :

- tenir sa collection en détail, avec un prix approximatif par carte ;
- la ranger en sous-collections, faire des listes ;
- la montrer à ses amis, et voir la leur (chacun a sa propre collection) ;
- suivre son avancement par artiste et des stats (nombre d'UR, répartition des états…).

Utilisateurs au départ : Pickles (Android) et son amie (iPhone), puis quelques proches.

## 2. Objectifs / non-objectifs / anti-objectifs

**Objectifs**
- Catalogue commun contenant **toutes les cartes** (FR, EN, JA, ID, TH), mis à jour automatiquement à chaque sortie ; chaque carte porte son illustrateur.
- Ajout de cartes hors catalogue (éditions exotiques) dans ce même catalogue commun.
- Collection personnelle : quantité, état, langue, variante, sous-collection, notes.
- Prix approximatif (Cardmarket, EUR) par carte, rafraîchi chaque jour.
- Listes (privées, partagées en lecture seule, ou partagées en écriture).
- Voir les collections des autres membres.
- Page de stats + avancement par artiste.
- **Tout gratuit.**

**Non-objectifs (v1)**
- Export Cardmarket (prévu en v2 : export texte/CSV d'une liste ; l'import direct dans Cardmarket reste à vérifier).
- Scan de carte par photo.
- Publication sur les stores.
- Prix par langue (Cardmarket ne distingue pas la langue dans ses prix de tendance).

**Anti-objectifs** (l'app échoue même si elle « marche ») :
- Ajouter une carte prend plus de quelques secondes (recherche lente, trop de champs obligatoires).
- Une édition exotique est impossible à saisir parce que le modèle suppose une carte officielle.
- Une collection est visible par n'importe qui sur internet.
- Un coût mensuel apparaît.

## 3. Contraintes

- Gratuit : pas de compte développeur Apple, pas de serveur payant.
- Android : APK installé à la main (comme ivHelper, via GitHub Releases).
- iPhone : **application web** ajoutée à l'écran d'accueil depuis Safari (validé par Pickles).
- Supabase offre gratuite : 500 Mo de base, 1 Go de stockage fichiers, projet mis en pause après 7 jours sans activité. Une offre gratuite = 2 projets actifs ; Pickles a déjà `pickles_v1` (en pause), donc une place est libre.
- TCGdex : API gratuite sans clé, données communautaires (quelques prix ou IDs Cardmarket peuvent être faux ou absents).

## 4. Approches envisagées

| | A. Flutter + Supabase + catalogue copié (retenue) | B. Flutter + Firebase | C. Catalogue interrogé en direct sur TCGdex |
|---|---|---|---|
| Stats / avancement artiste | requêtes SQL simples | à recalculer côté app ou compteurs maintenus à la main | impossible sans tout télécharger |
| Partage / droits | règles dans la base (RLS) | règles Firestore, OK | — |
| Photos cartes perso | 1 Go gratuit | Storage exige le plan Blaze (carte bancaire) | — |
| Risque | pause après 7 j d'inactivité → contournée par la synchro nocturne | aucun | dépendance totale à TCGdex à chaque écran |

C a été écarté par Pickles (« je veux une base avec toutes les cartes »). A choisi pour les stats et le stockage photo.

## 5. Ce qui a été décidé

- **App** : Flutter, une seule base de code → build web (iPhone + PC) et APK Android.
- **Backend** : Supabase (Postgres, Auth, Storage, RLS).
- **Catalogue** : copie complète de TCGdex dans notre base, langues **fr, en, ja, id, th** ; une même carte dans deux langues = deux entrées distinctes.
- **Éditions exotiques** : ajoutées à la main dans le catalogue commun, visibles par tous les membres, avec mention de qui l'a ajoutée.
- **Synchro** : tâche GitHub Actions planifiée chaque nuit : nouvelles extensions/cartes + prix. Elle garde aussi le projet Supabase actif.
- **Comptes** : chacun a son compte et sa collection ; les membres peuvent regarder les collections des autres.

## 6. Modèle de données (proposition)

```
sets            id, lang, name, serie, release_date, card_count, logo_url, source ('tcgdex'|'custom')
cards           id (uuid), tcgdex_id (nullable), lang, set_id, local_id (n° dans le set),
                name, illustrator, rarity, category, hp, types[], image_url,
                variants (normal/reverse/holo/firstEdition dispo),
                cm_price_trend, cm_price_avg30, price_updated_at,
                source ('tcgdex'|'custom'), created_by (nullable), notes
                unique(tcgdex_id, lang)
artworks        id, illustrator, label           -- une illustration, toutes langues confondues
card_artwork    card_id → artwork_id, link_source ('auto'|'manual')
profiles        id (= auth user), pseudo, avatar_url
collections     id, owner_id, name, parent_id (nullable → sous-collections), position
items           id, owner_id, card_id, collection_id (nullable), quantity,
                condition (MT/NM/EX/GD/LP/PL/PO), variant, language_override?,
                graded (bool), grade_company, grade_value, purchase_price?, notes, photo_url?, created_at
lists           id, owner_id, name, kind ('want'|'trade'|'free'), visibility ('private'|'members'|'shared')
list_members    list_id, user_id, role ('viewer'|'editor')
list_entries    list_id, card_id, quantity, condition_min?, note
```

- « Cartes perso » : `source = 'custom'`, set éventuellement custom (ex. « Topsun 1997 »), prix saisi à la main dans `cm_price_trend` (ou champ `manual_price`).
- **Illustrations** : les cartes FR et EN d'une même carte internationale partagent le même `tcgdex_id` → regroupées automatiquement sous une illustration. Les cartes JA/ID/TH ont des identifiants différents : la synchro propose un rattachement automatique quand illustrateur + n° Pokédex + catégorie désignent une seule illustration internationale ; sinon la carte reste seule. Un écran admin permet de lier / délier à la main (ex. carte holo en JA mais pas en occident → déliée, donc comptée à part).
- Le prix d'une carte JA est souvent absent : afficher « — » plutôt qu'un faux prix.

## 7. Écrans (v1)

1. **Catalogue / recherche** : par nom, artiste, set, numéro ; filtres langue/rareté ; bouton « + » sur chaque carte → ajout rapide (quantité 1, état NM, collection par défaut, modifiable ensuite).
2. **Ma collection** : grille d'images (classeur), arbre de sous-collections, tri/filtre (artiste, set, rareté, état, valeur).
3. **Fiche carte** : toutes les infos catalogue + mes exemplaires + prix.
4. **Ajouter une carte perso** : formulaire (nom, artiste, set/édition, langue, n°, rareté, photo, prix manuel).
5. **Listes** : créer, ajouter des cartes, partager (lecture seule / à plusieurs).
6. **Membres** : liste des membres → consulter leur collection et leurs listes visibles.
7. **Stats** : valeur totale, nombre de cartes, par rareté (ex. combien d'UR), par état, par langue, par set ; **avancement par artiste** compté par illustration : posséder une carte dans une langue coche l'illustration pour toutes les langues qui y sont rattachées.
8. **Réglages** : profil, langue d'affichage du catalogue, déconnexion.

## 8. Synchro catalogue

- Script (Python ou Dart CLI) lancé par GitHub Actions, cron nocturne.
- Lit la liste des sets par langue sur TCGdex, insère les sets/cartes manquants, met à jour illustrateur/rareté/image si changés, puis met à jour les prix Cardmarket.
- Utilise la clé service Supabase stockée en secret GitHub ; ne touche jamais aux lignes `source = 'custom'`.
- Premier remplissage : même script, lancé à la main.

## 9. Distribution

- Web : build Flutter web publié sur GitHub Pages (ou Cloudflare Pages) par GitHub Actions ; l'amie l'ajoute à son écran d'accueil.
- Android : APK compilé par GitHub Actions, publié en Release.

## 10. Décisions prises par Claude (à vérifier par Pickles)

- **Inscription sur invitation** : l'app web est publique, donc la création de compte exige un code d'invitation ; sans ça, n'importe qui pourrait voir les collections.
- **Connexion** : e-mail + mot de passe (Supabase Auth), identique sur web et Android.
- **Visibilité** : tout membre voit la collection complète des autres membres (petit cercle) ; les listes ont leur propre visibilité.
- **Variantes** : normale / reverse / holo / 1re édition distinguées dans la collection et les stats.
- **Raretés** : normalisées sur une échelle commune pour les stats (les noms diffèrent entre FR, EN et JA : « UR », « Ultra Rare », « Ultra-Rare »…), le libellé d'origine reste affiché.
- **États** : échelle Cardmarket (MT, NM, EX, GD, LP, PL, PO) + gradation optionnelle (PCA, PSA…).
- **Cartes perso** : modifiables par leur créateur et par Pickles (admin).
- **Photos** : compressées (~200 Ko) avant envoi, soit environ 5 000 photos dans le 1 Go gratuit.

## 11. Réponses de Pickles

1. Avancement par artiste : une illustration possédée dans une langue compte pour les autres langues, sauf différence majeure entre versions (ex. holo en JA, pas en occident) → modèle `artworks` ci-dessus.
2. Indonésien et thaï ajoutés au catalogue.
3. Toutes les décisions de la section 10 validées.

**Limite connue** : le rattachement automatique JA/ID/TH ↔ international ne sera pas parfait ; les cas ambigus restent séparés jusqu'à correction manuelle.

## 12. Laissé au constructeur

- Structure du code Flutter, gestion d'état, navigation.
- Choix Python vs Dart pour le script de synchro.
- Pagination / cache des images.
- Design visuel (thème, couleurs).
