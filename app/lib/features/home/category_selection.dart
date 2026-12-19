part of 'home_screen.dart';

/// Sélection B. Le grand visuel est celui d'une œuvre, pas d'un épisode.
class _CategorySelection extends StatelessWidget {
  const _CategorySelection({
    required this.all,
    required this.selection,
    this.resume,
  });

  final HomeSection all;
  final List<AnimeCard> selection;
  final Widget? resume;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final phone = AppShell.isPhone(context);
    final gutter = phone
        ? 20.0
        : size.width < 720
        ? Space.md
        : Space.gutter;
    final scale = MediaQuery.textScalerOf(context);
    final width = size.width - 2 * gutter;
    final height = math.max(
      scale.scale(124),
      phone
          ? (width * .54).clamp(160.0, 226.0)
          : (width * .22).clamp(192.0, 320.0),
    );
    final first = selection.first;
    final rest = selection.skip(1).toList();
    final title = first.seasonYear != null || first.premiereDate != null
        ? 'Dernières sorties'
        : first.addedAt != null
        ? 'Ajoutés récemment'
        : 'À découvrir';
    final text = Theme.of(context).textTheme;
    final feature = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: text.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              _SeeAll(section: all, compact: true),
            ],
          ),
        ),
        const SizedBox(height: Space.sm),
        SizedBox(
          height: height,
          child: _SelectionCard(card: first, featured: true),
        ),
      ],
    );
    final columns = phone
        ? (width < 300 || scale.scale(14) > 19 ? 1 : 2)
        : (width / scale.scale(280)).floor().clamp(1, 3);
    final count = math.min(columns, math.max(1, rest.length));
    final gap = phone ? Space.xs : Space.md;
    final cell = (width - (count - 1) * gap) / count;
    final compactHeight = math.max(phone ? 76.0 : 104.0, scale.scale(62));
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: gutter),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (resume != null)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: SizedBox(
                    height: 48 + Space.sm + height,
                    child: resume,
                  ),
                ),
                const SizedBox(width: Space.lg),
                Expanded(child: feature),
              ],
            )
          else
            feature,
          if (rest.isNotEmpty) ...[
            const SizedBox(height: Space.lg),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Autres titres',
                    style: text.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  '${rest.length} titre${rest.length == 1 ? '' : 's'}',
                  style: text.labelMedium?.copyWith(
                    color: context.palette.galleryAccent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.sm),
            Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final (index, card) in rest.indexed)
                  SizedBox(
                    width: phone && index == rest.length - 1
                        ? width - (index % count) * (cell + gap)
                        : cell,
                    height: compactHeight,
                    child: _SelectionCard(card: card),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SelectionCard extends StatelessWidget {
  const _SelectionCard({required this.card, this.featured = false});
  final AnimeCard card;
  final bool featured;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final phone = AppShell.isPhone(context);
    final genre = card.genres
        .map(genreLabel)
        .where(
          (g) =>
              g.isNotEmpty &&
              !const {'anime', 'animé', 'animation'}.contains(g.toLowerCase()),
        )
        .firstOrNull;
    final meta = [
      if (card.seasonYear != null) '${card.seasonYear}',
      if (featured || card.seasonYear == null) ?genre,
    ].join(' · ');
    void open() => context.push('/catalog/${card.id}', extra: card);
    return AnimeContextMenu(
      card: card,
      onOpen: open,
      child: ClayTappable(
        semanticLabel: 'Voir la fiche de ${card.displayTitle}',
        onTap: open,
        builder: (_, hovered, pressed) => ClipRRect(
          borderRadius: Radii.rSm,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  if (featured)
                    Color.alphaBlend(
                      p.accent.withValues(alpha: .28),
                      p.surfaceRaised,
                    )
                  else
                    p.surfaceRaised,
                  hovered || pressed ? p.surfaceHigh : p.surface,
                ],
              ),
            ),
            child: LayoutBuilder(
              builder: (_, box) {
                final poster = math.min(
                  box.maxWidth * .36,
                  box.maxHeight * MediaRatio.poster,
                );
                final roomy = box.maxWidth > 385;
                return Row(
                  children: [
                    SizedBox(
                      width: poster,
                      height: box.maxHeight,
                      child: ClipRRect(
                        borderRadius: Radii.rXs,
                        child: SmartImage(url: card.coverImageUrl),
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: roomy
                              ? Space.lg
                              : phone
                              ? Space.xs
                              : Space.sm,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (featured && card.seasonYear != null) ...[
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'DERNIÈRE SORTIE',
                                  style: text.labelSmall?.copyWith(
                                    color: p.galleryAccent,
                                    letterSpacing: 1.1,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(height: Space.xs),
                            ],
                            Text(
                              card.displayTitle,
                              maxLines: featured ? 2 : 1,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  (featured
                                          ? text.titleLarge
                                          : phone
                                          ? text.labelLarge
                                          : text.titleMedium)
                                      ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            if (meta.isNotEmpty) ...[
                              const SizedBox(height: Space.xxs),
                              Text(
                                meta,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style:
                                    (featured
                                            ? text.bodyMedium
                                            : text.bodySmall)
                                        ?.copyWith(color: p.textMid),
                              ),
                            ],
                            if (featured &&
                                box.maxWidth > 740 &&
                                box.maxHeight >
                                    MediaQuery.textScalerOf(context)
                                        .scale(205) &&
                                card.synopsis?.trim().isNotEmpty == true) ...[
                              const SizedBox(height: Space.sm),
                              Text(
                                card.synopsis!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: text.bodyMedium,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (featured && box.maxWidth > 310)
                      Padding(
                        padding: const EdgeInsets.only(right: Space.sm),
                        child: Icon(
                          Icons.chevron_right_rounded,
                          color: p.textMid,
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
