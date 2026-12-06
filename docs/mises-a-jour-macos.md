# Mises à jour macOS de Crunchyflix

Depuis une version configurée, utiliser **Crunchyflix → Rechercher des mises à jour…** ou **Réglages → À propos**. La vérification périodique est facultative. Une mise à jour est proposée avec ses notes, puis installée et relancée par Sparkle avec l’accord de l’utilisateur. Elle remplace le bundle `.app`, pas les données Jellyfin ni les préférences.

## Mise en route (une seule fois)

1. Sur un Mac avec Xcode complet, ajouter le paquet `https://github.com/sparkle-project/Sparkle` au target **Crunchyflix** (pas au target de tests). Sélectionner la règle **Exact Version : 2.10.1**, révision `ab7d71291238df6e0492143b120c9b696a35f603`. Vérifier **Embed & Sign** dans **Frameworks, Libraries, and Embedded Content**. Vérifier le `Package.resolved` généré par Xcode et le versionner avec le projet. Tant que le paquet n’est pas relié, l’app se compile sans updater ; le menu est inactif.
2. Télécharger les outils de la [même version officielle de Sparkle](https://github.com/sparkle-project/Sparkle/releases/tag/2.10.1). Depuis son dossier `bin`, produire une clé dédiée avec `./generate_keys --account crunchyflix-release`, puis retrouver la **clé publique** avec `./generate_keys --account crunchyflix-release -p`. Ne jamais exporter la partie privée dans le dépôt, le bundle, les logs ou sur le serveur. Conserver et sauvegarder le trousseau de signature : les installations existantes feront confiance à cette clé.
3. Choisir un dossier de publication statique HTTPS fiable, indépendant du serveur Jellyfin. À l’archive, renseigner les réglages de build `CRUNCHYFLIX_UPDATE_FEED_URL` (URL complète de `appcast.xml`) et `CRUNCHYFLIX_UPDATE_PUBLIC_ED_KEY` (clé publique). Aucune URL ni clé n’est imposée dans le dépôt. Ces réglages peuvent être fournis en arguments Xcode :

```bash
xcodebuild archive -project Crunchyflix/Crunchyflix.xcodeproj -scheme Crunchyflix -configuration Release -archivePath build/releases/Crunchyflix-2.xcarchive ENABLE_HARDENED_RUNTIME=YES MARKETING_VERSION=1.1 CURRENT_PROJECT_VERSION=2 "CRUNCHYFLIX_UPDATE_FEED_URL=$FEED_URL" "CRUNCHYFLIX_UPDATE_PUBLIC_ED_KEY=$PUBLIC_KEY"
```

4. Exporter l’archive en **Developer ID** avec Xcode, en laissant Xcode signer aussi les frameworks et les services XPC. Notariser et agrafer le ticket Apple au bundle (`xcrun stapler staple`). Ne pas utiliser `scripts/finalize_dmg.sh` : l’ancien pipeline DMG signe ad hoc et ne convient pas à ce canal. Ne pas modifier le bundle après signature, y compris son `Info.plist`.
5. Remplacer **une seule fois** l’ancienne `Crunchyflix.app` dans `/Applications` par ce premier bundle notarisé. Ne pas supprimer le conteneur de l’app. Le passage de l’ancienne signature ad hoc à Developer ID peut demander une confirmation macOS pour le trousseau ou une reconnexion ; vérifier avec un profil de test. L’app doit être lancée depuis Applications, pas depuis le DMG.

## Chaque nouvelle version

- Garder le même identifiant de bundle, la même équipe Developer ID et la même clé publique. Incrémenter strictement `CURRENT_PROJECT_VERSION` (entier), renseigner `MARKETING_VERSION` et écrire les notes de version en texte UTF‑8. Exporter, notariser et agrafer comme ci-dessus.
- Préparer les artefacts hors ligne, avec les outils Sparkle de la version embarquée et le trousseau de signature local. Fournir une copie exacte du dernier appcast signé ; pour le tout premier flux, remplacer `--previous-appcast appcast-precedent.xml` par `--first-release`.

```bash
python3 scripts/prepare_update.py --app /chemin/Crunchyflix.app --tools /chemin/Sparkle/bin --base-url "$UPDATE_BASE_URL" --notes notes-version.txt --output build/releases/publication-3 --previous-appcast appcast-precedent.xml
```

Le script refuse les versions qui ne progressent pas, les clés discordantes, les bundles hors du canal, les signatures qui ne sont pas Developer ID, et les bundles sans ticket agrafé. Il produit un ZIP complet versionné et `appcast.xml`, tous deux signés par Sparkle ; il n’envoie rien. Les notes sont incluses dans le flux. Ne pas éditer ou reformater le XML généré.

- Tester sur un canal HTTPS de préproduction avant la publication publique. Envoyer **le ZIP d’abord**, puis remplacer le flux de façon atomique une fois le ZIP servi par HTTPS. Garder les anciennes archives et une copie du flux précédent. Restaurer un flux précédent retire la proposition d’une version défectueuse, mais ne rétrograde pas les clients déjà à jour : publier un correctif avec un numéro de build supérieur.

## Contrôle de bout en bout

Utiliser deux builds consécutifs du canal de test, rendus avec la même clé et la même signature. Vérifier la détection depuis l’ancien build, les notes et le parcours de téléchargement, installation, relance et conservation du profil. Vérifier qu’un ZIP altéré est refusé et qu’aucune version n’est proposée sur le build le plus récent. Essayer aussi le menu lorsque la configuration est vide : aucun trafic ne doit être généré.

Références : [intégration de Sparkle](https://sparkle-project.org/documentation/), [sandbox](https://sparkle-project.org/documentation/sandboxing/), [publication](https://sparkle-project.org/documentation/publishing/).
