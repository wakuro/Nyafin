# Nyafin Cinémascope · Implementation Plan

**Goal:** intégrer les choix V5 et mesurer les parcours réels du client.

**Architecture:** catalogue progressif partagé par les vues Riverpod, actualisation du suivi et cache borné à la session. Navigation GoRouter et composants existants pour Collection et les catégories.

**Tech Stack:** Flutter, Dart, Riverpod, Jellyfin, mpv.

## Contraintes

Appliquer la spécification Cinémascope V5. Préserver les données de compte et les replis de lecture. Les quatre dispositions des commandes restent dans le comparateur jusqu’au choix utilisateur.

## Étapes

- [ ] `app/test/catalog_speed_test.dart` : bloquer les dernières pages, vérifier le lot visible, la complétude, le nombre de lectures de fiche et l’actualisation sans `UserViews`. Lancer `flutter test --no-pub test/catalog_speed_test.dart` avant et après adaptation de `data/jellyfin_catalog.dart`, `core/di/providers.dart`, `catalog_controller.dart` et des actions de lecture.
- [ ] `app/test/category_screen_test.dart` : tester la navigation dans les trois modes, le retour en catégorie et la taille des épisodes. Adapter `features/browse`, `features/home` et le choix d’image de `immersive_hero.dart`. Vérifier par `flutter test --no-pub test/category_screen_test.dart` puis contrôler les rendus mobile et bureau.
- [ ] Comparer les quatre dispositions avec logo et bouton Regarder dans `dist/maquettes`, vérifier interactions et accès HTTP.
- [ ] Mesurer les parcours avec 5 400 titres et mpv, contrôler Jellyfin isolé, `flutter analyze --no-pub`, `flutter test --no-pub`, format et APK ARM64 avant publication.
