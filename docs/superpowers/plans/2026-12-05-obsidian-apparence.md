# Apparence Obsidian — Implementation Plan

> **For agentic workers:** Use executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Donner à Obsidian, exclusivement, deux palettes indépendantes, trois modes, du verre réglable et des actions de carte lisibles.

**Architecture:** Conserver le gestionnaire de thème et les clés de Cinéma. Ajouter un modèle Obsidian indépendant : les vues de réglage et les cartes consomment les mêmes couleurs que les surfaces réelles. Résoudre le mode du système au-dessus de la vue qui applique le mode local ; séparer les couleurs sur image des couleurs d’interface.

**Tech Stack:** Swift, Observation, SwiftUI, UserDefaults ; macOS 14+.

## Global Constraints

Contraste 85–150 % (100 %), verre 55–100 % (65 %), Obsidian initialement sombre. Aucun nouveau contrôle dans Cinéma. Texte courant ≥ 4,5:1 ; indicateur d’action ≥ 3:1. Pas de recoloration vidéo ou affiche, pas de commit.

---

### 1. Modèle et migration
- [ ] Tester sur une suite de préférences isolée les valeurs par défaut, l’héritage de `app_theme_obsidian` en sombre seulement, la résolution Système, les valeurs inconnues et la conservation des deux sélections après relance. Vérifier l’échec en l’absence du modèle.
- [ ] Créer `App/ObsidianAppearance.swift` : `ObsidianMode`, `ObsidianFamily`, `ObsidianPreferences`. Partager la même table (9 familles + 8 classiques) entre aperçu, UI et contrôles. Vérifier toutes les palettes et bornes dans les deux modes.

### 2. Distribution des couleurs
- [ ] Dans `DesignSystem.swift`, résoudre `palette`, `accentColor`, les niveaux de texte et la bordure via le modèle uniquement quand `currentSkin == .obsidian`. Intégrer le fond du verre au-dessus du matériau, opaque à 100 % ou avec Réduire la transparence.
- [ ] Installer le mode local dans `App/RootView.swift` sans changer l’apparence de NSApp. Conserver des jetons spécifiques pour les contrôles sur images ou vidéo. Tester le chemin `system + light → light`, puis `system + dark → dark`.

### 3. Réglages
- [ ] Dans `Features/Settings/SettingsView.swift`, conserver l’ancien sélecteur pour Cinéma. Créer `ObsidianAppearanceSettings.swift` pour les trois miniatures, les paires de pastilles à choix indépendant, les deux curseurs et la réinitialisation. Utiliser des boutons natifs nommés, coches et état sélectionné.

### 4. Cartes
- [ ] Créer `Components/ObsidianCardActions.swift` : lecture et favori ont une géométrie concentrique avec l’image. Garder les boutons accessibles au clavier, même au repos. Vérifier `onPlay == nil` (aucun bouton) et `progressValue > 0` (Reprendre).
- [ ] Intégrer à `SectionRowView.swift` et `ObsidianDetailComponents.swift`. Séparer lecture/favori/fiche ; laisser progression et badges en vue. Conserver les anciens chemins pour Cinéma.

### 5. Vérification
- [ ] Exécuter les tests du modèle et du contraste. Compiler les sources avec les outils macOS disponibles ; vérifier le schéma `Crunchyflix` si Xcode est installé. Contrôler le rendu natif clair/sombre et la géométrie des actions sans modifier les préférences réelles ni les données Jellyfin. Distinguer les contrôles réalisés des vérifications qui nécessitent un serveur et un profil connectés.
