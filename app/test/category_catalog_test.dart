import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nyafin/data/jellyfin_catalog.dart';
import 'package:nyafin/domain/entities/anime.dart';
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
