part of 'hero_carousel.dart';

class _ImmersiveHero extends ConsumerWidget {
  const _ImmersiveHero({
    required this.items,
    required this.index,
    required this.onSelect,
    required this.onPlay,
    required this.onOpen,
  });
  final List<AnimeCard> items;
  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback onPlay;
  final VoidCallback onOpen;

  AnimeCard get card => items[index];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final size = MediaQuery.sizeOf(context);
    final phone = AppShell.isPhone(context);
    final p = context.palette;
    final inset = phone
        ? 20.0
        : size.width < 900
        ? 28.0
        : Space.gutter;
    final height = phone
        ? math.max(360.0, size.height * .79)
        : math.max(460.0, size.height * .74);
    final accent = p.isDark ? p.galleryAccent : p.accentGlow;
    final backdrop = card.backdropImageUrl;
    final artwork = AnimatedSwitcher(
      duration: Motion.duration(context, Motion.slow),
      layoutBuilder: (current, previous) =>
          Stack(fit: StackFit.expand, children: [...previous, ?current]),
      child: backdrop == null
          ? DecoratedBox(decoration: BoxDecoration(gradient: p.galleryLight))
          : SmartImage(
              key: ValueKey(card.id),
              url: backdrop,
              backdrop: true,
              alignment: phone ? Alignment.center : const Alignment(0, -.45),
            ),
    );
    final multiple = items.length > 1;
    final meta = _meta(phone);
    final metadata = Text(
      meta,
      textAlign: phone ? TextAlign.center : TextAlign.left,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w600,
        fontSize: phone ? 16 : 18,
      ),
    );
    final details = Column(
      crossAxisAlignment: phone
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _logo(context, phone),
        if (meta.isNotEmpty) ...[
          SizedBox(height: phone ? 12 : 22),
          if (phone)
            FittedBox(fit: BoxFit.scaleDown, child: metadata)
          else
            metadata,
        ],
        if (!phone && card.synopsis?.trim().isNotEmpty == true) ...[
          const SizedBox(height: Space.lg),
          Text(
            card.synopsis!,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              height: 1.5,
            ),
          ),
        ],
        SizedBox(height: phone ? 22 : 30),
        if (phone)
          _MobileHeroActions(card: card, onPlay: onPlay)
        else
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Space.sm,
            runSpacing: Space.xs,
            children: [
              FilledButton.icon(
                onPressed: onPlay,
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: p.onAccent,
                  minimumSize: const Size(120, 50),
                  visualDensity: VisualDensity.standard,
                  textStyle: const TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(_playLabels(ref, card).full),
              ),
              _Bookmark(key: ValueKey(card.id), card: card),
            ],
          ),
      ],
    );
    var distance = 0.0;
    return GestureDetector(
      onHorizontalDragStart: !multiple ? null : (_) => distance = 0,
      onHorizontalDragUpdate: !multiple ? null : (d) => distance += d.delta.dx,
      onHorizontalDragEnd: !multiple
          ? null
          : (d) {
              final speed = d.primaryVelocity ?? 0;
              if (speed.abs() > 100 || distance.abs() > 40) {
                final direction = speed.abs() > 100 ? speed : distance;
                onSelect(index + (direction < 0 ? 1 : -1));
              }
            },
      onTap: onOpen,
      child: RepaintBoundary(
        child: Stack(
          children: [
            if (phone)
              Positioned.fill(child: _GrandAngle(artwork: artwork))
            else ...[
              // Couvrir les sous-pixels du bord inférieur avec la fin opaque du fondu.
              Positioned.fill(bottom: 4, child: artwork),
              const Positioned.fill(
                bottom: 4,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Color(0xF0171019),
                        Color(0xA6171019),
                        Colors.transparent,
                      ],
                      stops: [0, .32, .68],
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black87,
                        Colors.transparent,
                        Colors.transparent,
                        const Color(0xB3171019),
                        p.canvas,
                      ],
                      stops: const [0, .27, .7, .93, .99],
                    ),
                  ),
                ),
              ),
            ],
            Container(
              constraints: BoxConstraints(minHeight: height),
              padding: EdgeInsets.fromLTRB(
                inset,
                AppShell.topInset + Space.lg,
                inset,
                phone ? 12 : 8,
              ),
              alignment: Alignment.bottomCenter,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: phone
                    ? CrossAxisAlignment.center
                    : CrossAxisAlignment.start,
                children: [
                  if (phone)
                    details
                  else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        SizedBox(
                          width: math.min(
                            610,
                            size.width * (multiple ? .43 : .65),
                          ),
                          child: details,
                        ),
                        if (multiple) _previews(context, accent),
                      ],
                    ),
                  SizedBox(height: phone ? 10 : 16),
                  if (multiple)
                    _dots(accent)
                  else
                    SizedBox(height: phone ? 42 : 32),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _meta(bool phone) {
    final episodes = card.episodeCount ?? 0;
    final minutes = card.durationMinutes ?? 0;
    final duration = card.isMovie
        ? (minutes > 0 ? '$minutes min' : 'Film')
        : episodes > 0
        ? '$episodes épisode${episodes > 1 ? 's' : ''}'
        : null;
    final genres = card.genres
        .map(genreLabel)
        .where(
          (g) =>
              g.isNotEmpty &&
              !const {'animation', 'anime', 'animé'}.contains(g.toLowerCase()),
        )
        .take(phone ? 1 : 2)
        .join(', ');
    return [
      if (card.seasonYear != null) '${card.seasonYear}',
      if (!phone && duration != null) duration,
      if (genres.isNotEmpty) genres,
      if (phone && duration != null) duration,
    ].join('   ·   ');
  }

  Widget _logo(BuildContext context, bool phone) {
    final title = Text(
      card.displayTitle,
      maxLines: 3,
      overflow: TextOverflow.ellipsis,
      textAlign: phone ? TextAlign.center : TextAlign.left,
      style: TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w800,
        fontSize: phone
            ? 34
            : (MediaQuery.sizeOf(context).width * .044).clamp(32.0, 68.0),
        letterSpacing: -1.5,
        height: 1.05,
      ),
    );
    return MediaLogo(
      card: card,
      fallback: title,
      centered: phone,
      width: phone
          ? math.min(300, MediaQuery.sizeOf(context).width * .60)
          : 375,
      height: phone ? 92 : 130,
    );
  }

  Widget _dots(Color accent) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final (i, item) in items.indexed)
        Semantics(
          selected: i == index,
          child: ClayTappable(
            semanticLabel: 'Afficher ${item.displayTitle}',
            hoverLift: 0,
            onTap: () => onSelect(i),
            builder: (_, hovered, _) => SizedBox(
              width: i == index ? 32 : 18,
              height: 42,
              child: Center(
                child: Container(
                  width: i == index ? 24 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    borderRadius: Radii.rPill,
                    color: i == index || hovered ? accent : Colors.white60,
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );

  Widget _previews(BuildContext context, Color accent) {
    final width = (MediaQuery.sizeOf(context).width * .073).clamp(48.0, 112.0);
    final start = math.max(0, index - 3);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, item) in items.indexed.skip(start).take(4))
          Padding(
            padding: EdgeInsets.only(left: width * .13),
            child: ClayTappable(
              semanticLabel: 'Sélectionner ${item.displayTitle}',
              onTap: () => i == index ? onOpen() : onSelect(i),
              builder: (_, hovered, _) => Container(
                width: width,
                height: width / MediaRatio.poster,
                foregroundDecoration: BoxDecoration(
                  borderRadius: Radii.rSm,
                  border: i == index || hovered
                      ? Border.all(
                          color: accent,
                          width: 2,
                          strokeAlign: BorderSide.strokeAlignOutside,
                        )
                      : null,
                ),
                child: ClipRRect(
                  borderRadius: Radii.rSm,
                  child: item.coverImageUrl == null
                      ? ColoredBox(
                          color: context.palette.surfaceRaised,
                          child: Center(
                            child: Text(
                              item.displayTitle,
                              textAlign: TextAlign.center,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                      : SmartImage(url: item.coverImageUrl),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Grand angle : le visuel finit avant les commandes, même pendant un fondu.
class _GrandAngle extends StatelessWidget {
  const _GrandAngle({required this.artwork});

  final Widget artwork;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final base = p.isDark ? p.canvas : p.brandDeep;
    final clear = base.withValues(alpha: 0);
    final size = MediaQuery.sizeOf(context);
    final bottom = (size.width * .34).clamp(120.0, 150.0);
    // Le fondu suit le logo plutôt que de s’étirer sur tout le portrait.
    final portrait = size.height > size.width;
    final fade = portrait ? (size.width * .51).clamp(160.0, 245.0) : null;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (!p.isDark)
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [base, p.canvas],
                stops: const [.86, .98],
              ),
            ),
          ),
        Positioned.fill(
          bottom: bottom,
          child: ClipRect(child: artwork),
        ),
        // Dépasser le bord de l’image : au même sous-pixel, l’anticrénelage
        // du dégradé laisserait transparaître une ligne de l’illustration.
        Positioned(
          top: fade == null ? 0 : null,
          height: fade,
          left: 0,
          right: 0,
          bottom: bottom - 4,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  portrait ? clear : base.withValues(alpha: .18),
                  clear,
                  clear,
                  base.withValues(alpha: .14),
                  base.withValues(alpha: .68),
                  base.withValues(alpha: .98),
                  base,
                ],
                stops: portrait
                    ? const [0, .06, .12, .26, .55, .81, .96]
                    : const [0, .26, .43, .57, .72, .87, .96],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

({String short, String full}) _playLabels(WidgetRef ref, AnimeCard card) {
  final resume = ref
      .watch(continueWatchingProvider)
      .valueOrNull
      ?.where((e) => e.animeId == card.id)
      .firstOrNull;
  final action = resume == null ? 'Regarder' : 'Reprendre';
  return (
    short: action,
    full: resume != null && !card.isMovie
        ? '$action · Ép. ${resume.episodeNumber}'
        : action,
  );
}

/// Les deux capsules B sont communes à la galerie et au plein cadre.
class _MobileHeroActions extends ConsumerWidget {
  const _MobileHeroActions({
    required this.card,
    required this.onPlay,
    this.listColor = Colors.white,
  });

  final AnimeCard card;
  final VoidCallback onPlay;
  final Color listColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final label = _playLabels(ref, card);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 480),
      child: Row(
        children: [
          Expanded(
            child: _HeroCapsule(
              label: label.short,
              semanticLabel: label.full,
              foreground: p.onAccent,
              icon: Icons.play_arrow_rounded,
              accent: p.isDark ? p.galleryAccent : p.accentGlow,
              onTap: onPlay,
            ),
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: _Bookmark(
              key: ValueKey(card.id),
              card: card,
              capsuleColor: listColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroCapsule extends StatelessWidget {
  const _HeroCapsule({
    required this.label,
    required this.semanticLabel,
    required this.foreground,
    required this.icon,
    required this.onTap,
    this.accent,
  });

  final String label;
  final String semanticLabel;
  final Color foreground;
  final IconData icon;
  final VoidCallback onTap;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final fill = accent;
    final height = (MediaQuery.sizeOf(context).width * .14).clamp(50.0, 60.0);
    return ClayTappable(
      semanticLabel: semanticLabel,
      onTap: onTap,
      builder: (context, hovered, _) {
        final face = Container(
          height: height,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: Space.sm),
          decoration: BoxDecoration(
            borderRadius: Radii.rPill,
            border: Border.all(
              color: fill == null
                  ? foreground.withValues(alpha: hovered ? 1 : .55)
                  : hovered
                  ? Colors.white
                  : const Color(0x8cffffff),
            ),
            gradient: LinearGradient(
              begin: const Alignment(-.25, -1),
              end: const Alignment(.25, .3),
              colors: fill == null
                  ? const [Color(0x2bffffff), Color(0x0affffff)]
                  : [Color.lerp(fill, Colors.white, .32)!, fill],
            ),
          ),
          child: ExcludeSemantics(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: fill == null ? 21 : 25, color: foreground),
                  const SizedBox(width: Space.xs),
                  Text(
                    label,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        if (fill != null) return face;
        return ClipRRect(
          borderRadius: Radii.rPill,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 9, sigmaY: 9),
            child: face,
          ),
        );
      },
    );
  }
}

class _Bookmark extends ConsumerWidget {
  const _Bookmark({super.key, required this.card, this.capsuleColor});
  final AnimeCard card;
  final Color? capsuleColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(animeStateProvider(card.id)).valueOrNull != null;
    final tooltip = saved ? 'Statut et favoris' : 'Ajouter à ma liste';
    Future<void> onPressed() async {
      if (saved) {
        final box = context.findRenderObject() as RenderBox;
        return showContextMenu(
          context: context,
          globalPosition: box.localToGlobal(box.size.bottomCenter(Offset.zero)),
          entries: buildAnimeMenu(context, ref, card: card),
        );
      }
      final result = await ref.read(addToLibraryProvider)(card.id);
      if (!context.mounted) return;
      final undo = result.valueOrNull?.undo;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.errorOrNull?.message ?? 'Ajouté à ma liste.'),
          action: undo == null
              ? null
              : SnackBarAction(label: 'Annuler', onPressed: undo),
        ),
      );
    }

    if (capsuleColor case final color?) {
      return _HeroCapsule(
        foreground: color,
        label: 'Ma liste',
        semanticLabel: saved ? 'Ma liste, statut et favoris' : tooltip,
        icon: saved ? Icons.check_rounded : Icons.bookmark_outline_rounded,
        onTap: onPressed,
      );
    }
    return IconButton.filled(
      tooltip: tooltip,
      style: IconButton.styleFrom(
        backgroundColor: context.palette.surface.withValues(alpha: .92),
        foregroundColor: context.palette.textHigh,
        minimumSize: const Size.square(50),
      ),
      onPressed: onPressed,
      icon: Icon(
        saved ? Icons.bookmark_rounded : Icons.bookmark_outline_rounded,
      ),
    );
  }
}
