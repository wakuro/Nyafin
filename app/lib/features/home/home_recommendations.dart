part of 'home_controller.dart';

/// Une visite dure tant que l'accueil ou sa grille est monté. Ni une écriture
/// du catalogue, ni le retour d'une fiche ne relisent les dernières sélections.
final _visitProvider = Provider.autoDispose<_Visit?>((ref) {
  final profile = ref.watch(profileKeyProvider);
  if (!ref.watch(heroTasteProvider.select((taste) => taste != null))) {
    return null;
  }
  final controller = ref.read(heroTasteProvider.notifier);
  final prefs =
      controller._cachedPreferences ??
      ref.watch(_preferencesProvider).valueOrNull;
  if (prefs == null && ref.watch(_preferencesProvider).isLoading) return null;
  final visit = _Visit(prefs, profile);
  // Un choix explicite peut changer le classement en cours de visite.
  // Garder l'historique d'avant la visite pour ne pas pénaliser ses favoris.
  ref.listen(heroTasteProvider, (_, _) {
    for (final rotation in [
      visit.posters,
      visit.banners,
      visit.mobileRail,
      visit.desktopRail,
    ]) {
      rotation._order = const [];
    }
  });
  return visit;
});

final _preferencesProvider = FutureProvider<SharedPreferences?>(
  (ref) => ref.read(heroTasteProvider.notifier)._preferences(),
);

class _Visit {
  _Visit(SharedPreferences? prefs, String profile)
    : posters = _Rotation(prefs, 'home.posters.$profile'),
      banners = _Rotation(prefs, 'home.banners.$profile'),
      mobileRail = _Rotation(prefs, 'home.discoveries.phone.$profile'),
      desktopRail = _Rotation(prefs, 'home.discoveries.desktop.$profile');

  final _Rotation posters, banners, mobileRail, desktopRail;
}

class _Rotation {
  _Rotation(this._prefs, this._key)
    : _history = _prefs?.getStringList(_key) ?? const [];

  final SharedPreferences? _prefs;
  final String _key;
  final List<String> _history;
  List<String> _order = const [];

  /// Le serveur reste la référence pour les titres disponibles.
  List<AnimeCard> select(
    List<AnimeCard> ranked,
    int limit, {
    bool all = false,
  }) {
    final available = {for (final c in ranked) seriesKey(c.id): c};
    final items = <AnimeCard>[];
    for (final id in _order) {
      if (available.remove(id) case final card?) items.add(card);
    }
    // D'abord les nouveautés, dans l'ordre personnalisé. Les œuvres déjà
    // proposées reviennent des plus anciennes aux plus récentes.
    final recent = <AnimeCard>[];
    for (final id in _history) {
      if (available.remove(id) case final card?) recent.add(card);
    }
    items.addAll(available.values);
    items.addAll(recent);
    final result = all ? items : items.take(limit).toList();
    final next = [for (final c in result) seriesKey(c.id)];
    final shown = next.take(limit).toList();
    if (shown.isNotEmpty && !listEquals(shown, _order.take(limit).toList())) {
      // La tête passe en dernier même si tout le catalogue tient à l'écran.
      final history = <String>{..._history}..removeAll(shown);
      history.addAll(shown.skip(1));
      history.add(shown.first);
      // Conserver un tour complet, sinon les premières tendances évincées
      // de l'historique repassent devant les œuvres encore inédites.
      final capacity = ranked.length + limit;
      final bounded = history.skip(
        (history.length - capacity).clamp(0, history.length),
      );
      _prefs?.setStringList(_key, bounded.toList()).ignore();
    }
    _order = next;
    return result;
  }
}

const discoveryLimit = 20;

// Ne pas présenter un ancien film importé hier comme une nouvelle sortie.
DateTime? _release(AnimeCard card) =>
    card.premiereDate ??
    (card.seasonYear == null ? null : DateTime.utc(card.seasonYear!));

int _recentFirst(DateTime? a, DateTime? b) => a == null
    ? (b == null ? 0 : 1)
    : b == null
    ? -1
    : b.compareTo(a);

List<AnimeCard> releaseOrder(Iterable<AnimeCard> cards) =>
    cards.toList()..sort((a, b) {
      final order = _recentFirst(_release(a), _release(b));
      return order != 0 ? order : _recentFirst(a.addedAt, b.addedAt);
    });

HomeSection latestSection(Iterable<AnimeCard> cards, {bool byRelease = true}) {
  if (byRelease) {
    final releases = releaseOrder(
      cards.where((c) => c.premiereDate != null || c.seasonYear != null),
    );
    if (releases.isNotEmpty) {
      return HomeSection(
        key: 'releases',
        title: 'Dernières sorties',
        items: releases,
      );
    }
  }
  final added = cards.where((c) => c.addedAt != null).toList()
    ..sort((a, b) => _recentFirst(a.addedAt, b.addedAt));
  return HomeSection(
    key: 'additions',
    title: 'Ajoutés récemment',
    items: added,
  );
}

final latestProvider = Provider.autoDispose(
  (ref) => latestSection(
    ref.watch(visibleShelfProvider).valueOrNull?.cards.values ??
        const <AnimeCard>[],
  ),
);

final additionsProvider = Provider.autoDispose((ref) {
  final latest = ref.watch(latestProvider);
  if (latest.key == 'additions') return latest;
  return latestSection(
    ref.watch(visibleShelfProvider).valueOrNull?.cards.values ??
        const <AnimeCard>[],
    byRelease: false,
  );
});

// Seuls les aperçus consomment les places disponibles. Les grilles « Voir tout »
// relisent les sources complètes, y compris les titres déjà montrés ailleurs.
List<HomeSection> homeFeed({
  required List<HomeSection> libraries,
  required HomeSection latest,
  HomeSection? additions,
  required Set<String> ongoing,
  required List<HomeSection> personal,
}) {
  final seen = {...ongoing};
  final result = <HomeSection>[];
  void add(HomeSection section, int limit, {int minimum = 1}) {
    final available = <String>{};
    final ranked = section.key == 'top_month';
    final source = ranked ? section.items.take(limit) : section.items;
    final items = source
        .where((c) => !seen.contains(c.id) && available.add(c.id))
        .take(limit)
        .toList();
    if (items.length < minimum) return;
    seen.addAll(items.map((c) => c.id));
    result.add(
      HomeSection(
        key: section.key,
        title: section.title,
        items: items,
        ranks: ranked
            ? {for (final (index, card) in source.indexed) card.id: index + 1}
            : const {},
        episodeNumbers: section.episodeNumbers,
        airedAt: section.airedAt,
      ),
    );
  }

  add(latest, 8);
  if (additions != null && latest.key != additions.key) add(additions, 8);
  for (final section in libraries.where((s) => s.key == 'latest_episodes')) {
    add(section, discoveryLimit);
  }
  for (final section in libraries) {
    if (!const {
      'for_you',
      'top_month',
      'latest_episodes',
    }.contains(section.key)) {
      add(section, 12);
    }
  }
  for (final section in libraries.where((s) => s.key == 'top_month')) {
    add(section, 10, minimum: 3);
  }
  for (final section in personal) {
    add(section, 8, minimum: 3);
  }
  return result;
}

typedef CategoryFeed = ({
  List<AnimeCard> selection,
  List<HomeSection> personal,
});

CategoryFeed categoryFeed(
  List<AnimeCard> cards,
  Set<String> ongoing,
  List<HomeSection> personal,
) {
  final remaining = {
    for (final c in cards)
      if (!ongoing.contains(c.id)) c.id: c,
  };
  final selection = remaining.values.take(9).toList();
  for (final c in selection) {
    remaining.remove(c.id);
  }
  final suggestions = <HomeSection>[];
  // Réserver d'abord les correspondances les plus précises (« Parce que… »),
  // puis rétablir l'ordre d'affichage à la fin de la page.
  for (final section in personal.reversed) {
    final limit = personal.length > 1 && section.key.endsWith('_because')
        ? 3
        : discoveryLimit;
    final items = seriesCards(
      section.items.where((c) => remaining.containsKey(c.id)).take(limit),
    );
    if (items.length < 3) continue;
    for (final c in items) {
      remaining.remove(c.id);
    }
    suggestions.insert(
      0,
      HomeSection(key: section.key, title: section.title, items: items),
    );
  }
  return (selection: selection, personal: suggestions);
}

final categoryFeedProvider = Provider.autoDispose.family((
  ref,
  ({MediaCategory category, bool phone}) view,
) {
  final category = view.category;
  final cards = ref.watch(categoryCardsProvider(category));
  final ongoing = {
    for (final item in ref.watch(categoryResumeProvider(category)))
      item.animeId,
  };
  final personal = <HomeSection>[];
  if (cards.length - ongoing.length >= 12) {
    final because = ref.watch(becauseWatchedProvider(category));
    final forYou = ref.watch(
      view.phone ? forYouProvider : desktopForYouProvider,
    );
    personal.add(
      HomeSection(
        key: '${category.name}_discoveries',
        title: forYou.title,
        items: forYou.items.where((c) => c.category == category).toList(),
      ),
    );
    if (because != null) personal.add(because);
  }
  return categoryFeed(cards, ongoing, personal);
});

final categoryCardsProvider = Provider.autoDispose.family((
  ref,
  MediaCategory category,
) {
  final shelf = ref.watch(visibleShelfProvider).valueOrNull;
  return releaseOrder(
    shelf?.cards.values.where((c) => c.category == category) ??
        const <AnimeCard>[],
  );
});

final categoryResumeProvider = Provider.autoDispose.family((
  ref,
  MediaCategory category,
) {
  final cards = ref.watch(visibleShelfProvider).valueOrNull?.cards;
  final watching = ref.watch(continueWatchingProvider).valueOrNull ?? const [];
  return distinctSeries(
    watching.where((e) => cards?[e.animeId]?.category == category),
    (e) => e.animeId,
  );
});

final categoryHeroProvider = Provider.autoDispose.family(
  (ref, MediaCategory category) => _categoryHero(ref, category, phone: false),
);
final categoryPostersProvider = Provider.autoDispose.family(
  (ref, MediaCategory category) => _categoryHero(ref, category, phone: true),
);
List<AnimeCard> _categoryHero(
  Ref ref,
  MediaCategory category, {
  required bool phone,
}) {
  final cards = ref.watch(categoryCardsProvider(category));
  final taste = ref.watch(heroTasteProvider);
  if (taste == null) return const <AnimeCard>[];
  final watching = ref.watch(categoryResumeProvider(category));
  final eligible = cards.where((c) => !taste.disliked.contains(c.id));
  final byId = {for (final c in eligible) c.id: c};
  final ranked = seriesCards([
    for (final item in watching) ?byId[item.animeId],
    ...eligible.where((c) => taste.loved.contains(c.id)),
    ...eligible,
  ]);
  // Les fiches sans visuel restent accessibles même sur un petit serveur.
  bool preferred(AnimeCard c) => c.backdropImageUrl?.isNotEmpty == true;
  bool other(AnimeCard c) =>
      (phone ? c.logoImageUrl : c.coverImageUrl)?.isNotEmpty == true;
  final slides = ranked
      .where(preferred)
      .followedBy(ranked.where((c) => !preferred(c) && other(c)))
      .followedBy(ranked.where((c) => !preferred(c) && !other(c)))
      .take(5)
      .toList();
  // Ne pas ouvrir sur la même nouveauté que la grande carte B lorsqu’une
  // autre œuvre dispose d’un visuel de qualité équivalente.
  final ongoing = watching.map((e) => e.animeId).toSet();
  final first = cards.where((c) => !ongoing.contains(c.id)).firstOrNull;
  if (slides.length > 1 &&
      slides.first.id == first?.id &&
      preferred(slides.first) == preferred(slides[1]) &&
      (preferred(slides.first) || other(slides.first) == other(slides[1]))) {
    slides.add(slides.removeAt(0));
  }
  return slides;
}

/// Une seule requête Similar par référence, partagée avec la fiche. Les
/// résultats sont recoupés avec les bibliothèques visibles du compte actif.
final becauseWatchedProvider = Provider.autoDispose
    .family<HomeSection?, MediaCategory?>((ref, category) {
      final history =
          ref.watch(finishedReadingsProvider(false)).valueOrNull ?? const [];
      final shelf = ref.watch(shelfProvider).valueOrNull;
      final taste = ref.watch(heroTasteProvider);
      final watching = ref.watch(continueWatchingProvider);
      if (shelf == null ||
          taste == null ||
          (watching.isLoading && !watching.hasValue)) {
        return null;
      }
      bool matches(AnimeCard c) => category == null || c.category == category;
      final seen = <String>{for (final e in history) e.animeId};
      final completed =
          shelf.states.values
              .where((s) => s.status == WatchStatus.completed)
              .toList()
            ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      seen.addAll(completed.map((s) => s.animeId));
      final seed = seen
          .map((id) => shelf.cards[id])
          .whereType<AnimeCard>()
          .where((c) => matches(c) && !taste.disliked.contains(c.id))
          .firstOrNull;
      if (seed == null) return null;
      final excluded = {
        ...seen,
        ...taste.disliked,
        ...taste.loved,
        for (final item
            in watching.valueOrNull ?? const <ContinueWatchingItem>[])
          item.animeId,
        for (final state in shelf.states.values)
          if (state.status != WatchStatus.planToWatch) state.animeId,
      };
      final similar = ref.watch(relatedProvider(seed.id));
      final items = <AnimeCard>[];
      for (final result in similar.valueOrNull ?? const <AnimeCard>[]) {
        final card = shelf.cards[result.id];
        if (card != null && matches(card) && excluded.add(card.id)) {
          items.add(card);
        }
      }
      if (items.isEmpty && !similar.isLoading) {
        final genres = genreKeys(seed.genres);
        if (genres.isNotEmpty) {
          for (final card in shelf.cards.values) {
            if (matches(card) &&
                !excluded.contains(card.id) &&
                genreKeys(card.genres).any(genres.contains)) {
              items.add(card);
              if (items.length == discoveryLimit) break;
            }
          }
        }
      }
      if (items.isEmpty) return null;
      return HomeSection(
        key: '${category?.name ?? 'home'}_because',
        title: 'Parce que vous avez vu ${seed.displayTitle}',
        items: items,
      );
    });

HomeSection _forYou(Ref ref, {required bool phone}) {
  const empty = HomeSection(key: galleryDiscoveries, title: 'Pour toi');
  final visit = ref.watch(_visitProvider);
  final taste = ref.watch(heroTasteProvider);
  if (visit == null || taste == null) return empty;
  final sections = ref.watch(homeSectionsProvider).valueOrNull ?? const [];
  final watching = ref.watch(continueWatchingProvider).valueOrNull ?? const [];
  final known = {
    ...taste.loved.map(seriesKey),
    for (final item in watching) seriesKey(item.animeId),
  };
  final featured = ref.watch(
    phone ? visibleGalleryProvider : heroItemsProvider,
  );
  final excluded = {
    ...known,
    ...taste.disliked.map(seriesKey),
    for (final card in featured) seriesKey(card.id),
  };
  final favorites = ref.read(heroTasteProvider.notifier).genresFor(taste.loved);
  final related = {
    for (final card in sections.expand((s) => s.items))
      if (known.contains(seriesKey(card.id))) ...genreKeys(card.genres),
  };
  int score(AnimeCard card) => genreKeys(card.genres).fold(0, (value, genre) {
    if (favorites.contains(genre)) return value + 2;
    return related.contains(genre) ? value + 1 : value;
  });
  final suggestions = sections
      .where((s) => s.key == 'for_you')
      .expand((s) => s.items);
  final candidates = [
    ...suggestions,
    ...ref.watch(_availablePostersProvider),
  ].where((c) => excluded.add(seriesKey(c.id)));
  final ranked =
      [
        for (final (i, card) in candidates.indexed)
          (card: card, rank: i, score: score(card)),
      ]..sort(
        (a, b) => a.score == b.score
            ? a.rank.compareTo(b.rank)
            : b.score.compareTo(a.score),
      );
  final rotation = phone ? visit.mobileRail : visit.desktopRail;
  return HomeSection(
    key: empty.key,
    title: empty.title,
    items: rotation.select(
      [for (final entry in ranked) entry.card],
      discoveryLimit,
      all: true,
    ),
  );
}
