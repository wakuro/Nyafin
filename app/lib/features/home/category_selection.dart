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
  final _ResumeRow? resume;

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
    final compact = phone && resume != null;
    final height = compact
        ? (width - 12) / 2 / MediaRatio.thumbnail +
              (resume!.items.length > 1 ? 14 : 0) +
              48
        : math.max(
            scale.scale(124),
            phone
                ? (width * .54).clamp(160.0, 226.0)
                : (width * .22).clamp(192.0, 320.0),
          );
    final first = selection.first;
    final rest = selection.skip(1).toList();
    final title = first.seasonYear != null || first.premiereDate != null
        ? compact
              ? 'Dernière sortie'
              : 'Dernières sorties'
        : first.addedAt != null
        ? 'Ajoutés récemment'
        : 'À découvrir';
    final text = Theme.of(context).textTheme;
    final heading = text.headlineSmall?.copyWith(
      fontWeight: FontWeight.w700,
      fontSize: phone ? 14 : null,
      letterSpacing: phone ? -.4 : null,
    );
    final feature = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Expanded(child: Text(title, style: heading)),
              _SeeAll(section: all, compact: true),
            ],
          ),
        ),
        if (!compact) const SizedBox(height: Space.sm),
        SizedBox(
          height: height,
          child: _SelectionCard(card: first, featured: true, compact: compact),
        ),
      ],
    );
    final top = Padding(
      padding: EdgeInsets.symmetric(horizontal: gutter),
      child: switch (resume) {
        final row? => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: !phone && row.items.length == 1
                  ? SizedBox(height: 48 + Space.sm + height, child: row)
                  : row,
            ),
            SizedBox(width: phone ? 12 : Space.lg),
            Expanded(child: feature),
          ],
        ),
        null => feature,
      },
    );
    if (rest.isEmpty) return top;
    if (phone) {
      final posterWidth = _SectionRail.categoryPosterWidth(size.width);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          top,
          const SizedBox(height: Space.sm),
          HomeRail(
            title: 'Autres titres',
            titleStyle: heading,
            trailing: _SeeAll(section: all),
            itemCount: rest.length,
            itemWidth: posterWidth,
            itemHeight: posterWidth / MediaRatio.poster + scale.scale(72),
            itemBuilder: (_, i) =>
                _HomePoster(section: all, initial: rest[i], compact: true),
          ),
        ],
      );
    }
    final columns = (width / scale.scale(280)).floor().clamp(1, 3);
    final count = math.min(columns, rest.length);
    const gap = Space.md;
    final cell = (width - (count - 1) * gap) / count;
    final compactHeight = math.max(104.0, scale.scale(62));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        top,
        Padding(
          padding: EdgeInsets.fromLTRB(gutter, Space.lg, gutter, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: Text('Autres titres', style: heading)),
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
                  for (final card in rest)
                    SizedBox(
                      width: cell,
                      height: compactHeight,
                      child: _SelectionCard(card: card),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SelectionCard extends StatelessWidget {
  const _SelectionCard({
    required this.card,
    this.featured = false,
    this.compact = false,
  });
  final AnimeCard card;
  final bool featured;
  final bool compact;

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
    ].join(compact ? '\n' : ' · ');
    final year = card.premiereDate?.year ?? card.seasonYear;
    void open() => context.push('/catalog/${card.id}', extra: card);
    return AnimeContextMenu(
      card: card,
      onOpen: open,
      child: ClayTappable(
        semanticLabel: 'Voir la fiche de ${card.displayTitle}',
        onTap: open,
        builder: (_, hovered, pressed) => compact && featured && year != null
            ? _MobileRelease(card: card, year: year, genre: genre)
            : ClipRRect(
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
                        box.maxWidth * (compact ? .44 : .36),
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
                                  if (featured &&
                                      !compact &&
                                      (card.seasonYear != null ||
                                          card.premiereDate != null)) ...[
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
                                        (featured && !compact
                                                ? text.titleLarge
                                                : phone
                                                ? text.labelLarge
                                                : text.titleMedium)
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                  ),
                                  if (meta.isNotEmpty) ...[
                                    const SizedBox(height: Space.xxs),
                                    Text(
                                      meta,
                                      maxLines: compact ? 2 : 1,
                                      overflow: TextOverflow.ellipsis,
                                      style:
                                          (featured && !compact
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
                                      card.synopsis?.trim().isNotEmpty ==
                                          true) ...[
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

/// B1 : uniquement la dernière sortie à côté de la reprise mobile.
class _MobileRelease extends StatelessWidget {
  const _MobileRelease({
    required this.card,
    required this.year,
    required this.genre,
  });

  final AnimeCard card;
  final int year;
  final String? genre;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final backdrop = card.backdropImageUrl;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: Radii.rSm,
            child: Stack(
              fit: StackFit.expand,
              children: [
                SmartImage(
                  url: backdrop ?? card.coverImageUrl,
                  alignment: backdrop == null
                      ? const Alignment(0, -.86)
                      : Alignment.center,
                ),
                Positioned(
                  right: 6,
                  bottom: 6,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xD915101B),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      child: Text(
                        '$year',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(
          height: 48,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                card.displayTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: palette.textHigh,
                  fontSize: 13,
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                [card.isMovie ? 'Film' : 'Série', ?genre].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: palette.textMid,
                  fontSize: 11,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
