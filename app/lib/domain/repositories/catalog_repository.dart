import '../entities/anime.dart';

class HomeSection {
  const HomeSection({
    required this.key,
    required this.title,
    this.items = const [],
    this.episodeNumbers = const {},
    this.airedAt = const {},
  });

  final String key;
  final String title;
  final List<AnimeCard> items;

  /// Numéro diffusé, indépendant du total prévu et de la reprise du profil.
  final Map<String, int> episodeNumbers;
  final Map<String, DateTime> airedAt;

  /// Les œuvres éligibles au carrousel géant : celles qui ont un bandeau.
  /// On ne compense pas avec l'affiche ici — c'est le héros qui décide de
  /// son repli, la sélection reste honnête.
  List<AnimeCard> get withBanner =>
      items.where((c) => (c.bannerImageUrl ?? '').isNotEmpty).toList();
}
