part of 'home_screen.dart';

class _CategoryPage extends ConsumerWidget {
  const _CategoryPage({
    super.key,
    required this.category,
    required this.scroll,
  });
  final MediaCategory category;
  final ScrollController scroll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phone = AppShell.isPhone(context);
    final shelf = ref.watch(shelfProvider);
    final cards = ref.watch(categoryCardsProvider(category));
    final hero = ref.watch(
      phone
          ? categoryPostersProvider(category)
          : categoryHeroProvider(category),
    );
    final watching = ref.watch(categoryResumeProvider(category));
    final feed = ref.watch(
      categoryFeedProvider((category: category, phone: phone)),
    );
    final split =
        watching.isNotEmpty &&
        feed.selection.isNotEmpty &&
        (phone || MediaQuery.sizeOf(context).width >= 1000) &&
        MediaQuery.textScalerOf(context).scale(16) <= 21;
    final all = HomeSection(
      key: '${category.name}_all',
      title: category.label,
      items: cards,
    );
    final content = cards.isEmpty
        ? _ColdStart(
            loading: shelf.isLoading,
            failed: shelf.hasError,
            retry: () => ref.invalidate(revisionProvider),
            emptyTitle: 'Aucun titre dans ${category.label}',
          )
        : CustomScrollView(
            controller: scroll,
            slivers: [
              if (hero.isNotEmpty)
                SliverToBoxAdapter(
                  child: ValueListenableBuilder(
                    valueListenable: ref.watch(appearanceControllerProvider),
                    builder: (context, appearance, _) => HeroCarousel(
                      items: hero,
                      immersive: true,
                      interval: appearance.autoRotate
                          ? appearance.interval
                          : null,
                      onOpen: (card) =>
                          context.push('/catalog/${card.id}', extra: card),
                      onPlay: (card) => HomeScreen.play(context, ref, card),
                    ),
                  ),
                )
              else
                const SliverToBoxAdapter(
                  child: SizedBox(height: AppShell.topInset),
                ),
              if (watching.isNotEmpty && !split) ...[
                SliverToBoxAdapter(
                  child: _ResumeRow(category: category, items: watching),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: Space.lg)),
              ],
              if (feed.selection.isNotEmpty)
                SliverToBoxAdapter(
                  child: _CategorySelection(
                    all: all,
                    selection: feed.selection,
                    resume: split
                        ? _ResumeRow(
                            category: category,
                            items: watching,
                            inline: true,
                          )
                        : null,
                  ),
                )
              else
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: phone ? 20 : Space.gutter,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Tous les titres',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                        ),
                        _SeeAll(section: all, compact: true),
                      ],
                    ),
                  ),
                ),
              for (final recommendations in feed.personal) ...[
                const SliverToBoxAdapter(child: SizedBox(height: Space.lg)),
                SliverToBoxAdapter(
                  child: _SectionRail(
                    section: recommendations,
                    immersive: true,
                  ),
                ),
              ],
              const SliverToBoxAdapter(child: SizedBox(height: Space.xxl)),
            ],
          );
    return EscapeBack(
      fallback: phone ? '/browse' : '/home',
      child: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(child: content),
            if (phone)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: ListenableBuilder(
                  listenable: scroll,
                  builder: (context, child) {
                    final opacity = scroll.hasClients
                        ? (scroll.offset / 80).clamp(0.0, 1.0)
                        : 0.0;
                    final p = context.palette;
                    final surface = p.isDark ? p.canvas : p.brandDeep;
                    return DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color.lerp(Colors.black87, surface, opacity)!,
                            surface.withValues(alpha: opacity),
                          ],
                        ),
                      ),
                      child: child,
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 12, 20, 12),
                    child: Row(
                      children: [
                        BackButton(
                          color: Colors.white,
                          onPressed: () =>
                              pageBack(context, fallback: '/browse'),
                        ),
                        const SizedBox(width: Space.xs),
                        Expanded(
                          child: FittedBox(
                            alignment: Alignment.centerLeft,
                            fit: BoxFit.scaleDown,
                            child: Text(
                              category.label,
                              style: Theme.of(context).textTheme.headlineMedium
                                  ?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ),
                        ),
                        IconButton.filled(
                          tooltip: 'Rechercher',
                          onPressed: () => showSearchOverlay(context),
                          style: IconButton.styleFrom(
                            backgroundColor: context.palette.brandDeep,
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.search_rounded),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ResumeRow extends ConsumerWidget {
  const _ResumeRow({
    required this.category,
    required this.items,
    this.inline = false,
  });
  final bool inline;
  final MediaCategory category;
  final List<ContinueWatchingItem> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phone = AppShell.isPhone(context);
    final width = MediaQuery.sizeOf(context).width;
    final cell = phone
        ? inline
              ? (width - 52) / 2
              : ((width - 52) / 2).clamp(168.0, 248.0)
        : ((width - 2 * Space.gutter - 48) / 4).clamp(220.0, 360.0);
    final section = HomeSection(
      key: '${category.name}_resume',
      title: 'Reprendre la lecture',
    );
    final cards = ref.watch(visibleShelfProvider).valueOrNull?.cards;
    String? imageUrl(int index) {
      final item = items[index];
      final banner = cards?[item.animeId]?.bannerImageUrl;
      return item.isMovie
          ? banner ?? item.wideImageUrl
          : item.wideImageUrl ?? banner;
    }

    String labelFor(ContinueWatchingItem item) =>
        item.isMovie ? 'Film' : 'S${item.seasonNumber} É${item.episodeNumber}';

    Widget caption(BuildContext context, int index) {
      final item = items[index];
      return ClayTappable(
        semanticLabel: 'Ouvrir ${item.animeTitle}',
        hoverLift: 0,
        onTap: () => context.push(
          '/catalog/${item.animeId}',
          extra: cards?[item.animeId] ?? item.toCard(),
        ),
        builder: (_, _, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              item.animeTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
            Text(
              labelFor(item),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: context.palette.textMid, fontSize: 11),
            ),
          ],
        ),
      );
    }

    Widget tile(BuildContext context, int index) {
      final item = items[index];
      final label = labelFor(item);
      return ContinueWatchingContextMenu(
        item: item,
        onMarkWatched: () => ref.read(markEpisodeWatchedProvider)(item),
        child: ClayTappable(
          hoverLift: 0,
          semanticLabel: 'Reprendre ${item.animeTitle}, $label',
          onTap: () =>
              context.push('/player/${item.episodeId}?animeId=${item.animeId}'),
          builder: (_, hovered, pressed) => ClipRRect(
            borderRadius: Radii.rSm,
            child: Stack(
              fit: StackFit.expand,
              children: [
                SmartImage(url: imageUrl(index)),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.black87],
                      stops: [.2, 1],
                    ),
                  ),
                ),
                if (hovered || pressed)
                  const Center(
                    child: Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 36,
                    ),
                  ),
                if (phone)
                  Positioned(
                    left: 8,
                    bottom: 8,
                    child: Text(
                      formatDuration(Duration(seconds: item.progressSeconds)),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  )
                else
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 12,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.animeTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: Colors.white70, fontSize: 15),
                        ),
                      ],
                    ),
                  ),
                ResumeEdgeBar(progress: item.progress),
              ],
            ),
          ),
        ),
      );
    }

    final height = phone
        ? cell / MediaRatio.thumbnail
        : math.max(
            cell / MediaRatio.thumbnail,
            MediaQuery.textScalerOf(context).scale(52) + 32,
          );
    final trailing = _SeeAll(section: section, compact: true);
    final title = phone && inline ? 'Reprendre' : section.title;
    if (items.length > 1) {
      return ResumeFan(
        title: title,
        items: items,
        trailing: trailing,
        inline: inline,
        cardWidth: cell,
        cardHeight: height,
        imageUrl: imageUrl,
        cardBuilder: tile,
        captionBuilder: phone ? caption : null,
      );
    }
    if (phone) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: inline ? 0 : 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                trailing,
              ],
            ),
            SizedBox(width: cell, height: height, child: tile(context, 0)),
            const SizedBox(height: 6),
            caption(context, 0),
          ],
        ),
      );
    }
    return HomeRail(
      title: section.title,
      trailing: trailing,
      inline: inline,
      itemCount: items.length,
      itemWidth: cell,
      itemHeight: height,
      itemBuilder: tile,
    );
  }
}
