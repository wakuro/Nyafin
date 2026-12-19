part of 'home_screen.dart';

class _HomePoster extends ConsumerWidget {
  const _HomePoster({
    required this.section,
    required this.initial,
    this.observe = false,
    this.compact = false,
  });
  final HomeSection section;
  final AnimeCard initial;
  final bool observe;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = initial.id;
    final card = initial;
    final resume = ref.watch(
      continueWatchingProvider.select(
        (value) => value.valueOrNull?.where((e) => e.animeId == id).firstOrNull,
      ),
    );
    final number = section.episodeNumbers[id];
    final viewing = ref.watch(viewingProvider).valueOrNull?[id];
    final date = section.airedAt[id];
    final episode = resume?.episodeId;
    final latest =
        number != null && episode != null && section.key == 'latest_episodes'
        ? ContinueWatchingItem(
            animeId: id,
            episodeId: episode,
            animeTitle: card.displayTitle,
            seasonNumber: 1,
            episodeNumber: number,
            progressSeconds: 0,
            updatedAt: date ?? DateTime.now(),
            airedAt: date,
            coverImageUrl: card.coverImageUrl,
            bannerImageUrl: card.bannerImageUrl,
            durationSeconds: resume?.episodeId == episode
                ? resume?.durationSeconds
                : null,
          )
        : null;
    final mark = latest == null
        ? null
        : () => ref.read(markEpisodeWatchedProvider)(latest);
    final poster = PosterCard(
      compact: compact || AppShell.isPhone(context) && !observe,
      key: ValueKey((id, number)),
      card: card,
      badge: number == null ? null : 'ÉP. $number',
      subtitle: date == null ? viewing?.label(card) : releaseDate(date),
      progress: card.isMovie
          ? resume?.progress ?? viewing?.fraction(card)
          : viewing?.fraction(card),
      progressLabel: date == null ? null : viewing?.label(card),
      onTap: () => context.push('/catalog/$id', extra: card),
      onMarkWatched: mark,
      onPlay: () => HomeScreen.play(context, ref, card),
    );
    return latest == null
        ? AnimeContextMenu(card: card, child: poster)
        : ContinueWatchingContextMenu(
            item: latest,
            onMarkWatched: mark,
            child: poster,
          );
  }
}

class _SeeAll extends StatelessWidget {
  const _SeeAll({required this.section, this.compact = false});
  final HomeSection section;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    void open() => context.push(
      '/home/category/${Uri.encodeComponent(section.key)}',
      extra: section,
    );
    if (compact) {
      return IconButton(
        tooltip: 'Voir tout · ${section.title}',
        onPressed: open,
        color: context.palette.galleryAccent,
        alignment: Alignment.centerRight,
        padding: EdgeInsets.zero,
        icon: const Icon(Icons.chevron_right_rounded),
      );
    }
    return TextButton(
      style: AppShell.isPhone(context)
          ? TextButton.styleFrom(
              foregroundColor: context.palette.galleryAccent,
              textStyle: Theme.of(context).textTheme.labelMedium,
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.only(left: 8),
              visualDensity: VisualDensity.standard,
            )
          : null,
      onPressed: open,
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Voir tout'),
          Icon(Icons.chevron_right_rounded, size: 19),
        ],
      ),
    );
  }
}

class CategoryScreen extends ConsumerStatefulWidget {
  const CategoryScreen({super.key, required this.initial});
  final HomeSection initial;
  @override
  ConsumerState<CategoryScreen> createState() => _CategoryScreenState();
}

class _CategoryScreenState extends ConsumerState<CategoryScreen> {
  final _scroll = ScrollController();
  String get keyName => widget.initial.key;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final category = MediaCategory.fromKey(keyName.split('_').first);
    if (category != null && category.name == keyName) {
      return _CategoryPage(
        key: ValueKey(category),
        category: category,
        scroll: _scroll,
      );
    }
    final sections = ref.watch(homeSectionsProvider).valueOrNull;
    final section = keyName == 'additions'
        ? ref.watch(additionsProvider)
        : keyName == 'releases'
        ? ref.watch(latestProvider)
        : category != null && keyName.endsWith('_discoveries')
        ? HomeSection(
            key: keyName,
            title: widget.initial.title,
            items: ref
                .watch(
                  AppShell.isPhone(context)
                      ? forYouProvider
                      : desktopForYouProvider,
                )
                .items
                .where((c) => c.category == category)
                .toList(),
          )
        : keyName.endsWith('_because')
        ? ref.watch(becauseWatchedProvider(category)) ??
              HomeSection(key: keyName, title: widget.initial.title)
        : category != null && keyName.endsWith('_all')
        ? HomeSection(
            key: keyName,
            title: widget.initial.title,
            items: ref.watch(categoryCardsProvider(category)),
          )
        : keyName == galleryDiscoveries
        ? ref.watch(
            AppShell.isPhone(context) ? forYouProvider : desktopForYouProvider,
          )
        : sections?.where((s) => s.key == keyName).firstOrNull ??
              (sections == null
                  ? widget.initial
                  : HomeSection(key: keyName, title: widget.initial.title));
    final episodes = switch (keyName) {
      _ when category != null && keyName.endsWith('_resume') => ref.watch(
        categoryResumeProvider(category),
      ),
      'resume' =>
        ref.watch(continueWatchingProvider).valueOrNull ??
            const <ContinueWatchingItem>[],
      'up_next' =>
        ref.watch(nextEpisodesProvider).valueOrNull ??
            const <ContinueWatchingItem>[],
      _ => null,
    };
    final rail = episodes == null
        ? null
        : _episodeRail(context, ref, episodes, upNext: keyName == 'up_next');
    final cards = seriesCards(section.items);
    final count = episodes?.length ?? cards.length;
    final scale = MediaQuery.textScalerOf(context);
    final gutter = MediaQuery.sizeOf(context).width < 720
        ? Space.md
        : Space.gutter;
    return EscapeBack(
      child: Scaffold(
        backgroundColor: context.palette.canvas,
        body: SafeArea(
          child: CustomScrollView(
            controller: _scroll,
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  gutter,
                  AppShell.topInset,
                  gutter,
                  Space.lg,
                ),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    children: [
                      BackButton(onPressed: () => pageBack(context)),
                      const SizedBox(width: Space.sm),
                      Expanded(
                        child: Text(
                          section.title,
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: gutter),
                sliver: SliverLayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.crossAxisExtent;
                    final columns = math.max(
                      1,
                      ((width + Space.md) /
                              ((rail == null ? 160 : 290) + Space.md))
                          .floor(),
                    );
                    final cell = (width - (columns - 1) * Space.md) / columns;
                    return SliverGrid.builder(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        crossAxisSpacing: Space.md,
                        mainAxisSpacing: Space.md,
                        mainAxisExtent: rail == null
                            ? cell / MediaRatio.poster + scale.scale(76)
                            : cell / MediaRatio.thumbnail +
                                  Space.md +
                                  scale.scale(52),
                      ),
                      itemCount: count,
                      itemBuilder: (_, index) => rail == null
                          ? _HomePoster(
                              section: section,
                              initial: cards[index],
                              observe: true,
                            )
                          : rail.tile(episodes![index]),
                    );
                  },
                ),
              ),
              if (count == 0)
                SliverToBoxAdapter(
                  child: Center(
                    child: Text(
                      episodes == null
                          ? 'Aucune œuvre pour le moment.'
                          : 'Aucun épisode pour le moment.',
                    ),
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: Space.xxxl)),
            ],
          ),
        ),
      ),
    );
  }
}
