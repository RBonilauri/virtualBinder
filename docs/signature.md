# Clé de signature et mises à jour

Chaque envoi sur `main` fabrique une version, publiée dans les **Releases** du dépôt. L'app la propose à l'ouverture et dans **Options → Mise à jour**.

Il faut trois secrets dans le dépôt, **Settings → Secrets and variables → Actions** :

- `ANDROID_KEYSTORE_BASE64`
- `ANDROID_KEYSTORE_PASSWORD`
- `ANDROID_KEYSTORE_ALIAS`

Sans eux, l'APK est fabriqué avec une clé de test (onglet Actions, `virtualbinder-apk`) et n'est pas publié : Android refuserait de l'installer par-dessus une autre version.

**Ne jamais mettre la clé dans le dépôt**, qui est public. Perdue, il faudrait désinstaller l'app pour la mettre à jour, donc sauvegarder la collection avant.

## Livrer une version

Monter `version:` dans `pubspec.yaml`, puis fusionner dans `main`. Le numéro de build suit tout seul.
