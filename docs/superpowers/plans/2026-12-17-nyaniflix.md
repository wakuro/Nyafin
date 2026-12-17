# Nyaniflix Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Client vidéo natif pour films, séries et animés Jellyfin.

**Architecture:** Une session fournit un client HTTP au catalogue et au lecteur. Les écrans Flutter réutilisent le thème et les composants de la copie locale. Le serveur fournit les données et conserve la progression.

**Tech Stack:** Flutter, Dart, Dio, flutter_secure_storage, media_kit.

## Global Constraints

- Android, iOS, Windows et macOS. Interface française, identifiants Nyaniflix indépendants.
- Aucun service tiers, aucune donnée de connexion dans Git. Commandes Flutter depuis `app/`.

---

### 1. Socle et session

- [ ] Reprendre `app/lib/core/theme/`, `app/assets/fonts/` et les composants compatibles, régénérer les hôtes propres avec `flutter create --platforms android,ios,macos,windows --org fr.nyaniflix --project-name nyaniflix --no-pub app`. Configurer `app/pubspec.yaml`, permissions et icônes.
- [ ] Ajouter `test/jellyfin_test.dart` avec `expect(serverUri('https://host/jf/').path, '/jf/')`, tester les en-têtes et les erreurs 401 via un serveur HTTP local. `flutter test test/jellyfin_test.dart` échoue avant création de l’API.
- [ ] Dans `lib/jellyfin.dart`, exposer `Uri serverUri(String input)` et `Jellyfin` avec `Future<dynamic> get(String path, [Map<String,dynamic> query = const {}])` et `Future<dynamic> post(String path, {Object? data, Map<String,dynamic> query = const {}})`. Résoudre les chemins relatifs sous le préfixe du serveur. Authentifier via `Users/AuthenticateByName`, restaurer via `Users/Me`, déconnecter via `Sessions/Logout` depuis `lib/main.dart` et `lib/session.dart`.
- [ ] Vérifier `flutter test test/jellyfin_test.dart` puis `git commit -m 'Configurer la session Jellyfin native'` après ajout des sources.

### 2. Catalogue

- [ ] `test/catalog_test.dart` : simuler une bibliothèque mixte et vérifier `expect(find.text('Mes animés'), findsWidgets)` après chargement ; lancer `flutter test test/catalog_test.dart` avant implémentation.
- [ ] Créer `lib/catalog.dart` et `lib/details.dart` : `Catalog(api: api)` reçoit `Jellyfin`, interroge `UserViews`, `Items`, `Shows/NextUp`, `UserItems/Resume` ou `Users/{userId}/Items/Resume` selon le serveur. Charger les saisons et épisodes, actualiser les listes après mutation des favoris, du statut vu ou après `Navigator.push` vers `PlayerScreen(api: api, item: item)` (item JSON).
- [ ] Vérifier `flutter test test/catalog_test.dart` sur mobile et bureau, puis `git commit -m 'Adapter le catalogue aux bibliothèques vidéo'` après ajout des sources.

### 3. Lecture et livraison

- [ ] `test/playback_test.dart` : vérifier la conversion de 300000000 ticks en 30 secondes, la négociation direct/HLS et les rapports HTTP. Lancer `flutter test test/playback_test.dart` avant implémentation.
- [ ] Créer `lib/playback.dart` et `lib/player_screen.dart` : demander `Items/{id}/PlaybackInfo`, sélectionner le flux négocié, ouvrir via `Player.open`, sélectionner les pistes, notifier `Sessions/Playing`, `Sessions/Playing/Progress`, `Sessions/Playing/Stopped` avec position, identifiants et pause. Actualiser le catalogue au retour.
- [ ] Lancer `flutter test`, `flutter analyze` et `flutter build apk --debug --target-platform android-arm64`. Documenter dans `README.md` la configuration, les tests et les vérifications sur serveur. Ajouter les fichiers puis `git commit -m 'Lire les vidéos et synchroniser la progression'`.
