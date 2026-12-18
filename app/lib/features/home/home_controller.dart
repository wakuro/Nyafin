import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/di/providers.dart';
import '../../core/result.dart';
import '../../data/jellyfin_catalog.dart';
import '../../domain/entities/anime.dart';
import '../../domain/series.dart';
import '../../domain/entities/continue_watching.dart';
import '../../domain/repositories/catalog_repository.dart';
import '../catalog/catalog_controller.dart';
import '../profile/profile_history.dart';

part 'home_recommendations.dart';

final homeRefreshProvider = FutureProvider<void>((ref) async {
  await ref.watch(shelfProvider.future);
});
final homeSectionsProvider = Provider(
  (ref) => ref.watch(visibleShelfProvider).whenData((s) => s.sections),
);
final viewingProvider = Provider(
  (ref) => ref.watch(visibleShelfProvider).whenData((s) => s.viewing),
);
final continueWatchingProvider = FutureProvider<List<ContinueWatchingItem>>((
  ref,
) {
  ref.watch(activityProvider);
  return ref.watch(catalogRepositoryProvider).resume();
});
final nextEpisodesProvider = FutureProvider<List<ContinueWatchingItem>>((ref) {
  ref.watch(activityProvider);
  return ref.watch(catalogRepositoryProvider).resume(next: true);
});
final markEpisodeWatchedProvider = Provider((ref) {
  final repo = ref.watch(catalogRepositoryProvider);
  return (ContinueWatchingItem item) =>
      repo.mark([item.episodeId], true, parentId: item.animeId);
});
typedef HeroTaste = ({Set<String> loved, Set<String> disliked});

/// Les identifiants sont propres au couple serveur/compte. Une sauvegarde
/// dans l'éditeur prévaut sur une lecture réseau commencée avant celle-ci.
final heroTasteProvider =
    StateNotifierProvider<HeroTasteController, HeroTaste?>((ref) {
      return HeroTasteController(
        ref.watch(profileKeyProvider),
        ref.watch(catalogRepositoryProvider),
      );
    });

class HeroTasteController extends StateNotifier<HeroTaste?> {
  HeroTasteController(String? account, this._catalog, {this.local = false})
    : _key = account == null
          ? null
          : '${local ? 'local' : 'hero'}.taste.$account',
      super(
        account == null ? (loved: <String>{}, disliked: <String>{}) : null,
      ) {
    if (_key != null) _load();
  }

  final String? _key;
  final bool local;
  final JellyfinCatalog _catalog;
  SharedPreferences? _cachedPreferences;
  Map<String, AnimeCard> _references = const {};
  Set<String> genresFor(Set<String> ids) => {
    for (final id in ids) ...genreKeys(_references[id]?.genres ?? const []),
  };
  bool _saved = false;
  Future<Result<TasteSelection, AppFailure>>? _pending;
  TasteSelection? _selection;
  DateTime? _received;

  // Ne jamais initialiser un formulaire remplaçant les deux listes avec les
  // seuls identifiants locaux (qui ne contiennent ni titre ni illustration).
  TasteSelection? get recentSelection =>
      _received != null &&
          DateTime.now().difference(_received!) < const Duration(minutes: 1)
      ? _selection
      : null;

  Future<Result<TasteSelection, AppFailure>> loadSelection() =>
      _pending ??= _catalog.getTaste().whenComplete(() => _pending = null);

  Future<void> preload() async {
    if (recentSelection != null) return;
    final previous = _selection;
    final taste = (await loadSelection()).valueOrNull;
    if (mounted && identical(previous, _selection) && taste != null) {
      await updateTaste(taste);
    }
  }

  Future<void> _load() async {
    final cached = await _preferences();
    if (!mounted || _saved) return;
    _cachedPreferences = cached;
    final ids = cached?.getStringList(_key!) ?? const <String>[];
    state = (
      loved: {
        for (final id in ids)
          if (id.startsWith('+')) id.substring(1),
      },
      disliked: {
        for (final id in ids)
          if (id.startsWith('-')) id.substring(1),
      },
    );
    if (local && state!.loved.every(_references.containsKey)) {
      return;
    }
    final result = await loadSelection();
    final taste = result.valueOrNull;
    // Un profil modifié sur un autre appareil remplace le cache, sauf si
    // l'utilisateur a enregistré ses goûts depuis le début de la requête.
    if (mounted && !_saved && taste != null) {
      await updateTaste(taste);
    }
  }

  Future<SharedPreferences?> _preferences() async {
    try {
      return await SharedPreferences.getInstance();
    } on Exception {
      return null;
    }
  }

  Future<void> updateTaste(TasteSelection selection) async {
    _references = {for (final c in selection.loved) c.id: c};
    _saved = true;
    _selection = selection;
    _received = DateTime.now();
    final next = (
      loved: selection.loved.map((c) => c.id).toSet(),
      disliked: selection.disliked.map((c) => c.id).toSet(),
    );
    state = next;
    if (_key == null || local) return;
    final prefs = await _preferences();
    if (!mounted || state != next) return;
    try {
      await prefs?.setStringList(_key, [
        for (final id in next.loved) '+$id',
        for (final id in next.disliked) '-$id',
      ]);
    } on Exception {
      // Le profil reste utilisable en mémoire si le disque est indisponible.
    }
  }
}

final heroItemsProvider = Provider.autoDispose<List<AnimeCard>>((ref) {
  final visit = ref.watch(_visitProvider);
  if (visit == null) return const [];
  return visit.banners.select(_heroItems(ref, posters: false), galleryLimit);
});
final galleryItemsProvider = Provider.autoDispose<List<AnimeCard>>(
  (ref) => _heroItems(ref, posters: true),
);

const galleryLimit = 6;
const galleryDiscoveries = 'gallery_discoveries';

final galleryFailuresProvider = StateProvider.autoDispose<Set<String>>((ref) {
  ref.listen(homeRefreshProvider, (_, next) {
    if (next is AsyncData<void>) ref.invalidateSelf();
  });
  return const {};
});

final _availablePostersProvider = Provider.autoDispose<List<AnimeCard>>((ref) {
  final candidates = ref.watch(galleryItemsProvider);
  final failed = ref.watch(galleryFailuresProvider);
  return candidates.where((card) {
    final url = card.coverImageUrl;
    return url != null && url.isNotEmpty && !failed.contains(url);
  }).toList();
});

/// Partagée avec « Voir tout » : une remplaçante ne doit pas aussi apparaître
/// dans la sélection locale sous le carrousel.
final visibleGalleryProvider = Provider.autoDispose<List<AnimeCard>>((ref) {
  final visit = ref.watch(_visitProvider);
  if (visit == null) return const [];
  return visit.posters.select(
    ref.watch(_availablePostersProvider),
    galleryLimit,
  );
});

/// Compléter la galerie avec les autres titres du compte actif.
final forYouProvider = Provider.autoDispose<HomeSection>(
  (ref) => _forYou(ref, phone: true),
);
final desktopForYouProvider = Provider.autoDispose<HomeSection>(
  (ref) => _forYou(ref, phone: false),
);

List<AnimeCard> _heroItems(Ref ref, {required bool posters}) {
  final sections = ref.watch(homeSectionsProvider).valueOrNull ?? const [];
  if (sections.isEmpty) return const <AnimeCard>[];
  final taste = ref.watch(heroTasteProvider);
  // Attendre uniquement les exclusions locales avant la première image.
  if (taste == null) return const [];
  final watching = ref.watch(continueWatchingProvider).valueOrNull ?? const [];
  return rankHeroItems(
    sections,
    posters: posters,
    loved: taste.loved,
    preferredGenres: ref
        .read(heroTasteProvider.notifier)
        .genresFor(taste.loved),
    disliked: taste.disliked,
    watching: {for (final item in watching) item.animeId},
    includeReserves: true,
  );
}

/// L'affinité fait gagner jusqu'à quatre places dans chaque groupe. La
/// rotation peut ensuite piocher au-delà des tendances déjà présentées.
List<AnimeCard> rankHeroItems(
  List<HomeSection> sections, {
  bool posters = false,
  bool includeReserves = false,
  Set<String> preferredGenres = const {},
  required Set<String> loved,
  required Set<String> disliked,
  required Set<String> watching,
}) {
  final top = sections
      .where((s) => s.key == 'top_month')
      .expand((s) => s.items);
  final suggestions = sections
      .where((s) => s.key == 'for_you')
      .expand((s) => s.items);
  final known = loved.map(seriesKey).toSet();
  final ongoing = watching.map(seriesKey).toSet();
  final preferred = {
    ...preferredGenres,
    for (final card in sections.expand((s) => s.items))
      if (known.contains(seriesKey(card.id)) ||
          ongoing.contains(seriesKey(card.id)))
        ...genreKeys(card.genres),
  };
  final affinity = {
    for (final (rank, card) in suggestions.indexed)
      seriesKey(card.id): (4 - rank * .25).clamp(1.0, 4.0),
  };
  double boost(AnimeCard card) => known.contains(seriesKey(card.id))
      ? 4
      : ongoing.contains(seriesKey(card.id))
      ? 3
      : affinity[seriesKey(card.id)] ??
            (preferred.isEmpty
                ? 0
                : genreKeys(card.genres)
                          .intersection(preferred)
                          .length
                          .clamp(0, 3) *
                      1.25);
  Iterable<AnimeCard> rank(Iterable<AnimeCard> cards) {
    final ranked =
        [
          for (final (i, card) in cards.indexed)
            (card: card, rank: i, position: i - boost(card)),
        ]..sort((a, b) {
          final order = a.position.compareTo(b.position);
          return order != 0 ? order : a.rank.compareTo(b.rank);
        });
    return ranked.map((entry) => entry.card);
  }

  final ordered = [
    ...rank(top),
    ...rank(suggestions),
    ...rank(
      sections
          .where((s) => s.key != 'top_month' && s.key != 'for_you')
          .expand((s) => s.items),
    ),
  ];
  final seen = disliked.map(seriesKey).toSet();
  if (posters) {
    // Garder les remplaçantes après les six premières : une source peut
    // disparaître ou une affiche échouer au décodage sur l’appareil.
    return ordered
        .where(
          (card) =>
              card.displayTitle.trim().isNotEmpty &&
              card.coverImageUrl?.trim().isNotEmpty == true &&
              seen.add(seriesKey(card.id)),
        )
        .toList();
  }
  final eligible = ordered
      .where(
        (card) =>
            card.bannerImageUrl?.trim().isNotEmpty == true &&
            card.displayTitle.trim().isNotEmpty,
      )
      .where((card) => seen.add(seriesKey(card.id)))
      .toList();
  final banners = [
    ...eligible.where((c) => c.bannerUhd == true),
    ...eligible.where((c) => c.bannerUhd != true),
  ];
  return includeReserves ? banners : banners.take(galleryLimit).toList();
}
