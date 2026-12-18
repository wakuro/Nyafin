# Nyafin — lecteur et catégories, plan d’implémentation

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Intégrer le lecteur A/D/A/C/C et les catégories A de la V2 sur téléphone et bureau.

**Architecture:** Le client Jellyfin de la session négocie le flux, mpv lit le média et Riverpod distribue le catalogue du profil. Les panneaux du lecteur ne pilotent que les pistes et les épisodes.

**Tech Stack:** Flutter 3.47, Riverpod, GoRouter, media_kit et Jellyfin.

## Global Constraints

Conserver les composants Nyanim et les plateformes natives. Pas de service de métadonnées externe. Commandes Flutter depuis `app/`.

---

### 1. Lecture

- [ ] `test/playback_test.dart` : vérifier `expect(play.method, 'DirectStream')` si seule la copie vidéo est proposée ; vérifier priorité de l’original, reprise, erreurs et ordre des rapports avec `flutter test --no-pub test/playback_test.dart`.
- [ ] Dans `lib/playback.dart`, négocier `Items/$id/PlaybackInfo` pendant la lecture de `Items/$id` ; résoudre les indices de pistes sur le fichier choisi. Dans `lib/features/player/player_screen.dart`, borner les replis et différer les requêtes secondaires.
- [ ] Remplacer les choix de sources dans `lib/features/player/widgets/`, les fiches et les réglages. Vérifier la galerie de saison et les langues aux deux formats avec `flutter test --no-pub test/player_widgets_test.dart`.

### 2. Catalogue

- [ ] `test/catalog_test.dart` : tester le classement mixte, les préférences isolées et la navigation. Lancer `flutter test --no-pub test/catalog_test.dart`.
- [ ] Dans `lib/data/jellyfin_catalog.dart`, limiter les lectures simultanées et les champs par épisode. Dans `lib/features/home/category_screen.dart` et `lib/shared/widgets/app_shell.dart`, relier navigation et sélections filtrées au même index.
- [ ] Vérifier `flutter analyze --no-pub`, `flutter test --no-pub`, puis `flutter test --no-pub test/server_test.dart` sur serveurs de test isolés. Compiler via `flutter build apk --no-pub --release --target-platform android-arm64 --split-per-abi`.
