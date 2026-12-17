import 'anime.dart';

/// Données du compte Jellyfin et statut de suivi du profil local.
class UserAnimeState {
  const UserAnimeState({
    required this.animeId,
    required this.status,
    required this.totalWatchTimeSeconds,
    required this.episodesWatched,
    required this.updatedAt,
    this.score,
    this.isFavorite = false,
    this.notes,
    this.startedAt,
    this.completedAt,
    this.isDeleted = false,
  });

  final String animeId;
  final WatchStatus status;

  /// Durée déduite des positions et des lectures connues du serveur.
  final int totalWatchTimeSeconds;
  final int episodesWatched;
  final int? score;
  final bool isFavorite;
  final String? notes;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final bool isDeleted;

  final DateTime updatedAt;

  UserAnimeState copyWith({
    WatchStatus? status,
    int? totalWatchTimeSeconds,
    int? episodesWatched,
    int? score,
    bool? isFavorite,
    String? notes,
    DateTime? startedAt,
    DateTime? completedAt,
    bool? isDeleted,
    DateTime? updatedAt,
  }) {
    return UserAnimeState(
      animeId: animeId,
      status: status ?? this.status,
      totalWatchTimeSeconds:
          totalWatchTimeSeconds ?? this.totalWatchTimeSeconds,
      episodesWatched: episodesWatched ?? this.episodesWatched,
      score: score ?? this.score,
      isFavorite: isFavorite ?? this.isFavorite,
      notes: notes ?? this.notes,
      startedAt: startedAt ?? this.startedAt,
      completedAt: completedAt ?? this.completedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

/// Progression fournie par Jellyfin pour un film ou un épisode.
class UserEpisodeProgress {
  const UserEpisodeProgress({
    required this.episodeId,
    required this.animeId,
    required this.updatedAt,
    this.progressSeconds = 0,
    this.durationSeconds,
    this.isCompleted = false,
    this.completedAt,
    this.isDeleted = false,
  });

  final String episodeId;
  final String animeId;

  /// Volontairement PAS monotone : rembobiner est un geste légitime.
  final int progressSeconds;
  final int? durationSeconds;

  /// Conservé jusqu'à la commande explicite « non vu ».
  final bool isCompleted;
  final DateTime? completedAt;

  final bool isDeleted;
  final DateTime updatedAt;

  UserEpisodeProgress copyWith({
    int? progressSeconds,
    int? durationSeconds,
    bool? isCompleted,
    DateTime? completedAt,
    bool? isDeleted,
    DateTime? updatedAt,
  }) {
    return UserEpisodeProgress(
      episodeId: episodeId,
      animeId: animeId,
      progressSeconds: progressSeconds ?? this.progressSeconds,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      isCompleted: isCompleted ?? this.isCompleted,
      completedAt: completedAt ?? this.completedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
