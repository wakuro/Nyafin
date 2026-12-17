import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../domain/entities/anime.dart';
import '../../shared/widgets/media/poster_card.dart';
import '../../shared/widgets/media/smart_image.dart';
import '../catalog/menus/anime_menu.dart';

/// Le texte dicte la hauteur de la ligne quand la police est agrandie.
class SearchResultTile extends ConsumerWidget {
  const SearchResultTile({
    super.key,
    required this.hit,
    required this.onOpen,
    this.focusNode,
  });

  final SearchHit hit;
  final VoidCallback onOpen;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final card = hit.toCard();
    final p = context.palette;
    final theme = Theme.of(context);
    final metadata = [
      kindLabel(card.kind),
      if (hit.year != null) '${hit.year}',
    ].join(' · ');
    final row = Material(
      type: MaterialType.transparency,
      child: InkWell(
        focusNode: focusNode,
        onTap: onOpen,
        borderRadius: Radii.rSm,
        focusColor: p.accent.withValues(alpha: 0.28),
        hoverColor: p.surfaceRaised,
        child: Padding(
          padding: const EdgeInsets.all(Space.xs),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: Radii.rXs,
                child: SizedBox(
                  width: Space.xxl,
                  height: Space.xxl / MediaRatio.poster,
                  child: SmartImage(
                    url: card.coverImageUrl,
                    tone: animeTone(p, card.colorHex),
                  ),
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hit.title,
                      style: theme.textTheme.titleMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (hit.titleRomaji case final alias?)
                      Text(
                        alias,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: p.textMid,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    const SizedBox(height: Space.xxs),
                    Text(
                      metadata,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: p.textMid,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Space.xs),
              Icon(Icons.chevron_right_rounded, color: p.textMid),
            ],
          ),
        ),
      ),
    );
    return AnimeContextMenu(card: card, onOpen: onOpen, child: row);
  }
}
