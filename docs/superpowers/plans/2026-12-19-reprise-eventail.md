# Reprise B — Éventail · Implementation Plan

**Goal:** conserver les rangées classiques à l'accueil et intégrer localement les reprises interactives dans les catégories : éventail B sur ordinateur et pile A sur téléphone.

**Architecture:** `ResumeFan` anime au plus deux voisines de chaque côté de la vignette interactive. L'état sélectionné suit `episodeId` lors des actualisations. Le rail classique reste disponible pour « À suivre », une seule reprise et la grille « Voir tout ».

**Tech Stack:** Flutter, Riverpod, Jellyfin, composants Clay.

## Contraintes

Navigation manuelle et circulaire, aucune minuterie. Dimensions mobiles existantes, progression de 4 points sans poignée. Conserver le clic, le menu et le défilement vertical. Pas de publication ni de nouvelle version.

## Étapes depuis `app/`

- [x] `test/category_screen_test.dart` : tester les gestes, le clavier, les menus, la sélection directe et les actualisations de la liste de reprises.
- [x] `lib/features/home/widgets/resume_fan.dart` : index circulaire, rotation des voisines de 10 et 17 degrés, `AnimationController`, navigation manuelle et respect du mouvement réduit.
- [x] `lib/features/home/widgets/continue_watching_rail.dart` : conserver les cartes classiques de « Continuer à regarder » puis « À suivre » avant les sorties, sur mobile comme sur bureau.
- [x] `lib/features/home/{home_screen,category_page,category_selection}.dart` : placer l'éventail filtré près des sorties sur grand écran, conserver les menus et le format des épisodes.
- [x] Catégories uniquement : reprise à gauche et fiche fixe à droite. Sur téléphone, pile A sans inclinaison avec légende dessous et les deux capsules B communes à la galerie et au plein cadre.
- [x] « Autres titres » mobile : référence A validée, rangée défilante d’affiches verticales des catégories avant Sélection B (`47bbccf`), titre et informations dessous. « Voir tout » ouvre la catégorie complète.
- [x] B1 « Année en coin » validée : uniquement sur la carte « Dernière sortie » à droite de la reprise mobile. Vérifier par comparaison des rendus que les autres cartes restent identiques.
- [x] Vérifier `flutter test --no-pub -r expanded`, `flutter analyze --no-pub`, les rendus téléphone et bureau et `git diff --check`. Conserver les changements locaux pendant les validations.
