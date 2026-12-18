part of 'browse_screen.dart';

// Une bibliothèque mixte garde sa propre destination. Ajouter un raccourci
// vers chaque catégorie qui n'a pas déjà une bibliothèque équivalente.
List<HomeSection> _destinations(
  List<HomeSection> sections,
  List<AnimeCard> all,
) {
  final libraries = sections
      .where((s) => s.key != 'top_month' && s.items.isNotEmpty)
      .toList();
  final result = <HomeSection>[];
  for (final category in MediaCategory.values) {
    final items = all.where((c) => c.category == category).toList();
    if (items.isEmpty) continue;
    final equivalent = libraries
        .where(
          (l) =>
              l.items.length == items.length &&
              l.items.every((c) => c.category == category),
        )
        .firstOrNull;
    final conflict = libraries.any(
      (l) => l.title.toLowerCase() == category.label.toLowerCase(),
    );
    final title =
        equivalent?.title ??
        (conflict
            ? switch (category) {
                MediaCategory.anime => 'Tous les animés',
                MediaCategory.series => 'Toutes les séries',
                MediaCategory.movies => 'Tous les films',
              }
            : category.label);
    result.add(HomeSection(key: category.name, title: title, items: items));
    if (equivalent != null) libraries.remove(equivalent);
  }
  return [...result, ...libraries];
}

class _CinemaScope extends ConsumerWidget {
  const _CinemaScope({
    required this.header,
    required this.gutter,
    required this.all,
    required this.selected,
    required this.select,
  });
  final Widget header;
  final double gutter;
  final List<AnimeCard> all;
  final String? selected;
  final ValueChanged<String> select;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sections = ref.watch(homeSectionsProvider).valueOrNull ?? const [];
    final destinations = _destinations(sections, all);
    final active =
        destinations.where((s) => s.key == selected).firstOrNull ??
        destinations.first;
    final cards = active.items;
    final feature =
        cards
            .where((c) => c.bannerImageUrl != null && c.logoImageUrl != null)
            .firstOrNull ??
        cards.where((c) => c.bannerImageUrl != null).firstOrNull ??
        cards.where((c) => c.coverImageUrl != null).firstOrNull ??
        cards.first;
    final phone = AppShell.isPhone(context);
    final size = MediaQuery.sizeOf(context);
    final scale = MediaQuery.textScalerOf(context);
    final p = context.palette;
    final width = phone
        ? (size.width * .32).clamp(104.0, 170.0)
        : ((size.width - 2 * gutter - 96) / 7).clamp(142.0, 220.0);
    final progress = ref.watch(viewingProvider).valueOrNull;
    void explore(HomeSection s) {
      final category = MediaCategory.fromKey(s.key);
      if (category != null) {
        AppShell.openCategory(context, category);
      } else {
        context.push('/home/category/${Uri.encodeComponent(s.key)}', extra: s);
      }
    }

    void open(AnimeCard c) => context.push('/catalog/${c.id}', extra: c);
    final title = Text(
      feature.displayTitle,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: phone ? 32 : 48,
        fontWeight: FontWeight.w800,
        color: Colors.white,
        height: 1.04,
      ),
    );
    final tileHeight = scale.scale(40) + (phone ? 36 : 68);
    final tileWidth = phone
        ? (size.width * .31).clamp(scale.scale(102).clamp(102.0, 230.0), 240.0)
        : ((size.width - 2 * gutter - 60) / 6).clamp(155.0, 260.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Stack(
          children: [
            Positioned.fill(
              child: AnimatedSwitcher(
                duration: Motion.duration(context, Motion.slow),
                layoutBuilder: (current, previous) => Stack(
                  fit: StackFit.expand,
                  children: [...previous, ?current],
                ),
                child: SmartImage(
                  key: ValueKey(feature.id),
                  url: feature.bannerImageUrl ?? feature.coverImageUrl,
                  backdrop: feature.bannerImageUrl != null,
                  alignment: const Alignment(.12, -.1),
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: phone ? Alignment.bottomLeft : Alignment.centerLeft,
                    end: phone ? Alignment.topRight : Alignment.centerRight,
                    colors: const [Color(0xe6190f17), Colors.transparent],
                    stops: const [0, .75],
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
                      p.canvas,
                      Colors.transparent,
                      Colors.transparent,
                      p.canvas,
                    ],
                    stops: const [0, .34, .55, 1],
                  ),
                ),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                header,
                Container(
                  alignment: Alignment.bottomLeft,
                  constraints: BoxConstraints(
                    minHeight: phone
                        ? (size.height * .32).clamp(226.0, 340.0)
                        : 246,
                  ),
                  padding: EdgeInsets.fromLTRB(gutter, 18, gutter, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClayTappable(
                        onTap: () => explore(active),
                        builder: (_, _, _) => Text(
                          active.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            shadows: [Shadow(blurRadius: 6)],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      AnimeContextMenu(
                        card: feature,
                        child: ClayTappable(
                          onTap: () => open(feature),
                          semanticLabel: feature.displayTitle,
                          builder: (_, _, _) => MediaLogo(
                            card: feature,
                            fallback: title,
                            width: phone ? 198 : 345,
                            height: phone ? 78 : 110,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      ClayButton(
                        label: 'Explorer',
                        variant: ClayVariant.primary,
                        icon: Icons.arrow_forward_rounded,
                        onPressed: () => explore(active),
                      ),
                    ],
                  ),
                ),
                if (phone)
                  SizedBox(
                    height: tileHeight,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsets.symmetric(horizontal: gutter),
                      itemCount: destinations.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 9),
                      itemBuilder: (_, i) {
                        final section = destinations[i];
                        return SizedBox(
                          width: section.title.length > 10
                              ? tileWidth * 1.35
                              : tileWidth,
                          child: _Triptych(section, section == active, () {
                            select(section.key);
                            if (section == active ||
                                MediaCategory.fromKey(section.key) != null) {
                              explore(section);
                            }
                          }),
                        );
                      },
                    ),
                  )
                else
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: gutter),
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (final s in destinations)
                          SizedBox(
                            width: tileWidth,
                            height: tileHeight,
                            child: _Triptych(
                              s,
                              s == active,
                              () => s == active ? explore(s) : select(s.key),
                            ),
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: 16),
              ],
            ),
          ],
        ),
        HomeRail(
          key: ValueKey(active.key),
          title: active.title,
          trailing: TextButton(
            onPressed: () => explore(active),
            child: const Text('Tout voir'),
          ),
          itemWidth: width,
          itemHeight: width / MediaRatio.poster + scale.scale(70) + 16,
          itemCount: cards.length.clamp(1, 20),
          itemBuilder: (_, i) {
            final c = cards[i];
            return AnimeContextMenu(
              card: c,
              child: PosterCard(
                card: c,
                compact: true,
                onTap: () => open(c),
                onPlay: () => HomeScreen.play(context, ref, c),
                progress: progress?[c.id]?.fraction(c),
                subtitle: progress?[c.id]?.label(c),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _Triptych extends StatelessWidget {
  const _Triptych(this.section, this.selected, this.onTap);
  final HomeSection section;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = context.palette.isDark
        ? context.palette.galleryAccent
        : context.palette.accentGlow;
    final images = section.items
        .map((c) => c.coverImageUrl ?? c.bannerImageUrl)
        .nonNulls
        .take(3)
        .toList();
    final count = section.items.length;
    return Semantics(
      selected: selected,
      child: ClayTappable(
        semanticLabel: '${section.title}, $count',
        onTap: onTap,
        builder: (_, hovered, _) => Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: context.palette.brandDeep,
            borderRadius: Radii.rSm,
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: Radii.rSm,
            border: Border.all(
              width: selected ? 2.5 : 1,
              color: selected
                  ? accent
                  : hovered
                  ? Colors.white
                  : Colors.white24,
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (images.isNotEmpty)
                Transform(
                  transform: Matrix4.skewX(-.12),
                  alignment: Alignment.center,
                  child: Transform.scale(
                    scaleX: 1.16,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 2,
                      children: [
                        for (final url in images)
                          Expanded(
                            child: SmartImage(
                              url: url,
                              alignment: const Alignment(0, -.4),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      Color(0xf9110815),
                      Color(0x88110915),
                      Colors.transparent,
                    ],
                    stops: [0, .48, .9],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 4, 8, 9),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      section.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: AppShell.isPhone(context) ? 15 : 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '$count œuvre${count > 1 ? 's' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: selected ? accent : Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
