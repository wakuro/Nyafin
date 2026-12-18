import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/providers.dart';
import '../../core/result.dart';
import '../../domain/entities/anime.dart';
import '../../domain/entities/user_anime_state.dart';
import '../../domain/repositories/sync_repository.dart';

final _recentDetails = Provider.autoDispose((ref) => <KeepAliveLink>{});

final animeDetailProvider = FutureProvider.autoDispose.family<Anime, String>((
  ref,
  id,
) async {
  ref.watch(detailRevisionProvider(id));
  final recent = ref.watch(_recentDetails);
  final link = ref.keepAlive();
  recent.add(link);
  void release() {
    if (recent.remove(link)) link.close();
  }

  if (recent.length > 16) {
    final oldest = recent.first;
    recent.remove(oldest);
    oldest.close();
  }
  final expiry = Timer(const Duration(minutes: 2), release);
  ref.onDispose(() {
    expiry.cancel();
    recent.remove(link);
  });
  try {
    return await ref.watch(catalogRepositoryProvider).detail(id);
  } catch (_) {
    release();
    rethrow;
  }
});
final cachedCardProvider = Provider.autoDispose.family(
  (ref, String id) =>
      ref.watch(visibleShelfProvider).whenData((s) => s.cards[id]),
);
final relatedProvider = FutureProvider.autoDispose.family(
  (ref, String id) => ref.watch(catalogRepositoryProvider).related(id),
);
final animeStateProvider = Provider.autoDispose.family(
  (ref, String id) =>
      ref.watch(visibleShelfProvider).whenData((s) => s.states[id]),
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

final setWatchStatusProvider = Provider((ref) {
  final repo = ref.watch(catalogRepositoryProvider);
  return (
    String id,
    WatchStatus status, {
    bool resetConfirmed = false,
  }) => repo.editAnimeState(id, (current) {
    final now = DateTime.now().toUtc();
    return (current ?? _newEntry(id, now)).copyWith(
      status: status,
      startedAt:
          current?.startedAt ?? (status == WatchStatus.watching ? now : null),
      completedAt: status == WatchStatus.completed ? now : current?.completedAt,
      updatedAt: now,
    );
  }, resetConfirmed: resetConfirmed);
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
