# Nyafin — client vidéo Jellyfin

## Produit

Application Flutter native en français pour Android, iOS, Windows et macOS, dans un dépôt indépendant. Reprendre directement les écrans adaptatifs de Nyanim, l’icône, le logo, les animations, la typographie, les palettes et le lecteur mpv. Adapter la première connexion, le profil et les paramètres au serveur Jellyfin. Retirer les extensions, les moteurs P2P, les catégories de genre et le calendrier. Les métadonnées des fiches et les recommandations sont issues des bibliothèques du compte.

## Parcours

1. Au lancement, choisir un serveur Jellyfin par URL (y compris sous-chemin), vérifier sa disponibilité, se connecter et restaurer la session au prochain lancement. Conserver le jeton dans le stockage sécurisé de la plateforme, jamais le mot de passe. Déconnexion et changement de serveur depuis les réglages.
2. Afficher les bibliothèques vidéo du compte avec leurs vrais noms, les reprises, épisodes suivants et ajouts récents. Les animés peuvent être des films ou des séries, dans des bibliothèques dédiées ou mixtes. Parcourir, filtrer, rechercher et ouvrir les favoris.
3. Fiche avec visuels, résumé, informations, saisons et épisodes, actions de lecture, favoris et statut vu. Synchroniser ces états avec Jellyfin.
4. Négocier la lecture avec Jellyfin, privilégier la lecture directe et utiliser le transcodage serveur si nécessaire. Proposer le choix des pistes audio et des sous-titres, la reprise, le passage à l’épisode suivant. Signaler début, progression, pause et arrêt au serveur et actualiser les listes au retour.

## Architecture et validation

Isoler le client HTTP Jellyfin, les modèles vidéo, la session, les écrans et le lecteur. Les données sont propres au compte actif. Gérer les erreurs réseau avec réessai, la session expirée avec reconnexion, les listes vides et la lecture impossible avec un message explicite. Tester les échanges HTTP simulés, la reprise, le choix du flux et les parcours d’interface aux tailles mobile et bureau. Exécuter analyse Flutter, tests et compilation Android si l’environnement le permet. Distinguer les vérifications locales des essais nécessitant un serveur réel ou une autre plateforme.
