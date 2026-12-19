import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nyafin/data/jellyfin_catalog.dart';
import 'package:nyafin/domain/entities/anime.dart';
import 'package:nyafin/domain/repositories/catalog_repository.dart';
import 'package:nyafin/features/home/home_controller.dart';
import 'package:nyafin/jellyfin.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Server extends Jellyfin {
  _Server() : super(Uri.parse('http://localhost/'), 'device');

  int active = 0, peak = 0;
  final calls = <(String, Json)>[];
  final details = Completer<Json>();

  @override
  Future<dynamic> get(String path, [Json query = const {}]) async {
    calls.add((path, query));
    if (path == 'UserViews') {
      return {
        'Items': [
          for (var i = 0; i < 7; i++)
            {
              'Id': '$i',
              'Name': i == 1 ? 'Mes animés' : 'Mixte $i',
              'CollectionType': 'mixed',
            },
        ],
      };
    }
    if (path == 'Items') {
      active++;
      if (active > peak) peak = active;
      await Future<void>.delayed(
        Duration(milliseconds: query['parentId'] == '0' ? 10 : 1),
      );
      active--;
      final id = query['parentId'];
      return {
        'Items': [
          {
            'Id': id,
            'Name': 'Titre $id',
            'Type': id == '2' ? 'Movie' : 'Series',
          },
        ],
      };
    }
    if (path == 'Items/0') return details.future;
    if (path == 'Items/2') return {'Id': '2', 'Type': 'Movie'};
    if (path == 'Shows/0/Episodes') {
      return {
        'Items': [
          {'Id': 'ep', 'IndexNumber': 2, 'Overview': 'Résumé'},
        ],
      };
    }
    throw StateError(path);
  }
}

void main() {
  late _Server api;
  late JellyfinCatalog repo;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    api = _Server();
    repo = JellyfinCatalog(api, 'test', () {});
  });

  test(
    'Le logo Jellyfin garde sa résolution originale et son tag de cache',
    () {
      final card = repo.card({
        'Id': 'x',
        'Type': 'Movie',
        'ImageTags': {'Logo': 'version1'},
      });
      final logo = Uri.parse(card.logoImageUrl!);
      expect(logo.path, '/Items/x/Images/Logo');
      expect(logo.queryParameters, {'tag': 'version1'});
    },
  );

  test('Sorties : première diffusion, année, puis ajouts distincts', () {
    AnimeCard card(String id, Json dates) =>
        repo.card({'Id': id, 'Type': 'Movie', 'Name': id, ...dates});
    final old = card('ancien', {
      'PremiereDate': '2010-03-01',
      'DateCreated': '2026-03-01',
    });
    final recent = card('récent', {'PremiereDate': '2025-11-20'});
    final year = card('année', {'ProductionYear': 2024});
    final missing = card('inconnu', {
      'PremiereDate': '?',
      'DateCreated': '2025-01-01',
    });
    final cards = releaseOrder([missing, old, year, recent]);
    expect(cards.map((c) => c.id), ['récent', 'année', 'ancien', 'inconnu']);
    expect(recent.seasonYear, 2025);
    final additions = latestSection([old, missing], byRelease: false);
    expect(additions.title, 'Ajoutés récemment');
    expect(additions.items.map((c) => c.id), ['ancien', 'inconnu']);
    final feed = homeFeed(
      libraries: [HomeSection(key: 'films', title: 'Films', items: cards)],
      latest: latestSection(cards),
      additions: additions,
      ongoing: {},
      personal: [],
    );
    expect(feed.map((s) => s.key), ['releases', 'additions']);
    expect(feed.last.items.single.id, 'inconnu');
  });

  test('Accueil : les sélections passent après les bibliothèques et les notes, sans doublons', () {
    final cards = [
      for (var i = 0; i < 45; i++)
        repo.card({
          'Id': '$i',
          'Type': 'Movie',
          'Name': 'Film $i',
          'ProductionYear': 2025 - i,
        }),
    ];
    HomeSection group(String key, Iterable<AnimeCard> items) =>
        HomeSection(key: key, title: key, items: items.toList());
    final sections = homeFeed(
      libraries: [group('top_month', cards.reversed), group('films', cards)],
      latest: latestSection(cards),
      ongoing: {'1'},
      personal: [
        group('gallery_discoveries', cards.skip(15)),
        group('home_because', cards.reversed),
      ],
    );
    expect(sections.map((s) => s.key), [
      'releases',
      'films',
      'top_month',
      'gallery_discoveries',
      'home_because',
    ]);
    final ids = sections.expand((s) => s.items.map((c) => c.id)).toList();
    expect(ids.toSet(), hasLength(ids.length));
    expect(ids, isNot(contains('1')));
    expect(sections.every((s) => s.items.isNotEmpty), isTrue);
    expect(sections.first.items.first.id, '0');
    final overlap = homeFeed(
      libraries: [group('top_month', cards)],
      latest: latestSection(cards),
      ongoing: {},
      personal: [],
    );
    expect(
      overlap.map((s) => s.key),
      ['releases'],
      reason: 'Deux titres du top 10 restants : ne pas inventer un nouveau classement.',
    );
    final partial = homeFeed(
      libraries: [group('top_month', cards)],
      latest: latestSection(cards.take(3)),
      ongoing: {},
      personal: [],
    );
    expect(partial.last.ranks[partial.last.items.first.id], 4);
  });

  test('Sélection B : reprise et nouveautés prioritaires, recommandations filtrées en dernier', () {
    final anime = [
      for (var i = 0; i < 16; i++)
        repo.card({
          'Id': '$i',
          'Type': 'Series',
          'Name': 'Série $i',
        }, animeLibrary: true),
    ];
    final film = repo.card({'Id': 'autre', 'Type': 'Movie', 'Name': 'Autre'});
    final rec = HomeSection(
      key: 'anime_because',
      title: 'Parce que vous avez vu…',
      items: [film, ...anime.reversed],
    );
    final small = categoryFeed(anime.take(7).toList(), {'0'}, [rec]);
    expect(small.selection.map((c) => c.id), ['1', '2', '3', '4', '5', '6']);
    expect(small.personal, isEmpty);
    final full = categoryFeed(anime, {'0'}, [rec]);
    expect(full.selection, anime.sublist(1, 10));
    expect(full.personal.single.items, anime.sublist(10).reversed);
    expect(
      categoryFeed(anime, anime.map((c) => c.id).toSet(), [rec]).selection,
      isEmpty,
    );
  });

  test(
    'Chargement concurrent borné, ordre Jellyfin et métadonnées de classement',
    () async {
      final shelf = await repo.shelf();
      expect(api.peak, inInclusiveRange(2, 3));
      expect(shelf.sections.map((s) => s.key), [
        '0',
        '1',
        '2',
        '3',
        '4',
        '5',
        '6',
      ]);
      final fields =
          (api.calls.firstWhere((e) => e.$1 == 'Items').$2['fields'] as String)
              .split(',');
      expect(fields, containsAll(['Tags', 'ProductionLocations']));
      expect(shelf.cards['1']!.category, MediaCategory.anime);
      expect(shelf.cards['0']!.category, MediaCategory.series);
    },
  );

  test('En bibliothèque mixte, Animation seule ou production japonaise seule ne suffisent pas', () {
    MediaCategory category(Json extras) =>
        repo.card({'Id': 'x', 'Type': 'Movie', ...extras}).category;
    expect(
      category({
        'Genres': ['Animation'],
      }),
      MediaCategory.movies,
    );
    expect(
      category({
        'ProductionLocations': ['Japan'],
      }),
      MediaCategory.movies,
    );
    expect(
      category({
        'Genres': ['Animation'],
        'ProductionLocations': ['Japon'],
      }),
      MediaCategory.anime,
    );
    expect(
      category({
        'Tags': ['ANIME'],
      }),
      MediaCategory.anime,
    );
    expect(
      category({
        'Genres': ['Animé'],
      }),
      MediaCategory.anime,
    );
  });

  test(
    'Fiche série connue : épisodes légers lancés avant la réponse de la fiche',
    () async {
      await repo.shelf();
      final pending = repo.detail('0');
      await Future<void>.delayed(Duration.zero);
      final inFlight = api.calls.map((e) => e.$1).toList();
      api.details.complete({'Id': '0', 'Type': 'Series'});
      final detail = await pending;
      expect(inFlight, containsAll(['Items/0', 'Shows/0/Episodes']));
      expect(api.calls.last.$2['fields'], 'Overview');
      expect(detail.episodes.single.overview, 'Résumé');
      expect((await repo.detail('2')).episodes.single.id, '2');
      expect(api.calls.where((e) => e.$1 == 'Shows/2/Episodes'), isEmpty);
    },
  );
}
