import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import 'artwork_scope.dart';

/// Image distante avec un vide **teinté**, pas gris.
///
/// Sur une grille de trente affiches, quelques cases encore vides en gris
/// standard cassent l'ambiance de toute la page ; dans la teinte de l'œuvre,
/// elles passent pour une intention.
///
/// L'image est décodée **à la taille où elle est montrée**, jamais à la
/// sienne. Sans ce plafond, une affiche de 2000×3000 occupe 22,9 Mo en
/// mémoire, et un bandeau de 3840×2160 en occupe 31,6 — quelle que soit la
/// case de 46 px où on la peint. Une page d'accueil qui en aligne quarante
/// demandait ainsi près d'un gigaoctet de bitmaps, plus le travail du GPU
/// pour les réduire à chaque image affichée.
class SmartImage extends StatelessWidget {
  const SmartImage({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.tone,
    this.placeholderColor,
    this.alignment = Alignment.center,
    this.fallbackIcon = Icons.movie_outlined,
    this.onRetry,
    this.onError,
    this.largeurDecodage,
    this.backdrop = false,
  });

  final String? url;
  final bool backdrop;
  final BoxFit fit;
  final Color? tone;

  /// Fond uni de chargement et d’erreur, à la place du dégradé par défaut.
  final Color? placeholderColor;
  final Alignment alignment;
  final IconData fallbackIcon;

  /// La vignette parente peut relancer une image qui a échoué, sans
  /// recharger les autres affiches déjà visibles.
  final VoidCallback? onRetry;
  final ValueChanged<String>? onError;

  /// Largeur de décodage imposée, en **points**, quand la contrainte reçue
  /// n'est pas fiable.
  /// Une cible stable évite de relancer le décodage pendant un zoom.
  final double? largeurDecodage;

  /// Plafond des vignettes, en pixels physiques.
  static const _plafond = 1600;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final base = tone ?? p.surfaceRaised;
    final url = ArtworkScope.url(context, this.url);

    Widget placeholder({bool failed = false}) => DecoratedBox(
      decoration: BoxDecoration(
        color: placeholderColor,
        gradient: placeholderColor != null
            ? null
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [base.withValues(alpha: 0.55), p.surface],
              ),
      ),
      child: failed
          ? Center(
              child: Icon(
                fallbackIcon,
                color: p.textLow.withValues(alpha: 0.6),
              ),
            )
          : const SizedBox.expand(),
    );

    if (url == null || url.isEmpty) return placeholder(failed: true);
    final headers = ArtworkScope.headersFor(context, url);

    return LayoutBuilder(
      builder: (context, constraints) {
        // La densité de l'écran fait partie du calcul : sur un Retina, une
        // case de 150 points demande bien 300 pixels, et s'arrêter à 150
        // rendrait l'affiche floue.
        final densite = MediaQuery.devicePixelRatioOf(context);
        final largeur = backdrop
            ? _largeurFond(constraints, densite)
            : _cible(largeurDecodage ?? constraints.maxWidth, densite);
        final hauteur = _cible(constraints.maxHeight, densite);
        final uri = Uri.parse(url);
        String resize(int width) => uri
            .replace(
              queryParameters: {...uri.queryParameters, 'maxWidth': '$width'},
            )
            .toString();
        final target = largeur == null ? url : resize(largeur);
        final preview = (largeur ?? 0) > 780
            ? resize(backdrop ? 780 : 342)
            : null;
        Widget lowRes({bool failed = false}) => preview == null
            ? placeholder(failed: failed)
            : CachedNetworkImage(
                imageUrl: preview,
                httpHeaders: headers,
                fit: fit,
                alignment: alignment,
                fadeInDuration: Duration.zero,
                fadeOutDuration: Duration.zero,
                placeholder: (_, _) => placeholder(),
                errorWidget: (_, _, _) => placeholder(failed: failed),
              );

        return CachedNetworkImage(
          imageUrl: target,
          httpHeaders: headers,
          errorListener: onError == null
              ? null
              : (_) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (context.mounted) onError!(url);
                  });
                },
          fit: fit,
          alignment: alignment,
          // L’aperçu disparaît dès la première trame décodée. Un fondu
          // d’entrée seul expose alors le fond pendant une ou plusieurs trames.
          fadeInDuration: Duration.zero,
          fadeOutDuration: Duration.zero,
          // L'une des deux dimensions suffit à borner le décodage ; les
          // donner toutes les deux déformerait le rapport de l'image.
          memCacheWidth: largeur,
          memCacheHeight: !backdrop && largeur == null ? hauteur : null,
          // Le fichier gardé sur disque est réduit lui aussi : sans cela,
          // chaque lancement redécode l'original depuis le cache, et le
          // problème se reposerait entier au démarrage suivant.
          maxWidthDiskCache: backdrop ? 3840 : largeur ?? _plafond,
          placeholder: (_, _) => lowRes(),
          errorWidget: (_, _, _) => onRetry == null
              ? lowRes(failed: true)
              : ColoredBox(
                  color: base,
                  child: Center(
                    child: IconButton(
                      tooltip: 'Réessayer de charger l’affiche',
                      icon: const Icon(Icons.refresh_rounded),
                      onPressed: onRetry,
                    ),
                  ),
                ),
        );
      },
    );
  }

  // Pour couvrir une fenêtre étroite, la hauteur peut imposer plus de pixels
  // que la largeur. Les paliers évitent un décodage à chaque pixel de resize.
  static int _largeurFond(BoxConstraints constraints, double density) {
    final size =
        math.max(constraints.maxWidth, constraints.maxHeight * 16 / 9) *
        density;
    return const [
      960,
      1280,
      1920,
      2560,
      3072,
      3840,
    ].firstWhere((width) => width >= size, orElse: () => 3840);
  }

  /// Taille de décodage pour une contrainte donnée, ou ``null`` si elle
  /// n'est pas exploitable.
  ///
  /// Une contrainte infinie ne dit rien de la place réellement occupée :
  /// mieux vaut alors le plafond général qu'un chiffre inventé.
  static int? _cible(double contrainte, double densite) {
    if (!contrainte.isFinite || contrainte <= 0) return null;
    final size = (contrainte * densite).ceil();
    return const [
      48,
      64,
      80,
      96,
      120,
      150,
      180,
      216,
      270,
      342,
      420,
      512,
      640,
      780,
      960,
      1280,
      _plafond,
    ].firstWhere((width) => width >= size, orElse: () => _plafond);
  }
}
