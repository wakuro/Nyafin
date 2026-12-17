import '../../domain/entities/anime.dart';
import '../../domain/entities/continue_watching.dart';
import '../../domain/entities/episode.dart';
import '../../domain/series.dart';

enum SuggestionKind { episode, rail, similar }

typedef PlaybackSuggestion = ({
  AnimeCard card,
  String episodeId,
  String label,
  SuggestionKind kind,
});

PlaybackSuggestion episodeSuggestion(Anime anime, Episode episode) {
  return (
    card: AnimeCard(
      id: anime.id,
      canonicalTitle: anime.canonicalTitle,
      titleFr: anime.titleFr,
      titleRomaji: anime.titleRomaji,
      kind: anime.kind,
      status: anime.status,
      coverImageUrl: anime.coverImageUrl,
    ),
    episodeId: episode.id,
    label: ContinueWatchingItem.formatLabel(
      episode.seasonNumber,
      episode.episodeNumber,
    ),
    kind: SuggestionKind.episode,
  );
}

/// Une grille peut être partielle. Ne jamais remplacer un numéro manquant
/// ou non diffusé par la première tuile disponible après lui.
Episode? immediateEpisode(Anime anime, Episode current) {
  final season = current.seasonNumber;
  final number = current.episodeNumber;
  if (isMovieKind(anime.kind) || season <= 0 || number <= 0) return null;
  final more = anime.episodes.any(
    (e) => e.seasonNumber == season && e.episodeNumber > number,
  );
  if (!more) {
    final count = anime.seasons
        .where((s) => s.seasonNumber == season)
        .firstOrNull
        ?.episodeCount;
    if (count != number) return null;
  }
  return airedEpisode(anime, more ? season : season + 1, more ? number + 1 : 1);
}

Episode? airedEpisode(Anime anime, int season, int number) {
  if (isMovieKind(anime.kind) || anime.status == 'not_yet_released') {
    return null;
  }
  return anime.episodes
      .where(
        (e) =>
            e.seasonNumber == season &&
            e.episodeNumber == number &&
            e.airDate?.isAfter(DateTime.now()) != true,
      )
      .firstOrNull;
}

/// L'épisode lu disparaît du rail à la première écriture de progression.
/// Conserver son ordre initial mais exiger que la cible soit toujours éligible.
ContinueWatchingItem? followingTitle(
  List<ContinueWatchingItem> initial,
  List<ContinueWatchingItem> live,
  String animeId,
  String episodeId,
) {
  final index = initial.indexWhere(
    (e) => e.animeId == animeId && e.episodeId == episodeId,
  );
  if (index < 0) return null;
  final eligible = {
    for (final item in live) (item.animeId, item.episodeId): item,
  };
  for (final item in initial.skip(index + 1)) {
    if (seriesKey(item.animeId) == seriesKey(animeId)) continue;
    final target = eligible[(item.animeId, item.episodeId)];
    if (target != null) return target;
  }
  return null;
}
