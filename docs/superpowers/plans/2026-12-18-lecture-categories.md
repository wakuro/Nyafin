# Nyafin — lecteur et catégories, plan d’implémentation

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Intégrer le lecteur A/D/A/C/C et les catégories A de la V2 sur téléphone et bureau.

**Architecture:** Le client Jellyfin de la session négocie le flux, mpv lit le média et Riverpod distribue le catalogue du profil. Les panneaux du lecteur ne pilotent que les pistes et les épisodes.

**Tech Stack:** Flutter 3.47, Riverpod, GoRouter, media_kit et Jellyfin.

## Global Constraints

Conserver les composants Nyanim et les plateformes natives. Pas de service de métadonnées externe. Commandes Flutter depuis `app/`.

---

### 1. Lecture

- [x] `test/playback_test.dart` : vérifier la copie vidéo (`DirectStream`), la priorité de l’original, la reprise, les erreurs et l’ordre des rapports.
- [x] Dans `lib/playback.dart`, négocier `Items/$id/PlaybackInfo` pendant la lecture de `Items/$id` ; résoudre les indices de pistes sur le fichier choisi. Dans `lib/features/player/player_screen.dart`, borner les replis et différer les requêtes secondaires.
- [x] Remplacer les choix de sources dans `lib/features/player/widgets/`, les fiches et les réglages. Vérifier la galerie de saison et les langues aux deux formats avec `test/player_widgets_test.dart`.

### 2. Catalogue

- [x] `test/catalog_test.dart`, `test/category_catalog_test.dart` et `test/category_screen_test.dart` : tester le classement mixte, les préférences isolées et la navigation.
- [x] Dans `lib/data/jellyfin_catalog.dart`, limiter les lectures simultanées et les champs par épisode. Dans `lib/features/home/category_screen.dart` et `lib/shared/widgets/app_shell.dart`, relier navigation et sélections filtrées au même index.
- [x] Vérifier `flutter analyze --no-pub`, `flutter test --no-pub`, puis `flutter test --no-pub test/server_test.dart` sur Jellyfin 10.11.11 et 12.4.0. Sur les deux serveurs, FFmpeg confirme `copy` pour le remux et `libx264` pour le réencodage forcé.
- [x] Compiler via `flutter build apk --no-pub --release --target-platform android-arm64 --split-per-abi`.

### Mesure du démarrage

Sur Jellyfin 10.11.11 en local, cinq essais alternés par variante et par scénario, après chauffe. MP4 H.264/AAC 320 × 180, mpv sans affichage, lecteur neuf initialisé avant le chronomètre. Temps médian entre la demande des métadonnées et le premier événement `videoParams` indiquant une largeur positive :

| Latence ajoutée par appel API | Début, avant → après | Reprise, avant → après |
| --- | --- | --- |
| 0 ms | 618 → 145 ms | 889 → 116 ms |
| 80 ms | 1 100 → 183 ms | 821 → 180 ms |

La négociation parallèle réduit le nombre d’allers-retours bloquants. Le premier chargement utilise `add` et `jump(0)` au lieu de créer un fichier de liste de lecture. La contention disque du banc d’essai amplifie le gain de cette seconde modification. Ces mesures n’incluent ni le rendu à l’écran ni le temps de navigation dans l’application.
