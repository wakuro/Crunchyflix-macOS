# Obsidian Remote : apparence et actions sur les cartes

**Date :** 5 décembre 2026\
**Périmètre validé :** Obsidian Remote uniquement, dans l’app macOS Crunchyflix.

## Objectif

Rendre les actions de lecture et de favoris cohérentes avec la forme des cartes, plus colorées et lisibles au-dessus des images. Donner à Obsidian de vrais modes clair et sombre, des palettes sélectionnables séparément pour chaque mode, et deux réglages de lisibilité. Cinéma conserve ses écrans, ses apparences actuelles et ses préférences. Ni le lecteur et ses contrôles, ni les images et affiches elles-mêmes ne changent de couleurs en suivant le mode.

## Réglages → Apparence

Conserver le choix d’habillage. Avec Obsidian actif, afficher les sections suivantes ; avec Cinéma actif, garder le sélecteur d’accents existant et masquer les réglages propres à Obsidian.

- **Mode d’affichage** : trois grandes cartes à aperçu **Système**, **Clair**, **Sombre**. L’aperçu Système montre les deux versions côte à côte. Système suit les changements macOS à chaud ; Clair et Sombre sont fixes. Un Obsidian sans préférence de mode démarre en sombre, comme avant.
- **Thèmes** : grille adaptative de cartes. Chaque carte contient deux pastilles à dégradé et des libellés accessibles Clair et Sombre, identifiés visuellement par un soleil et une lune. Choisir une pastille affecte seulement la palette de ce mode et ne force pas le mode d’affichage. Les deux sélections restent visibles même si elles appartiennent à deux cartes différentes. Le contour et la coche distinguent la sélection sans dépendre de la teinte.
- **Interface** : contraste (85–150 %, valeur initiale 100 %) et opacité du verre (55–100 %, valeur initiale 65 %), avec valeurs visibles, effet immédiat, accessibles au clavier, et remise aux valeurs initiales. Le contraste module textes secondaires, séparateurs et contours, sans filtre global. L’opacité dose le fond des surfaces vitrées — panneaux, menus et dialogues appartenant à Obsidian — et un réglage à 100 % rend le fond opaque. Les préférences macOS de contraste accru et de réduction de transparence restent prioritaires sur ces curseurs. Aucun réglage propre à l’app de chat de référence n’est importé.

### Palettes

Chaque famille possède des variantes **claire et sombre**. Une palette fournit des couleurs de fond, de surface et de relief teintées avec retenue, ainsi qu’un accent de premier plan et les couleurs sémantiques nécessaires à sa lisibilité. La variante claire est un vrai thème clair (surfaces claires, texte foncé), pas une application de la teinte claire sur un fond sombre. Les aperçus utilisent les mêmes jetons que les surfaces qu’ils représentent.

| Famille | Signature |
| --- | --- |
| Mandarine Or | Orange fruité, or miel, reflet chaud ; variante vedette |
| Azur Givré | Bleu glacier vers bleu vif ; liseré satiné |
| Prune Électrique | Lilas vers violet ; ombre prune, reflet doux |
| T3 Code | Indigo froid et ardoise neutre |
| T3 Chat | Rose vif, pétale pâle en clair et framboise profonde en sombre |
| Grove | Sauge et vert forêt |
| Ocean | Bleu d’eau et bleu pétrole |
| Ember | Cuivre et terre cuite |
| Iris | Violet fumé et mauve |

Conserver les accents Obsidian existants (Sakura, Azur, Ambre, Jade, Améthyste, Corail, Champagne, Opale) comme choix classiques. Reprendre l’accent sombre Obsidian enregistré s’il est valide et qu’aucune nouvelle préférence sombre n’existe. En l’absence de choix valide, Mandarine Or est la palette par défaut du mode concerné. Sans sélection explicite, l’ancien accent n’est pas utilisé pour remplacer la palette claire. Les sélections persistent en revenant d’un autre habillage et après relance ; les identifiants devenus invalides reviennent au défaut du mode sans affecter l’autre mode ou Cinéma.

## Affiches et épisodes Obsidian

- Réutiliser la même famille de contours arrondis continus pour la surface de la vignette et les boutons. Déduire le rayon intérieur du rayon de la vignette et du retrait, dans les limites de la taille du bouton. Le bouton principal s’aligne en bas de l’image, sans masquer la progression ni les métadonnées. Le favori occupe l’angle libre en haut de l’affiche et ne recouvre pas les badges existants.
- Au survol ou au focus clavier, afficher **Regarder** ou **Reprendre** selon l’état de lecture. Utiliser un vrai bouton, avec dégradé, reflet haut et ombre courte. Au repos, conserver l’indication de lecture sur la vignette d’épisode. Si une carte n’a pas d’action de lecture, ne pas afficher de bouton sans effet. Préserver les destinations et comportements existants de lecture, ouverture de fiche et menus contextuels.
- Redessiner le bouton favori d’affiche sur une surface suffisamment opaque et avec un contour assorti. Cœur vide ou plein et libellé accessible reflètent l’état ; le bouton ne déclenche pas la lecture ni l’ouverture de la fiche. Préserver les fonctions de favoris existantes, sans en ajouter aux types de carte qui n’en disposent pas.
- Isoler les actions de l’image par un voile local. Utiliser du texte et des pictogrammes foncés sur les dégradés clairs de lecture. Maintenir au moins 4,5:1 pour les textes usuels, et 3:1 pour les contours et icônes nécessaires à l’interaction, y compris au niveau de contraste minimal. Le focus est distinct du survol et reste visible sur des images sombres ou claires. Respecter Réduire les animations et ne pas déplacer la rangée au survol.

## Intégration et vérification

Le gestionnaire d’apparence reste la source de vérité pour le skin, le mode effectif, la palette et les valeurs des curseurs. Le choix du système se résout à la racine de l’interface macOS sans lire l’apparence déjà forcée par Obsidian. Les surfaces de navigation utilisent des jetons sémantiques résolus par mode ; les libellés placés par-dessus des images ou de la vidéo utilisent des jetons dédiés au média, indépendants du mode. Le réglage Obsidian ne modifie ni les clés historiques de Cinéma ni son rendu. Les composants partagés appliquent les nouveaux styles uniquement lorsque Obsidian est actif.

Vérifier en tests la résolution de Système, les incompatibilités de valeurs persistées, la conservation de l’ancien accent, l’indépendance des palettes et les bornes des curseurs. Mesurer les contrastes des états interactifs (dont les dégradés et les surfaces compositées). Dans l’app, vérifier les modes clair et sombre, le passage macOS chaud, la persistance en revenant de Cinéma, des affiches sombres et claires, le focus clavier, la reprise, le favori et les badges ; vérifier que le lecteur et Cinéma gardent leur apparence habituelle.
