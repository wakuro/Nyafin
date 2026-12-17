import 'entities/anime.dart';

// Jellyfin fournit un identifiant unique pour toutes les saisons.
String seriesKey(String id) => id;

/// L'ordre vient du contexte (pertinence, sortie, dernière reprise…).
List<T> distinctSeries<T>(Iterable<T> items, String Function(T) id) {
  final seen = <String>{};
  return items.where((item) => seen.add(seriesKey(id(item)))).toList();
}

List<AnimeCard> seriesCards(Iterable<AnimeCard> cards) =>
    distinctSeries(cards, (c) => c.id);
