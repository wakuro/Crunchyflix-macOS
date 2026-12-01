# Crunchyflix

Client macOS pour se connecter à son propre serveur Jellyfin. L’application cible macOS 14 et versions ultérieures.

## Compiler sur macOS

Avec Xcode 26.6 et Homebrew, depuis la racine du dépôt

```sh
brew install mpv
scripts/bootstrap-macos.sh
xcodebuild test -project Crunchyflix/Crunchyflix.xcodeproj \
  -scheme Crunchyflix -destination 'platform=macOS' \
  CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= MPV_PREFIX="$(brew --prefix mpv)"
```

Le script prépare VLCUI 0.7.4 à partir d’une révision fixe et récupère VLCKit 3.7.3 auprès de VideoLAN avec vérification SHA-256. Xcode résout Kingfisher 8.6.2. La compilation lie la bibliothèque libmpv de Homebrew. Cette configuration de développement dépend de la présence de libmpv sur le Mac où elle s’exécute.

Le code peut être modifié sous Linux. GitHub Actions compile et teste sur macOS à chaque mise à jour de la branche principale. Le pipeline ne produit pas de DMG signé ni notarié.

Aucun compte Jellyfin n’est nécessaire pour compiler ou exécuter les tests automatisés. L’application demande l’adresse du serveur au premier lancement. Les adresses publiques doivent utiliser HTTPS. Jellyfin local peut utiliser HTTP.
