# Nyafin Sélection B · Implementation Plan

**Goal:** appliquer les choix C et B sur bureau, la sélection B et l'ordre des sections sur les deux formats.

**Architecture:** préparer les sélections à partir de la bibliothèque visible de la session. Réutiliser la navigation et les composants de reprise ; rendre la sélection indépendamment des épisodes.

**Tech Stack:** Dart, Flutter, Riverpod et Jellyfin.

## Contraintes

Conserver les formats mobiles, sans nouvelle requête Jellyfin. Pas de boule sur les barres de durée des cartes. Les recommandations terminent la page, après les œuvres disponibles.

## Étapes depuis `app/`

- [ ] `test/category_screen_test.dart` : tester `expect(hero.height, closeTo(screen.height * .79, 1))` également sur bureau et contrôler les barres sur les deux formats. Lancer `flutter test --no-pub test/category_screen_test.dart` avant et après `lib/features/home/widgets/{immersive_hero,continue_watching_rail}.dart` et `lib/features/home/category_page.dart`.
- [ ] `test/category_catalog_test.dart` : vérifier première diffusion, année, ajout, titres sans dates et déduplication sur un petit catalogue. Reporter les champs depuis `lib/data/jellyfin_catalog.dart` dans `lib/domain/entities/anime.dart` ; ordonner les sélections dans `lib/features/home/home_recommendations.dart`. Lancer `flutter test --no-pub test/category_catalog_test.dart`.
- [ ] `test/category_screen_test.dart` : exercer reprise, sélection, autres titres, grilles complètes et recommandations. Intégrer `lib/features/home/{home_screen,category_page,category_screen,category_selection}.dart` en conservant les menus. Comparer les captures mobile et bureau.
- [ ] Vérifier `flutter analyze --no-pub`, `flutter test --no-pub -r expanded`, `git diff --check`, la signature et les téléchargements après `flutter build apk --no-pub --release --target-platform android-arm64 --split-per-abi`.
