import 'entities/anime.dart';

enum SearchKind { all, series, movies }

// L’ordre des catégories est aussi celui des résultats. Le serveur connaît
// d’autres titres (anglais, japonais…) que les deux qu’il renvoie.
enum _Rank { exact, prefix, contains, typo, server }

final _accents = <String, String>{
  for (final group in [
    'aàáâäãåā',
    'cçćč',
    'eéèêëē',
    'iìíîïī',
    'nñń',
    'oòóôöõøō',
    'sšś',
    'uùúûüū',
    'yýÿ',
    'zžź',
  ])
    for (final letter in group.substring(1).split('')) letter: group[0],
  'œ': 'oe',
  'æ': 'ae',
  'ß': 'ss',
};
final _accented = RegExp('[${_accents.keys.join()}]');
final _combining = RegExp(r'[\u0300-\u036f]');
final _separator = RegExp(r'[^\p{L}\p{N}\p{M}]+', unicode: true);

String _normalize(String value) => value
    .toLowerCase()
    .replaceAll(_combining, '')
    .replaceAllMapped(_accented, (m) => _accents[m[0]]!)
    .replaceAll(_separator, ' ')
    .trim();

// Une insertion, suppression, substitution ou inversion adjacente. Le coût
// reste linéaire même pour un titre long collé dans le champ.
bool _oneEdit(String a, String b) {
  if ((a.length - b.length).abs() > 1) return false;
  if (a.length > b.length) return _oneEdit(b, a);
  var i = 0;
  while (i < a.length && a[i] == b[i]) {
    i++;
  }
  if (i == a.length) return true;
  if (a.length < b.length) return a.substring(i) == b.substring(i + 1);
  return a.substring(i + 1) == b.substring(i + 1) ||
      (i + 1 < a.length &&
          a[i] == b[i + 1] &&
          a[i + 1] == b[i] &&
          a.substring(i + 2) == b.substring(i + 2));
}

class _Title {
  _Title(String text) : words = _normalize(text);

  final String words;
  late final compact = words.replaceAll(' ', '');
  late final tokens = words.split(' ');
}

/// Limité à la session. La clé inclut le texte pour tenir compte des
/// corrections sans attendre la prochaine préparation en arrière-plan.
class TitleIndex {
  final _titles = <String, _Title>{};

  _Title _lookup(String text) {
    final known = _titles[text];
    if (known != null) return known;
    if (_titles.length >= 32768) _titles.remove(_titles.keys.first);
    return _titles[text] = _Title(text);
  }

  void prepare(Iterable<AnimeCard> cards) {
    for (final card in cards) {
      for (final title in [
        card.titleFr,
        card.canonicalTitle,
        card.titleRomaji,
        card.titleEnglish,
        card.titleNative,
      ].nonNulls) {
        _lookup(title)
          ..compact
          ..tokens;
      }
    }
  }
}

class TitleSearch {
  static String sortKey(String title) => _normalize(title);
  TitleSearch(String query) : _term = _normalize(query).replaceAll(' ', '');

  final String _term;

  bool closeTitle(String value) {
    final other = _normalize(value).replaceAll(' ', '');
    if (_term == other) return true;
    // Un chiffre ajouté ou changé peut désigner une suite ou un film.
    final digits = RegExp(r'[^0-9]');
    return _term.length >= 4 &&
        _oneEdit(_term, other) &&
        _term.replaceAll(digits, '') == other.replaceAll(digits, '');
  }

  static List<String> words(String query) =>
      _normalize(query).split(' ').where((s) => s.length >= 3).toSet().toList();

  _Rank _rank(_Title title) {
    final compact = title.compact;
    if (_term.isEmpty) return _Rank.server;
    if (compact == _term) return _Rank.exact;
    if (compact.startsWith(_term)) return _Rank.prefix;
    if (compact.contains(_term)) return _Rank.contains;
    if (_term.length >= 4 &&
        (_oneEdit(_term, compact) ||
            title.tokens.length > 1 && _matchesWord(title.tokens))) {
      return _Rank.typo;
    }
    return _Rank.server;
  }

  bool _matchesWord(List<String> words) {
    for (final word in words) {
      if (_oneEdit(_term, word)) return true;
    }
    return false;
  }

  bool matches(AnimeCard card) => [
    card.titleFr,
    card.canonicalTitle,
    card.titleRomaji,
    card.titleEnglish,
    card.titleNative,
  ].nonNulls.any((title) => _rank(_Title(title)) != _Rank.server);

  List<SearchHit> results(
    Map<String, AnimeCard> cache,
    SearchKind kind, {
    Set<String> catalogMatches = const {},
    TitleIndex? index,
  }) {
    final normalize = index?._lookup ?? _Title.new;
    final buckets = [for (final _ in _Rank.values) <SearchHit>[]];
    void add(AnimeCard card) {
      final movie = card.isMovie;
      if (kind != SearchKind.all && movie != (kind == SearchKind.movies)) {
        return;
      }
      final id = card.id;
      final title = card.displayTitle;
      final primary = normalize(title);
      var rank = _rank(primary);
      String? alias;
      var aliasRank = _Rank.server;
      for (final other in {
        card.titleRomaji,
        card.canonicalTitle,
        card.titleEnglish,
        card.titleNative,
      }.nonNulls) {
        if (other == title) continue;
        final words = normalize(other);
        if (words.words.isEmpty || words.words == primary.words) continue;
        final score = _rank(words);
        if (alias == null || score.index < aliasRank.index) {
          alias = other;
          aliasRank = score;
        }
      }
      if (aliasRank.index < rank.index) rank = aliasRank;
      // L’index du serveur connaît aussi des alias absents des vignettes.
      if (rank == _Rank.server && !catalogMatches.contains(id)) {
        return;
      }
      buckets[rank.index].add(
        SearchHit(
          animeId: id,
          kind: card.kind,
          title: title,
          titleRomaji: alias,
          status: card.status,
          year: card.seasonYear,
          coverImageUrl: card.coverImageUrl,
          bannerImageUrl: card.bannerImageUrl,
          logoImageUrl: card.logoImageUrl,
          colorHex: card.colorHex,
          averageScore: card.averageScore,
        ),
      );
    }

    bool matchesTitle(String? text) =>
        text != null && _rank(normalize(text)) != _Rank.server;

    // Le chemin fréquent ne construit ni ensemble d'alias ni SearchHit
    // pour les fiches sans rapport avec la saisie.
    for (final card in cache.values) {
      if (catalogMatches.contains(card.id) ||
          matchesTitle(card.canonicalTitle) ||
          matchesTitle(card.titleFr) ||
          matchesTitle(card.titleRomaji) ||
          matchesTitle(card.titleEnglish) ||
          matchesTitle(card.titleNative)) {
        add(card);
      }
    }
    return buckets.expand((bucket) => bucket).take(24).toList();
  }
}
