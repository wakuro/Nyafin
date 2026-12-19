import 'episode.dart';

/// Les genres du serveur peuvent être en anglais ou déjà traduits.
String genreLabel(String value) => switch (value.trim().toLowerCase()) {
  'adventure' => 'Aventure',
  'comedy' => 'Comédie',
  'drama' => 'Drame',
  'fantasy' => 'Fantastique',
  'horror' => 'Horreur',
  'music' => 'Musique',
  'mystery' => 'Mystère',
  'psychological' => 'Psychologique',
  'sci-fi' => 'Science-fiction',
  'slice of life' => 'Tranche de vie',
  'sports' => 'Sport',
  'supernatural' => 'Surnaturel',
  _ => value.trim(),
};

Set<String> genreKeys(List<String> genres) => genres
    .map((g) => genreLabel(g).toLowerCase())
    .where((g) => g.isNotEmpty && g != 'animation')
    .toSet();

/// Les versions antérieures de l’éditeur acceptaient des notes sur cent.
double? scoreOnTen(double? value) {
  if (value == null || !value.isFinite || value < 0 || value > 100) return null;
  return value > 10 ? value / 10 : value;
}

String? ratingLabel(double? value) {
  final score = scoreOnTen(value);
  return score == null || score == 0 ? null : score.toStringAsFixed(1);
}

enum WatchStatus { watching, planToWatch, completed, dropped, onHold }

enum MediaCategory {
  anime('Animés'),
  series('Séries'),
  movies('Films');

  const MediaCategory(this.label);
  final String label;

  static MediaCategory? fromKey(String? key) =>
      values.where((category) => category.name == key).firstOrNull;
}

WatchStatus watchStatusFromWire(String value) => switch (value) {
  'watching' => WatchStatus.watching,
  'plan_to_watch' => WatchStatus.planToWatch,
  'completed' => WatchStatus.completed,
  'dropped' => WatchStatus.dropped,
  'on_hold' => WatchStatus.onHold,
  _ => WatchStatus.planToWatch,
};

String watchStatusToWire(WatchStatus status) => switch (status) {
  WatchStatus.watching => 'watching',
  WatchStatus.planToWatch => 'plan_to_watch',
  WatchStatus.completed => 'completed',
  WatchStatus.dropped => 'dropped',
  WatchStatus.onHold => 'on_hold',
};

/// Vignette légère pour les grilles (home, recherche).
class AnimeCard {
  const AnimeCard({
    required this.id,
    required this.canonicalTitle,
    required this.kind,
    required this.status,
    this.titleRomaji,
    this.titleEnglish,
    this.titleNative,
    this.titleFr,
    this.coverImageUrl,
    this.bannerImageUrl,
    this.bannerIsThumbnail = false,
    this.bannerUhd,
    this.durationMinutes,
    this.logoImageUrl,
    this.colorHex,
    this.seasonYear,
    this.premiereDate,
    this.addedAt,
    this.averageScore,
    this.synopsis,
    this.genres = const [],
    this.episodeCount,
    this.isAnime = false,
  });

  final String id;
  final String canonicalTitle;
  final String? titleRomaji;
  final String? titleEnglish;
  final String? titleNative;
  final String? titleFr;

  /// Affiche 2:3 — grilles et rails.
  final String? coverImageUrl;

  /// La résolution est inconnue sur les anciennes API et les vignettes simples.
  final String? bannerImageUrl;
  // Les vignettes « Thumb » peuvent déjà porter un titre incrusté.
  final bool bannerIsThumbnail;
  String? get backdropImageUrl => bannerIsThumbnail ? null : bannerImageUrl;
  final bool? bannerUhd;
  final int? durationMinutes;

  final String? logoImageUrl;
  final String? colorHex;
  final String kind;
  final String status;
  final int? seasonYear;
  final DateTime? premiereDate;
  final DateTime? addedAt;
  final double? averageScore;

  /// Fournis par l’accueil enrichi ou une fiche déjà ouverte.
  final String? synopsis;
  final List<String> genres;
  final int? episodeCount;

  bool get isMovie => isMovieKind(kind);
  final bool isAnime;
  MediaCategory get category => isAnime
      ? MediaCategory.anime
      : isMovie
      ? MediaCategory.movies
      : MediaCategory.series;

  String get displayTitle {
    final fr = titleFr;
    if (fr != null && fr.isNotEmpty) return fr;
    if (titleRomaji != null && _containsCjk(titleRomaji!)) {
      return canonicalTitle;
    }
    return titleRomaji ?? canonicalTitle;
  }

  static bool _containsCjk(String s) => s.runes.any(
    (c) => (0x3040 <= c && c <= 0x30FF) || (0x4E00 <= c && c <= 0x9FFF),
  );
}

bool isMovieKind(String kind) =>
    const {'movie', 'film'}.contains(kind.toLowerCase());

/// Les œuvres qui servent de repère aux recommandations.
///
/// [disliked] peut rester vide : le rejet est facultatif, et les seuls
/// « j'aime » suffisent à orienter les suggestions. Exiger cinq titres
/// détestés pour ouvrir un compte transformerait une mise en route en corvée.
class TasteSelection {
  const TasteSelection({this.loved = const [], this.disliked = const []});

  final List<AnimeCard> loved;
  final List<AnimeCard> disliked;

  bool get isEmpty => loved.isEmpty && disliked.isEmpty;
}

/// Une saison telle que le serveur la nomme déjà.
///
/// Un OAV n'est pas une œuvre à part : c'est une saison de l'œuvre à
/// laquelle il se rattache, avec pour titre « OAV » plutôt qu'un numéro —
/// c'est [title] qui porte cette nuance, [seasonNumber] ne sert qu'au tri et
/// au filtrage des épisodes.
class AnimeSeasonInfo {
  const AnimeSeasonInfo({
    required this.seasonNumber,
    this.title,
    this.episodeCount,
  });

  final int seasonNumber;
  final String? title;
  final int? episodeCount;

  String get displayTitle => title ?? 'Saison $seasonNumber';
}

/// Une fiche identifiée par son identifiant Jellyfin.
class SearchHit {
  const SearchHit({
    required this.title,
    required this.animeId,
    this.titleRomaji,
    this.year,
    this.coverImageUrl,
    this.bannerImageUrl,
    this.logoImageUrl,
    this.colorHex,
    this.kind = 'tv',
    this.status,
    this.averageScore,
  });

  final String title;
  final String animeId;
  final String? titleRomaji;
  final int? year;
  final String? coverImageUrl;
  final String? bannerImageUrl;
  final String? logoImageUrl;
  final String? colorHex;
  final String kind;
  final String? status;
  final double? averageScore;

  AnimeCard toCard() => AnimeCard(
    id: animeId,
    canonicalTitle: title,
    kind: kind,
    status: status ?? 'releasing',
    titleRomaji: titleRomaji,
    coverImageUrl: coverImageUrl,
    bannerImageUrl: bannerImageUrl,
    logoImageUrl: logoImageUrl,
    colorHex: colorHex,
    seasonYear: year,
    averageScore: averageScore,
  );
}

class Credit {
  const Credit({
    required this.name,
    this.role,
    this.imageUrl,
    this.voice = false,
  });

  final String name;
  final String? role;
  final String? imageUrl;
  final bool voice;
}

class Anime {
  const Anime({
    required this.id,
    required this.canonicalTitle,
    required this.kind,
    required this.status,
    required this.episodes,
    this.titleRomaji,
    this.titleEnglish,
    this.titleNative,
    this.titleFr,
    this.synopsis,
    this.coverImageUrl,
    this.bannerImageUrl,
    this.bannerUhd,
    this.logoImageUrl,
    this.colorHex,
    this.seasonYear,
    this.seasonName,
    this.averageScore,
    this.externalPopularity,
    this.voteCount,
    this.tagline,
    this.homepage,
    this.inProduction,
    this.originalLanguage,
    this.originCountry = const [],
    this.languages = const [],
    this.numberOfEpisodes,
    this.numberOfSeasons,
    this.episodeRunTime = const [],
    this.lastAirDate,
    this.nextAiringAt,
    this.networks = const [],
    this.createdBy = const [],
    this.cast = const [],
    this.directors = const [],
    this.hasLocalTrailer = false,
    this.remoteTrailers = const [],
    this.isAnime = false,
    this.studios = const [],
    this.genres = const [],
    this.seasons = const [],
  });

  final String id;
  final String canonicalTitle;
  final String? titleRomaji;
  final String? titleEnglish;
  final String? titleNative;
  final String? titleFr;
  final String? synopsis;
  final String? coverImageUrl;
  final String? bannerImageUrl;
  final bool? bannerUhd;
  final String? logoImageUrl;
  final String? colorHex;
  final String kind;
  final String status;
  final int? seasonYear;
  final String? seasonName;
  final double? averageScore;
  final int? externalPopularity;
  final int? voteCount;
  final String? tagline;
  final String? homepage;
  final bool? inProduction;
  final String? originalLanguage;
  final List<String> originCountry;
  final List<String> languages;
  final int? numberOfEpisodes;
  final int? numberOfSeasons;
  final List<int> episodeRunTime;
  final DateTime? lastAirDate;
  final DateTime? nextAiringAt;
  final List<String> networks;
  final List<String> createdBy;
  final List<Credit> cast;
  final List<Credit> directors;
  final bool hasLocalTrailer;
  final List<Uri> remoteTrailers;
  final bool isAnime;
  final List<String> studios;
  final List<String> genres;
  final List<AnimeSeasonInfo> seasons;
  final List<Episode> episodes;
}
