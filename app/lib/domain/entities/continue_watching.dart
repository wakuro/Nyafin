import 'anime.dart';

class ContinueWatchingItem {
  const ContinueWatchingItem({
    required this.animeId,
    required this.episodeId,
    required this.animeTitle,
    required this.seasonNumber,
    required this.episodeNumber,
    required this.progressSeconds,
    required this.updatedAt,
    this.airedAt,
    this.episodeTitle,
    this.thumbnailUrl,
    this.bannerImageUrl,
    this.coverImageUrl,
    this.colorHex,
    this.durationSeconds,
  });

  final String animeId;
  final String episodeId;
  final String animeTitle;
  final int seasonNumber;
  final int episodeNumber;
  final int progressSeconds;
  final int? durationSeconds;
  final DateTime updatedAt;
  final DateTime? airedAt;
  final String? episodeTitle;
  final String? thumbnailUrl;
  final String? bannerImageUrl;
  final String? coverImageUrl;
  final String? colorHex;

  /// 0 quand la durée est inconnue : on préfère une barre vide à une barre
  /// fausse — un épisode « à 80 % » qui redémarre au début est la façon la
  /// plus rapide de perdre la confiance de l'utilisateur.
  double get progress {
    final total = durationSeconds ?? 0;
    if (total <= 0) return 0;
    return (progressSeconds / total).clamp(0.0, 1.0);
  }

  int? get remainingSeconds {
    final total = durationSeconds;
    if (total == null || total <= 0) return null;
    return (total - progressSeconds).clamp(0, total);
  }

  bool get isMovie => animeId == episodeId;
  String get label =>
      isMovie ? 'Film' : formatLabel(seasonNumber, episodeNumber);
  static String formatLabel(int seasonNumber, int episodeNumber) =>
      'S${seasonNumber.toString().padLeft(2, '0')}'
      ' · É${episodeNumber.toString().padLeft(2, '0')}';

  /// L'image d'une tuile « reprendre » est un 16:9 : vignette d'épisode si
  /// elle existe, sinon le bandeau de l'œuvre. Jamais l'affiche.
  String? get wideImageUrl => thumbnailUrl ?? bannerImageUrl;

  AnimeCard toCard() => AnimeCard(
    id: animeId,
    canonicalTitle: animeTitle,
    kind: isMovie ? 'movie' : 'tv',
    status: 'releasing',
    coverImageUrl: coverImageUrl,
    bannerImageUrl: bannerImageUrl,
    colorHex: colorHex,
  );
}
