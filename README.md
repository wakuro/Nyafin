<img src="app/assets/branding/nyanim-mark.png" width="84" alt="">

# Nyafin

Client natif Jellyfin en français pour les films, séries et animés. Nyafin reprend l’interface mobile et bureau de Nyanim, son icône, ses thèmes et son lecteur mpv. L’application communique directement avec votre serveur Jellyfin, sans extension à installer.

## Première connexion

1. Saisissez l’adresse de base du serveur, par exemple `https://media.exemple.fr/jellyfin` ou `http://192.168.1.10:8096` sur votre réseau local. Retirez la partie `/web/index.html` éventuelle. Utilisez HTTPS pour une connexion distante.
2. Connectez-vous avec votre compte Jellyfin. Nyafin garde le jeton de session dans le stockage sécurisé de l’appareil. Le mot de passe n’est pas enregistré.
3. Accédez à **Animés**, **Séries** et **Films** depuis la barre supérieure sur ordinateur ou depuis **Collection** sur téléphone. Chaque catégorie affiche ses reprises et ses recommandations selon l’historique disponible. La recherche par titre s’ouvre aussi avec Ctrl+K ou ⌘K.
4. Ouvrez une fiche pour lire la vidéo, changer de saison, ajouter un favori ou marquer le contenu vu. Touchez l’image pour afficher les commandes. **Audio et sous-titres** change les pistes et **Épisodes** ouvre la saison en cours. Les boutons de saut suivent les segments et les chapitres nommés du serveur.
5. Retrouvez vos favoris, statistiques et votre historique dans **Profil**. Pour actualiser les bibliothèques ou changer de serveur, ouvrez **Paramètres → Serveur Jellyfin**.

Jellyfin conserve les favoris, la progression et le statut vu/non vu. Les listes personnelles (« À voir », « En pause », « Abandonné »), les goûts et les préférences de lecture restent sur cet appareil, par serveur et par compte. L’apparence et les animations sont communes aux profils de l’appareil.

Dans **Collection**, sélectionnez une carte sous **Bibliothèques**, puis **Explorer** pour ouvrir sa sélection. Sur téléphone, les cartes de catégories ouvrent directement leur page. **Genres** et **A–Z** permettent de parcourir les œuvres de toutes les bibliothèques. Les premiers titres apparaissent pendant le chargement du reste du catalogue.

**Regarder** lance directement un film ou reprend un épisode identifié. À la fermeture du lecteur, Nyafin demande à Jellyfin le suivi de l’œuvre concernée. Les dernières fiches consultées restent en mémoire jusqu’à deux minutes, dans la limite de seize fiches par session.

La lecture privilégie le fichier original compatible de meilleure définition. Si nécessaire, Nyafin demande à Jellyfin de conserver la vidéo en changeant de conteneur ou en convertissant le son. En dernier recours, le serveur peut réencoder la vidéo selon les droits du compte. Dans **Paramètres → Lecture**, choisissez la préférence VF ou VOSTFR.

Les animés sont identifiés par la bibliothèque dédiée ou les métadonnées Jellyfin : genre ou étiquette explicite, identifiant de catalogue d’animés, ou animation de production japonaise. Dans une bibliothèque mixte, l’étiquette `Anime` permet de préciser le classement d’une œuvre.

Les fiches **Panorama** affichent la réalisation, les rôles, les voix et les portraits renseignés dans Jellyfin. Sélectionnez un portrait pour l’agrandir et parcourir la distribution. **Bande-annonce** apparaît si le serveur en indique une : les vidéos locales s’ouvrent dans le lecteur de Nyafin, les liens distants dans l’application externe appropriée. Les bandes-annonces ne sont chargées qu’à la demande.

Sur téléphone, touchez le nombre d’épisodes pour choisir **Liste compacte**, **Détails** ou **Carrousel**. Un appui long sur le marque-page permet d’accéder aux favoris et au statut de suivi.

## Compilation

Depuis `app/`, avec Flutter 3.47 et Dart 3.13 ou versions compatibles :

```sh
flutter pub get
flutter analyze
flutter test
flutter run
```

- Android (SDK Android et JDK 21) : `flutter build apk --release --target-platform android-arm64 --split-per-abi`. Sortie dans `build/app/outputs/flutter-apk/`. La signature locale de test doit être remplacée pour une publication.
- Windows (Visual Studio avec C++) : `flutter build windows`.
- macOS (Xcode) : `flutter build macos`.
- iOS (Xcode et équipe de signature) : `flutter build ios`.

### Télécharger la version macOS

Dans [Actions → Build macOS](https://github.com/wakuro/Nyafin/actions/workflows/build-macos.yml), ouvrir la dernière exécution réussie et télécharger `Nyafin-…-macOS-universal.dmg` dans **Artifacts** avec un compte GitHub connecté. Ouvrir le disque puis glisser Nyafin dans **Applications**. Cette version de test pour Mac Apple Silicon et Intel porte une signature ad hoc, sans notarisation Apple. Si macOS bloque le premier lancement, utiliser **Réglages Système → Confidentialité et sécurité → Ouvrir quand même**.

La compilation démarre sur `main` quand les sources, ressources, tests, dépendances ou réglages macOS changent. **Run workflow** permet aussi de la relancer manuellement. Le trousseau macOS est utilisé en mode classique, sans groupe de partage nécessitant une équipe de signature Apple.

## Test d’intégration

`test/server_test.dart` est optionnel. Il utilise un compte et une médiathèque de test dédiés : il modifie les favoris, le statut vu et la position. La bibliothèque contient un film MP4 H.264/AAC « Lune » de plus de cinq minutes avec un sous-titre externe contenant « Bonjour », et une série de deux épisodes. Le test ouvre le fichier original, le remux et le flux réencodé avec libmpv, lit à partir de 30 secondes et contrôle la position enregistrée par Jellyfin.

Définir `JF_TEST_URL`, `JF_TEST_USER` et `JF_TEST_PASSWORD` dans l’environnement, rendre libmpv accessible au système puis lancer `flutter test test/server_test.dart`. Sans ces variables, utiliser `flutter test` pour les tests locaux d’interface, d’authentification et de lecture simulée.
