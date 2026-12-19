import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../domain/entities/anime.dart';
import 'artwork_scope.dart';

/// Garde la place du logo pendant le chargement, sans clignotement du titre.
class MediaLogo extends StatelessWidget {
  const MediaLogo({
    super.key,
    required this.card,
    required this.fallback,
    required this.width,
    required this.height,
    this.centered = false,
  });
  final AnimeCard card;
  final Widget fallback;
  final double width, height;
  final bool centered;

  @override
  Widget build(BuildContext context) {
    final url = ArtworkScope.url(context, card.logoImageUrl);
    return Semantics(
      header: true,
      label: card.displayTitle,
      excludeSemantics: true,
      child: url == null || url.isEmpty
          ? fallback
          : ConstrainedBox(
              constraints: BoxConstraints(maxWidth: width, maxHeight: height),
              child: CachedNetworkImage(
                imageUrl: url,
                httpHeaders: ArtworkScope.headersFor(context, url),
                filterQuality: FilterQuality.medium,
                fit: BoxFit.contain,
                alignment: centered ? Alignment.center : Alignment.centerLeft,
                placeholder: (_, _) => SizedBox(width: width, height: height),
                errorWidget: (_, _, _) =>
                    FittedBox(fit: BoxFit.scaleDown, child: fallback),
              ),
            ),
    );
  }
}
