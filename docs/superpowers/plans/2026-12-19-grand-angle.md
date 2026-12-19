# Nyafin Grand angle · Implementation Plan

**Goal:** intégrer sur téléphone le carrousel D et les cartes de reprise B approuvés.

**Architecture:** distinguer la provenance du bandeau sur `AnimeCard`. Réutiliser `SmartImage`, `MediaLogo` et les callbacks du carrousel ; partager un indicateur mobile entre les deux rangées.

**Tech Stack:** Flutter, Dart, Riverpod, Jellyfin.

## Contraintes

Sources Jellyfin exclusivement, aucune requête de métadonnées supplémentaire. Respecter les dimensions du comparateur, le thème et le texte agrandi. Conserver le bureau et la navigation.

## Étapes depuis `app/`

- [ ] `test/category_screen_test.dart` : comparer le rectangle de la barre à celui de la vignette sur accueil et catégorie, vérifier `value == 1/3` et l’absence de point. Lancer `flutter test --no-pub test/category_screen_test.dart` avant/après `lib/features/home/widgets/continue_watching_rail.dart` et `lib/features/home/category_page.dart`.
- [ ] `test/category_catalog_test.dart` et `test/category_screen_test.dart` : tester `Backdrop` contre `Primary`/`Thumb`, la résolution du logo et la zone de fin d’image. Adapter `lib/domain/entities/anime.dart`, `lib/data/jellyfin_catalog.dart`, `lib/features/home/home_recommendations.dart`, `lib/features/home/widgets/immersive_hero.dart` et `lib/shared/widgets/media/media_logo.dart`. Relancer les deux tests et contrôler le rendu sur fond clair et sombre, avec et sans illustration.
- [ ] Vérifier `flutter analyze --no-pub`, `flutter test --no-pub`, `git diff --check`, les captures et `flutter build apk --no-pub --release --target-platform android-arm64 --split-per-abi`. Contrôler identité, signature et téléchargements de la livraison.
