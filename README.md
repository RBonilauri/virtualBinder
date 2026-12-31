# virtualBinder

Une collection de cartes Pokémon rangée dans des classeurs, sur Android.

- Un classeur par collection, avec ce qu'on a, ce qui est au panier et ce qui manque.
- Pour chaque carte : prix payé et provenance, état, langue, version, photo, et sa valeur du jour d'après Cardmarket, selon son état.
- Reflets selon la brillance (holo, reverse, full art, or, cosmos, Poké Ball, Master Ball), qui suivent l'inclinaison du téléphone sur la fiche. Une carte peut être dans plusieurs classeurs.
- Plusieurs personnes dans la même app, pour tenir la collection d'un proche.
- Import d'un tableur Excel, un onglet par classeur.
- Tout est sur le téléphone, utilisable sans réseau, avec sauvegarde dans un fichier.

## Installer

Télécharger `virtualbinder.apk` dans la dernière [release](https://github.com/RBonilauri/virtualBinder/releases/latest).

## Comment ça marche

| Partie | Où |
|---|---|
| App Flutter | `lib/` |
| Catalogue de cartes, refait chaque nuit depuis [TCGdex](https://tcgdex.dev) | `tool/catalogue/`, publié sur la branche `catalogue` |
| Fabrication de l'APK | `.github/workflows/apk.yml`, voir [docs/signature.md](docs/signature.md) |

Cartes, images et prix viennent de TCGdex. Projet personnel, sans lien avec Nintendo ni The Pokémon Company.
