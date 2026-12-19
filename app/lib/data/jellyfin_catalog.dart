import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/result.dart';
import '../domain/entities/anime.dart';
import '../domain/entities/continue_watching.dart';
import '../domain/entities/episode.dart';

import '../domain/entities/user_anime_state.dart';
import '../domain/repositories/catalog_repository.dart';
import '../domain/repositories/sync_repository.dart';
import '../jellyfin.dart';
import '../media.dart';
import '../playback.dart';

typedef Shelf = ({
  Map<String, AnimeCard> cards,
  Map<String, UserAnimeState> states,
  List<HomeSection> sections,
  Map<String, Viewing> viewing,
});

class Viewing {
  Viewing(this.seen, this.percent);
  final int seen;
  final double? percent;
  double? fraction(AnimeCard card) =>
      percent == null || percent == 0 ? null : (percent! / 100).clamp(0, 1);
  String? label(AnimeCard card) => card.isMovie || seen == 0
      ? null
      : '$seen / ${card.episodeCount ?? '?'} épisodes';
}

Future<Result<T, AppFailure>> _result<T>(Future<T> Function() task) async {
  try {
    return Ok(await task());
  } catch (e) {
    return Err(AppFailure.network(problem(e)));
  }
}

class JellyfinCatalog {
  JellyfinCatalog(this.api, this.profileKey, this.refresh, {this.onChanged});
  final Jellyfin api;
  final String profileKey;
  final void Function() refresh;
  final void Function(String id, bool playback)? onChanged;
  void changed(String id, {bool playback = true}) {
    _inFlight.remove(id);
    if (onChanged == null) {
      refresh();
    } else {
      onChanged!(id, playback);
    }
  }

  // Ne partager que les lectures simultanées : la reprise du lecteur est
  // toujours demandée directement à Jellyfin par Playback.prepare.
  final _inFlight = <String, Future<Json>>{};
  Future<Json> _item(String id) {
    final pending = _inFlight[id];
    if (pending != null) return pending;
    late final Future<Json> request;
    request = api.get('Items/$id').then((v) => v as Json).whenComplete(() {
      if (identical(request, _inFlight[id])) _inFlight.remove(id);
    });
    return _inFlight[id] = request;
  }

  static const fields =
      'Overview,Genres,OriginalTitle,RecursiveItemCount,DateCreated,Tags,ProductionLocations,ProviderIds';
  final _states = <String, UserAnimeState>{};
  final _series = <String>{};
  final _animeIds = <String>{};

  // Laisser finir les requêtes déjà parties, puis céder la bande passante à
  // mpv jusqu'à l'ouverture du flux, y compris si deux tentatives se croisent.
  final _opening = <Completer<void>>{};
  void Function() prioritizePlayback() {
    final gate = Completer<void>();
    _opening.add(gate);
    return () {
      if (_opening.remove(gate)) gate.complete();
    };
  }

  // Un film animé reste un film pour la lecture. La rubrique est déterminée
  // séparément, uniquement à partir des informations fournies par Jellyfin.
  static final _animeLibrary = RegExp(
    r'^(?:(?:mes|my|films?|séries?|series|movies?|tv)\s+)?anim[ée]s?(?:\s+(?:films?|séries?|series|movies?|tv|vf|vostfr))?$',
    caseSensitive: false,
  );

  static bool _anime(Json item, List<String> genres) {
    final labels = {
      ...genres,
      ...List<String>.from(item['Tags'] ?? []),
    }.map((s) => s.trim().toLowerCase()).toSet();
    if (labels.any(
      const {
        'anime',
        'animé',
        'animes',
        'animés',
        'animation japonaise',
      }.contains,
    )) {
      return true;
    }
    final providers = item['ProviderIds'] as Map?;
    if (providers != null &&
        providers.keys.any(
          (key) => const {
            'anidb',
            'anilist',
            'myanimelist',
          }.contains(key.toString().toLowerCase()),
        )) {
      return true;
    }
    return labels.contains('animation') &&
        (item['ProductionLocations'] as List? ?? []).whereType<String>().any(
          (country) => const {
            'jp',
            'japan',
            'japon',
            '日本',
          }.contains(country.trim().toLowerCase()),
        );
  }

  String? _image(Json item, String kind, {String? id, String? tag}) {
    tag ??= kind == 'Backdrop'
        ? (item['BackdropImageTags'] as List?)?.firstOrNull
        : item['ImageTags']?[kind];
    if (tag == null || tag.isEmpty) return null;
    final path = 'Items/${id ?? item['Id']}/Images/$kind';
    return api.base
        .resolve(path)
        .replace(
          queryParameters: {
            'tag': tag,
            if (kind != 'Logo')
              'maxWidth': kind == 'Backdrop' ? '3840' : '1000',
          },
        )
        .toString();
  }

  AnimeCard card(Json item, {bool animeLibrary = false}) {
    final movie = item['Type'] == 'Movie';
    if (item['Type'] == 'Series') _series.add(item['Id']);
    final genres = List<String>.from(item['Genres'] ?? []);
    final backdrop = _image(item, 'Backdrop');
    final premiere = DateTime.tryParse(item['PremiereDate'] ?? '');
    return AnimeCard(
      id: item['Id'],
      canonicalTitle: title(item),
      titleNative: item['OriginalTitle'],
      kind: movie ? 'movie' : 'tv',
      status: movie || item['Status'] == 'Ended' ? 'finished' : 'releasing',
      coverImageUrl: _image(item, 'Primary'),
      bannerImageUrl: backdrop ?? _image(item, 'Thumb'),
      bannerIsThumbnail:
          backdrop == null && item['ImageTags']?['Thumb'] != null,
      logoImageUrl: _image(item, 'Logo'),
      seasonYear: item['ProductionYear'] ?? premiere?.year,
      premiereDate: premiere,
      addedAt: DateTime.tryParse(item['DateCreated'] ?? ''),
      averageScore: (item['CommunityRating'] as num?)?.toDouble(),
      synopsis: item['Overview'],
      genres: genres,
      isAnime: animeLibrary || _anime(item, genres),
      episodeCount: movie ? null : item['RecursiveItemCount'],
      durationMinutes: fromTicks(item['RunTimeTicks']).inMinutes,
    );
  }

  // Les premières pages passent avant le fond de catalogue. Réserver les
  // emplacements dans l'ordre de Jellyfin, indépendamment du temps réseau.
  Future<List<List<Json>>> _pages(
    String path,
    List<Json> queries, {
    void Function(List<List<Json>> rows)? preview,
    bool Function()? cancelled,
  }) async {
    const limit = 300;
    final pages = [for (final _ in queries) <List<Json>>[]];
    List<List<Json>> collect() => [
      for (final group in pages) group.expand((p) => p).toList(),
    ];
    final queue = [for (var i = 0; i < queries.length; i++) (i, 0, limit)];
    var cursor = 0;
    Future<void> fetch((int, int, int) job) async {
      final (i, start, count) = job;
      final response = await api.get(path, {
        ...queries[i],
        'startIndex': start,
        'limit': count,
      });
      final rows = items(response);
      if (start == 0) {
        pages[i].add(rows);
        if (rows.isEmpty) return;
        final total = response['TotalRecordCount'] as int? ?? rows.length;
        // Certains serveurs imposent une limite inférieure à la nôtre.
        for (var offset = rows.length; offset < total; offset += rows.length) {
          pages[i].add(const []);
          queue.add((i, offset, rows.length));
        }
      } else {
        pages[i][start ~/ count] = rows;
      }
    }

    var failed = false;
    bool active() =>
        !failed && cursor < queue.length && !(cancelled?.call() ?? false);
    await Future.wait([
      for (var i = 0; i < 3 && active(); i++) fetch(queue[cursor++]),
    ]);
    if (active() && preview != null) {
      final first = collect();
      if (first.any((group) => group.isNotEmpty)) preview(first);
    }
    Future<void> worker() async {
      while (active()) {
        if (path == 'Items' && _opening.isNotEmpty) {
          await _opening.first.future;
          continue;
        }
        try {
          await fetch(queue[cursor++]);
        } catch (_) {
          // Une page manquante rend l'index incomplet. Garder l'aperçu et
          // arrêter les autres files avant qu'elles lancent de nouvelles pages.
          failed = true;
          rethrow;
        }
      }
    }

    await Future.wait([
      for (var i = 0; i < 3 && active(); i++) worker(),
    ], eagerError: true);
    return collect();
  }

  Future<Shelf> shelf({
    void Function(Shelf)? preview,
    bool Function()? cancelled,
  }) async {
    final views = items(await api.get('UserViews'))
        .where(
          (v) => [
            null,
            '',
            'mixed',
            'movies',
            'tvshows',
          ].contains(v['CollectionType']?.toLowerCase()),
        )
        .toList();
    final prefs = await SharedPreferences.getInstance();
    final libraries = await _pages(
      'Items',
      [
        for (final view in views)
          {
            'parentId': view['Id'],
            'recursive': true,
            'includeItemTypes': 'Movie,Series',
            'fields': fields,
            'sortBy': 'DateCreated',
            'sortOrder': 'Descending',
          },
      ],
      cancelled: cancelled,
      preview: preview == null
          ? null
          : (rows) => preview(_buildShelf(views, rows, prefs)),
    );
    if (cancelled?.call() ?? false) {
      throw const Failure('Actualisation remplacée.');
    }
    return _buildShelf(views, libraries, prefs);
  }

  Shelf _buildShelf(
    List<Json> views,
    List<List<Json>> libraries,
    SharedPreferences prefs,
  ) {
    final cards = <String, AnimeCard>{};
    final states = <String, UserAnimeState>{};
    final viewing = <String, Viewing>{};
    final sections = <HomeSection>[];
    for (final (index, view) in views.indexed) {
      final videos = libraries[index];
      final dedicated = _animeLibrary.hasMatch(view['Name'].toString().trim());
      final group = <AnimeCard>[];
      for (final v in videos) {
        if (!['Movie', 'Series'].contains(v['Type'])) continue;
        final c = card(
          v,
          animeLibrary: dedicated || cards[v['Id']]?.isAnime == true,
        );
        cards[c.id] = c;
        group.add(c);
        _applyUserData(c, v, prefs, states, viewing);
      }
      if (group.isNotEmpty) {
        sections.add(
          HomeSection(key: view['Id'], title: view['Name'], items: group),
        );
      }
    }
    final top = cards.values.where((c) => c.averageScore != null).toList()
      ..sort((a, b) => b.averageScore!.compareTo(a.averageScore!));
    if (top.isNotEmpty) {
      sections.insert(
        0,
        HomeSection(
          key: 'top_month',
          title: 'Les mieux notés',
          items: top.take(50).toList(),
        ),
      );
    }
    _states
      ..clear()
      ..addAll(states);
    // La fiche ne précise pas toujours la bibliothèque de l’œuvre.
    _animeIds
      ..clear()
      ..addAll(cards.values.where((c) => c.isAnime).map((c) => c.id));
    return (cards: cards, states: states, sections: sections, viewing: viewing);
  }

  static final _safeId = RegExp(r'^[a-zA-Z0-9_-]+$');

  void _applyUserData(
    AnimeCard c,
    Json v,
    SharedPreferences prefs,
    Map<String, UserAnimeState> states,
    Map<String, Viewing> viewing,
  ) {
    final user = v['UserData'] ?? <String, dynamic>{};
    final percent = (user['PlayedPercentage'] as num?)?.toDouble();
    final total = c.episodeCount ?? 0;
    final seen = watched(v)
        ? total
        : (total - (user['UnplayedItemCount'] as int? ?? total)).clamp(
            0,
            total,
          );
    viewing[c.id] = Viewing(seen, percent);
    final favorite = user['IsFavorite'] == true;
    final saved = prefs.getString('status.$profileKey.${c.id}');
    final started = position(v) > 0 || seen > 0 || (percent ?? 0) > 0;
    if (!favorite && !watched(v) && !started && saved == null) {
      states.remove(c.id);
      return;
    }
    final status = watched(v)
        ? WatchStatus.completed
        : saved != null && saved != 'listed'
        ? watchStatusFromWire(saved)
        : started
        ? WatchStatus.watching
        : WatchStatus.planToWatch;
    states[c.id] = UserAnimeState(
      animeId: c.id,
      status: status,
      isFavorite: favorite,
      totalWatchTimeSeconds: c.isMovie && watched(v)
          ? fromTicks(v['RunTimeTicks']).inSeconds
          : fromTicks(position(v)).inSeconds +
                seen * fromTicks(v['RunTimeTicks']).inSeconds,
      episodesWatched: seen,
      updatedAt:
          DateTime.tryParse(user['LastPlayedDate'] ?? v['DateCreated'] ?? '') ??
          DateTime(1970),
    );
  }

  Future<Json> readProgress(String id) => _item(id);

  Shelf updateProgress(
    Shelf shelf,
    String id,
    Json item,
    SharedPreferences prefs,
  ) {
    final card = shelf.cards[id];
    if (card == null || item['Id'] != id || item['UserData'] == null) {
      throw const Failure('Suivi incomplet.');
    }
    final states = {...shelf.states};
    final viewing = {...shelf.viewing};
    _applyUserData(card, item, prefs, states, viewing);
    if (states[id] case final state?) {
      _states[id] = state;
    } else {
      _states.remove(id);
    }
    return (
      cards: shelf.cards,
      sections: shelf.sections,
      states: states,
      viewing: viewing,
    );
  }

  static final _voiceRole = RegExp(r'\b(voice|voix)\b', caseSensitive: false);

  static String? _text(Object? value) {
    if (value is! String) return null;
    final text = value.trim();
    return text.isEmpty ? null : text;
  }

  static Iterable<Json> _rows(Object? value) =>
      value is List ? value.whereType<Json>() : const [];

  String? _portrait(Json person) {
    final id = person['Id'];
    if (id is! String || !_safeId.hasMatch(id)) return null;
    final tags = person['ImageTags'];
    final tag =
        _text(person['PrimaryImageTag']) ??
        (tags is Map ? _text(tags['Primary']) : null);
    return tag == null ? null : _image(person, 'Primary', id: id, tag: tag);
  }

  ({List<Credit> cast, List<Credit> directors}) _credits(Object? people) {
    final cast = <Credit>[];
    final directors = <Credit>[];
    final seen = <(bool, String, String?)>{};
    for (final person in _rows(people)) {
      final name = _text(person['Name']);
      final type = _text(person['Type'])?.toLowerCase().replaceAll(' ', '');
      final director = type == 'director';
      final voice = type == 'voiceactor' || type == 'voice';
      if (name == null ||
          !(director || voice || type == 'actor' || type == 'gueststar')) {
        continue;
      }
      final role = _text(person['Role']);
      final key = (
        director,
        name.toLowerCase(),
        director ? null : role?.toLowerCase(),
      );
      if (!seen.add(key)) continue;
      (director ? directors : cast).add(
        Credit(
          name: name,
          role: role,
          imageUrl: _portrait(person),
          voice: voice || (!director && _voiceRole.hasMatch(role ?? '')),
        ),
      );
    }
    return (cast: cast, directors: directors);
  }

  List<Uri> _remoteTrailers(Object? trailers) {
    final urls = <Uri>{};
    for (final trailer in _rows(trailers)) {
      final url = _text(trailer['Url']);
      if (url == null || url.contains(r'\') || url.contains('://@')) continue;
      final uri = Uri.tryParse(url);
      if (uri == null ||
          !(uri.isScheme('https') || uri.isScheme('http')) ||
          uri.host.isEmpty ||
          uri.host.contains('%') ||
          uri.userInfo.isNotEmpty ||
          uri.port < 1 ||
          uri.port > 65535 ||
          uri.origin == api.base.origin) {
        continue;
      }
      urls.add(uri);
    }
    return urls.toList();
  }

  Future<String?> localTrailerId(String id) async {
    if (!_safeId.hasMatch(id)) return null;
    final result = await api.get('Items/$id/LocalTrailers');
    for (final trailer in _rows(result is Map ? result['Items'] : result)) {
      final trailerId = trailer['Id'];
      final video = trailer['MediaType'] == null
          ? const {'Trailer', 'Video'}.contains(trailer['Type'])
          : trailer['MediaType'] == 'Video';
      if (video &&
          trailerId is String &&
          _safeId.hasMatch(trailerId) &&
          trailerId != id &&
          trailer['PlayAccess'] != 'None' &&
          trailer['IsPlaceHolder'] != true &&
          trailer['IsFolder'] != true &&
          trailer['IsMissing'] != true &&
          !const {'Virtual', 'Offline'}.contains(trailer['LocationType'])) {
        return trailerId;
      }
    }
    return null;
  }

  Future<Anime> detail(String id) async {
    if (!_safeId.hasMatch(id)) {
      throw const Failure('Identifiant de fiche invalide.');
    }
    Future<List<Json>> loadEpisodes() async =>
        (await _pages('Shows/$id/Episodes', [
          {'isMissing': false, 'fields': 'Overview'},
        ])).single;
    late final Json item;
    List<Json>? loaded;
    await Future.wait<void>([
      _item(id).then((value) {
        item = value;
      }),
      if (_series.contains(id))
        loadEpisodes().then((rows) {
          loaded = rows;
        }),
    ]);
    final c = card(item, animeLibrary: _animeIds.contains(id));
    final credits = _credits(item['People']);
    final localCount = item['LocalTrailerCount'];
    final rows = c.isMovie ? [item] : loaded ?? await loadEpisodes();
    final episodes = <Episode>[];
    final seasons = <int, List<Json>>{};
    for (final row in rows) {
      final season = row['ParentIndexNumber'] as int? ?? 1;
      final group = seasons.putIfAbsent(season, () => [])..add(row);
      final primary = _image(row, 'Primary');
      episodes.add(
        Episode(
          id: row['Id'],
          seasonNumber: season,
          episodeNumber: row['IndexNumber'] ?? group.length,
          title: row['Name'],
          thumbnailUrl: primary,
          stillImageUrl: primary,
          overview: row['Overview'],
          communityRating: (row['CommunityRating'] as num?)?.toDouble(),
          airDate: DateTime.tryParse(row['PremiereDate'] ?? ''),
          durationSeconds: fromTicks(row['RunTimeTicks']).inSeconds,
          isCompleted: watched(row),
          progressSeconds: fromTicks(position(row)).inSeconds,
        ),
      );
    }
    return Anime(
      id: id,
      canonicalTitle: c.canonicalTitle,
      titleNative: c.titleNative,
      kind: c.kind,
      isAnime: c.isAnime,
      status: c.status,
      episodes: episodes,
      coverImageUrl: c.coverImageUrl,
      bannerImageUrl: c.bannerImageUrl,
      logoImageUrl: c.logoImageUrl,
      synopsis: c.synopsis,
      genres: c.genres,
      seasonYear: c.seasonYear,
      averageScore: c.averageScore,
      numberOfEpisodes: episodes.length,
      numberOfSeasons: seasons.length,
      seasons: [
        if (!c.isMovie)
          for (final e in seasons.entries)
            AnimeSeasonInfo(
              seasonNumber: e.key,
              title: e.value.first['SeasonName'],
              episodeCount: e.value.length,
            ),
      ],
      episodeRunTime: [if ((c.durationMinutes ?? 0) > 0) c.durationMinutes!],
      originCountry: List<String>.from(item['ProductionLocations'] ?? []),
      studios: [for (final s in item['Studios'] ?? []) s['Name']],
      cast: credits.cast,
      directors: credits.directors,
      createdBy: [for (final director in credits.directors) director.name],
      hasLocalTrailer: localCount is int && localCount > 0,
      remoteTrailers: _remoteTrailers(item['RemoteTrailers']),
      tagline: (item['Taglines'] as List?)?.firstOrNull,
    );
  }

  ContinueWatchingItem reading(Json v) => ContinueWatchingItem(
    animeId: v['SeriesId'] ?? v['Id'],
    episodeId: v['Id'],
    animeTitle: title(v),
    episodeTitle: v['Name'],
    seasonNumber: v['ParentIndexNumber'] ?? 1,
    episodeNumber: v['IndexNumber'] ?? 1,
    progressSeconds: fromTicks(position(v)).inSeconds,
    durationSeconds: fromTicks(v['RunTimeTicks']).inSeconds,
    updatedAt:
        DateTime.tryParse(v['UserData']?['LastPlayedDate'] ?? '') ??
        DateTime(1970),
    thumbnailUrl: _image(v, 'Primary'),
    coverImageUrl: _image(
      v,
      'Primary',
      id: v['SeriesId'],
      tag: v['SeriesPrimaryImageTag'],
    ),
    bannerImageUrl: _image(
      v,
      'Backdrop',
      id: v['ParentBackdropItemId'],
      tag: (v['ParentBackdropImageTags'] as List?)?.firstOrNull,
    ),
  );
  Future<List<ContinueWatchingItem>> resume({bool next = false}) async => items(
    await api.get(next ? 'Shows/NextUp' : 'UserItems/Resume', {
      'limit': 60,
      if (next)
        'disableFirstEpisode': true
      else
        'includeItemTypes': 'Movie,Episode',
    }),
  ).map(reading).toList();
  Future<List<ContinueWatchingItem>> history(bool full) async => items(
    await api.get('Items', {
      'recursive': true,
      'includeItemTypes': 'Movie,Episode',
      'isPlayed': true,
      'sortBy': 'DatePlayed',
      'sortOrder': 'Descending',
      'limit': full ? 200 : 20,
    }),
  ).map(reading).toList();
  Future<List<AnimeCard>> related(String id) async =>
      items(await api.get('Items/$id/Similar', {'limit': 18, 'fields': fields}))
          .where((v) => ['Movie', 'Series'].contains(v['Type']))
          .map(card)
          .toList();
  Future<Result<List<AnimeCard>, AppFailure>> search(String term) => _result(
    () async => items(
      await api.get('Items', {
        'recursive': true,
        'includeItemTypes': 'Movie,Series',
        'searchTerm': term,
        'limit': 60,
        'fields': fields,
      }),
    ).map(card).toList(),
  );
  Future<Result<TasteSelection, AppFailure>> getTaste() => _result(() async {
    final prefs = await SharedPreferences.getInstance();
    final ids = prefs.getStringList('hero.taste.$profileKey') ?? [];
    if (ids.isEmpty) return const TasteSelection();
    final cards = items(
      await api.get('Items', {
        'ids': ids.map((s) => s.substring(1)).join(','),
        'fields': fields,
      }),
    ).map(card);
    return TasteSelection(
      loved: cards.where((c) => ids.contains('+${c.id}')).toList(),
      disliked: cards.where((c) => ids.contains('-${c.id}')).toList(),
    );
  });
  Future<Result<TasteSelection, AppFailure>> setTaste({
    required List<String> lovedIds,
    required List<String> dislikedIds,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('hero.taste.$profileKey', [
      for (final id in lovedIds) '+$id',
      for (final id in dislikedIds) '-$id',
    ]);
    return getTaste();
  }

  Future<void> mark(
    Iterable<String> ids,
    bool played, {
    String? parentId,
  }) async {
    try {
      for (final id in ids) {
        final path = 'UserPlayedItems/$id';
        if (played) {
          await api.post(path);
        } else {
          await api.delete(path);
        }
      }
    } finally {
      final target = parentId ?? ids.firstOrNull;
      if (target != null) changed(target);
    }
  }

  Future<Result<LibraryChange, AppFailure>> editAnimeState(
    String id,
    UserAnimeState? Function(UserAnimeState?) update, {
    bool undoableAddition = false,
    bool resetConfirmed = false,
  }) => _result(() async {
    final previous = _states[id];
    final value = update(previous);
    if (value == null) return LibraryChange(previous!);
    final key = 'status.$profileKey.$id';
    final prefs = await SharedPreferences.getInstance();
    if (value.isFavorite != (previous?.isFavorite ?? false)) {
      final path = 'UserFavoriteItems/$id';
      if (value.isFavorite) {
        await api.post(path);
      } else {
        await api.delete(path);
      }
    } else if (value.status == WatchStatus.completed) {
      if (previous?.status == value.status) return LibraryChange(previous!);
      await api.post('UserPlayedItems/$id');
      await prefs.remove(key);
    } else {
      if (previous?.status == WatchStatus.completed) {
        // Le statut peut avoir changé depuis l'ouverture du menu.
        if (!resetConfirmed) {
          throw const Failure(
            'Le suivi a changé. Rouvrez le menu pour confirmer.',
          );
        }
        await api.delete('UserPlayedItems/$id');
      }
      // L'ajout simple suit la progression, un choix explicite la remplace.
      await prefs.setString(
        key,
        undoableAddition ? 'listed' : watchStatusToWire(value.status),
      );
    }
    _states[id] = value;
    changed(
      id,
      playback:
          (previous?.status == WatchStatus.completed) !=
          (value.status == WatchStatus.completed),
    );
    return LibraryChange(
      value,
      undo: !undoableAddition
          ? null
          : () => _result(() async {
              if (!api.isClosed &&
                  _states[id]?.status == WatchStatus.planToWatch &&
                  prefs.getString(key) == 'listed') {
                await prefs.remove(key);
                changed(id, playback: false);
              }
              return Unit.value;
            }),
    );
  });
}
