import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/providers.dart';
import '../../core/result.dart';
import '../../domain/entities/anime.dart';
import '../../domain/entities/episode.dart';
import '../../domain/entities/user_anime_state.dart';
import '../../domain/repositories/sync_repository.dart';

final animeDetailProvider = FutureProvider.autoDispose.family<Anime, String>((
  ref,
  id,
) {
  ref.watch(revisionProvider);
  return ref.watch(catalogRepositoryProvider).detail(id);
});
final cachedCardProvider = Provider.autoDispose.family(
  (ref, String id) => ref.watch(shelfProvider).whenData((s) => s.cards[id]),
);
final relatedProvider = FutureProvider.autoDispose.family(
  (ref, String id) => ref.watch(catalogRepositoryProvider).related(id),
);
final filmVersionsProvider = Provider.autoDispose.family(
  (ref, (Anime, Episode) key) =>
      AsyncData(ref.watch(catalogRepositoryProvider).versions(key.$1.id)),
);
final animeStateProvider = Provider.autoDispose.family(
  (ref, String id) => ref.watch(shelfProvider).whenData((s) => s.states[id]),
);
final animeEpisodeProgressProvider = Provider.autoDispose.family(
  (ref, String id) => ref
      .watch(animeDetailProvider(id))
      .whenData(
        (detail) => {
          for (final e in detail.episodes)
            e.id: UserEpisodeProgress(
              episodeId: e.id,
              animeId: id,
              updatedAt: DateTime.now(),
              isCompleted: e.isCompleted,
              progressSeconds: e.progressSeconds ?? 0,
              durationSeconds: e.durationSeconds,
            ),
        },
      ),
);

typedef LibraryWrite = Future<Result<LibraryChange, AppFailure>>;

UserAnimeState _newEntry(String animeId, DateTime now) => UserAnimeState(
  animeId: animeId,
  status: WatchStatus.planToWatch,
  totalWatchTimeSeconds: 0,
  episodesWatched: 0,
  updatedAt: now,
);

// Ne jamais déduire qu'un titre est absent d'un flux encore en chargement.
final addToLibraryProvider = Provider<LibraryWrite Function(String)>((ref) {
  final repo = ref.watch(catalogRepositoryProvider);
  return (id) => repo.editAnimeState(
    id,
    (current) => current == null ? _newEntry(id, DateTime.now().toUtc()) : null,
    undoableAddition: true,
  );
});

final setWatchStatusProvider =
    Provider<LibraryWrite Function(String, WatchStatus)>((ref) {
      final repo = ref.watch(catalogRepositoryProvider);
      return (id, status) => repo.editAnimeState(id, (current) {
        final now = DateTime.now().toUtc();
        return (current ?? _newEntry(id, now)).copyWith(
          status: status,
          startedAt:
              current?.startedAt ??
              (status == WatchStatus.watching ? now : null),
          completedAt: status == WatchStatus.completed
              ? now
              : current?.completedAt,
          updatedAt: now,
        );
      });
    });

final toggleFavoriteProvider = Provider<LibraryWrite Function(String)>((ref) {
  final repo = ref.watch(catalogRepositoryProvider);
  return (id) => repo.editAnimeState(id, (current) {
    final now = DateTime.now().toUtc();
    return (current ?? _newEntry(id, now)).copyWith(
      isFavorite: !(current?.isFavorite ?? false),
      updatedAt: now,
    );
  });
});
