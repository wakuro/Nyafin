part of 'home_screen.dart';

class _CategoryPage extends ConsumerWidget {
  const _CategoryPage({super.key, required this.category});
  final MediaCategory category;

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
    final recommendations = ref.watch(becauseWatchedProvider(category));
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
              if (watching.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: _ResumeRow(category: category, items: watching),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: Space.lg)),
              ],
              if (recommendations != null) ...[
                SliverToBoxAdapter(
                  child: _SectionRail(
                    section: recommendations,
                    immersive: true,
                  ),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: Space.lg)),
              ],
              SliverToBoxAdapter(
                child: _SectionRail(section: all, immersive: true),
              ),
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
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.black87, Colors.transparent],
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 12, 20, 20),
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
  const _ResumeRow({required this.category, required this.items});
  final MediaCategory category;
  final List<ContinueWatchingItem> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phone = AppShell.isPhone(context);
    final width = MediaQuery.sizeOf(context).width;
    final cell = phone
        ? ((width - 52) / 2).clamp(168.0, 248.0)
        : ((width - 2 * Space.gutter - 48) / 4).clamp(220.0, 360.0);
    final section = HomeSection(
      key: '${category.name}_resume',
      title: 'Reprendre la lecture',
    );
    final cards = ref.watch(shelfProvider).valueOrNull?.cards;
    return HomeRail(
      title: section.title,
      trailing: _SeeAll(section: section, compact: true),
      itemCount: items.length.clamp(0, discoveryLimit),
      itemWidth: cell,
      itemHeight: math.max(
        cell / MediaRatio.thumbnail,
        MediaQuery.textScalerOf(context).scale(52) + 32,
      ),
      itemBuilder: (context, index) {
        final item = items[index];
        final card = cards?[item.animeId];
        final label = item.isMovie
            ? 'Film'
            : 'S${item.seasonNumber} É${item.episodeNumber}';
        final accent = context.palette.accentSoft;
        return ContinueWatchingContextMenu(
          item: item,
          onMarkWatched: () => ref.read(markEpisodeWatchedProvider)(item),
          child: ClayTappable(
            hoverLift: 0,
            semanticLabel: 'Reprendre ${item.animeTitle}, $label',
            onTap: () => context.push(
              '/player/${item.episodeId}?animeId=${item.animeId}',
            ),
            builder: (_, hovered, pressed) => ClipRRect(
              borderRadius: Radii.rSm,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  SmartImage(
                    url: item.isMovie
                        ? card?.bannerImageUrl ?? item.wideImageUrl
                        : item.wideImageUrl ?? card?.bannerImageUrl,
                  ),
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
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: phone ? 12 : 4,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.animeTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: phone ? 15 : 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: phone ? 13 : 15,
                          ),
                        ),
                        if (!phone)
                          SizedBox(
                            height: 10,
                            child: Stack(
                              alignment: Alignment.centerLeft,
                              children: [
                                LinearProgressIndicator(
                                  value: item.progress,
                                  minHeight: 4,
                                  borderRadius: Radii.rPill,
                                  color: accent,
                                  backgroundColor: Colors.white38,
                                ),
                                Align(
                                  alignment: Alignment(
                                    item.progress * 2 - 1,
                                    0,
                                  ),
                                  child: CircleAvatar(
                                    radius: 5,
                                    backgroundColor: accent,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (phone) ResumeEdgeBar(progress: item.progress),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
