class Episode {
  const Episode({
    required this.id,
    required this.seasonNumber,
    required this.episodeNumber,
    this.title,
    this.titleFr,
    this.thumbnailUrl,
    this.durationSeconds,
    this.sourceCount = 0,
    this.progressSeconds,
    this.isCompleted = false,
    this.airDate,
    this.synopsis,
    this.overview,
    this.overviewFr,
    this.stillImageUrl,
    this.communityRating,
  });

  final String id;
  final int seasonNumber;
  final int episodeNumber;
  final String? title;
  final String? titleFr;
  final String? thumbnailUrl;
  final int? durationSeconds;

  final DateTime? airDate;
  final String? synopsis;
  final String? overview;
  final String? overviewFr;
  String? get frenchSummary => overviewFr ?? overview ?? synopsis;
  final String? stillImageUrl;
  final double? communityRating;

  /// Nombre de versions disponibles sur le serveur.
  final int sourceCount;
  final int? progressSeconds;
  final bool isCompleted;
}
