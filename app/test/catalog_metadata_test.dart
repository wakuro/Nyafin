import 'package:flutter_test/flutter_test.dart';
import 'package:nyafin/data/jellyfin_catalog.dart';
import 'package:nyafin/jellyfin.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Server extends Jellyfin {
  _Server() : super(Uri.parse('https://media.test/jellyfin/'), 'device');

  final calls = <String>[];
  final Json movie = {'Id': 'm', 'Type': 'Movie', 'Name': 'Lune'};
  Object? trailers = [];

  @override
  Future<dynamic> get(String path, [Json query = const {}]) async {
    calls.add(path);
    return switch (path) {
      'UserViews' => [
        {'Id': 'a', 'Name': 'Mes animés'},
      ],
      'Items' => {
        'Items': [movie],
      },
      'Items/m' => movie,
      'Items/m/LocalTrailers' => trailers,
      _ => throw StateError(path),
    };
  }
}

void main() {
  late _Server api;
  late JellyfinCatalog repo;
  setUp(() {
    api = _Server();
    addTearDown(api.close);
    repo = JellyfinCatalog(api, 'test', () {});
  });

  test('Distribution et réalisation dans l’ordre Jellyfin, sans requête de portrait', () async {
    api.movie['People'] = [
      {
        'Name': ' Lou ',
        'Type': 'Actor',
        'Role': ' Sol ',
        'Id': 'p-1',
        'PrimaryImageTag': 'a&b',
      },
      {'Name': 'Lou', 'Type': 'Actor', 'Role': 'Sol'},
      {'Name': 'Mio', 'Type': 'VoiceActor', 'Role': 'Lune'},
      {'Name': 'Kai', 'Type': 'GuestStar'},
      {'Name': 'Noé', 'Type': 'Actor', 'Role': 'Mer (voice)'},
      {
        'Name': 'Aya',
        'Type': 'Director',
        'Id': 'd',
        'ImageTags': {'Primary': 'portrait'},
      },
      {'Name': 'Aya', 'Type': 'Director'},
      {'Name': 'Lou', 'Type': 'Director'},
      {'Name': 'Une autre', 'Type': 'Producer'},
    ];
    final film = await repo.detail('m');
    expect(api.calls, ['Items/m']);
    expect(film.cast.map((p) => p.name), ['Lou', 'Mio', 'Kai', 'Noé']);
    expect(film.cast.map((p) => p.role), ['Sol', 'Lune', null, 'Mer (voice)']);
    expect(film.cast.map((p) => p.voice), [false, true, false, true]);
    final portrait = Uri.parse(film.cast.first.imageUrl!);
    expect(portrait.origin, api.base.origin);
    expect(portrait.path, '/jellyfin/Items/p-1/Images/Primary');
    expect(portrait.queryParameters['tag'], 'a&b');
    expect(film.cast.last.imageUrl, isNull);
    expect(film.directors.map((p) => p.name), ['Aya', 'Lou']);
    expect(film.createdBy, ['Aya', 'Lou']);
    expect(
      film.directors.first.imageUrl,
      contains('Items/d/Images/Primary?tag=portrait'),
    );
  });

  test('Une personne sans portrait sûr reste visible, un crédit sans nom est ignoré', () async {
    api.movie['People'] = [
      null,
      3,
      {},
      {'Type': 'Director', 'Name': '  '},
      {'Type': 'Actor', 'Name': 1},
      {'Type': 'Actor', 'Name': 'A', 'Id': '../a', 'PrimaryImageTag': 'x'},
      {'Type': 'Actor', 'Name': 'B', 'Id': 'b', 'ImageTags': 1, 'Role': ' '},
      {'Type': 'Voice', 'Name': 'C', 'PrimaryImageTag': 'x'},
    ];
    final film = await repo.detail('m');
    expect(film.createdBy, isEmpty);
    expect(film.directors, isEmpty);
    expect(film.cast.map((p) => p.name), ['A', 'B', 'C']);
    expect(film.cast.map((p) => p.imageUrl), everyElement(isNull));
    expect(film.cast[1].role, isNull);
    expect(film.cast.last.voice, isTrue);
  });

  test('La fiche reprend la classification de la carte, y compris en bibliothèque dédiée', () async {
    SharedPreferences.setMockInitialValues({});
    expect((await repo.detail('m')).isAnime, isFalse);
    api.movie['ProviderIds'] = {'AniDB': '42'};
    expect((await repo.detail('m')).isAnime, isTrue);
    api.movie.remove('ProviderIds');
    await repo.shelf();
    final film = await repo.detail('m');
    expect(film.isAnime, isTrue);
    expect(film.kind, 'movie');
  });

  test(
    'Seules les bandes-annonces HTTP(S) externes utilisables sont proposées',
    () async {
      api.movie['RemoteTrailers'] = [
        null,
        {},
        {'Url': 3},
        for (final url in [
          ' https://video.test/watch?v=42 ',
          'https://video.test/watch?v=42',
          'file:///video',
          '//video.test',
          'https:///watch',
          'http://bad host',
          'http://video.test:65536/',
          'https://@video.test/',
          'https://user:pass@video.test/',
          'https://media.test/jellyfin/Items/m',
          'http://video.test/other',
        ])
          {'Url': url},
      ];
      final film = await repo.detail('m');
      expect(film.remoteTrailers, [
        Uri.parse('https://video.test/watch?v=42'),
        Uri.parse('http://video.test/other'),
      ]);
      expect(film.hasLocalTrailer, isFalse);
    },
  );

  test('Bande-annonce locale à la demande : première vidéo jouable avec identifiant sûr', () async {
    api.movie['LocalTrailerCount'] = 2;
    api.trailers = [
      null,
      {},
      {'MediaType': 'Video', 'Id': ''},
      {'Id': '../bad', 'MediaType': 'Video'},
      {'Id': 'bad%2Fid', 'MediaType': 'Video'},
      {'Id': 'm', 'MediaType': 'Video'},
      {'Id': 'missing', 'MediaType': 'Video', 'IsMissing': true},
      {'Id': 'offline', 'Type': 'Trailer', 'LocationType': 'Offline'},
      {'Id': 'audio', 'MediaType': 'Audio'},
      {'Id': 'unknown'},
      {'Id': 'audio', 'Type': 'Trailer', 'MediaType': 'Audio'},
      {'Id': 'placeholder', 'MediaType': 'Video', 'IsPlaceHolder': true},
      {'Id': 'no', 'MediaType': 'Video', 'PlayAccess': 'None'},
      {'Id': 'virtual', 'MediaType': 'Video', 'LocationType': 'Virtual'},
      {'Id': 'clip-1', 'MediaType': 'Video'},
      {'Id': 'clip-2', 'Type': 'Trailer'},
    ];
    final film = await repo.detail('m');
    expect(film.hasLocalTrailer, isTrue);
    expect(api.calls, ['Items/m']);
    expect(await repo.localTrailerId('m'), 'clip-1');
    expect(api.calls, ['Items/m', 'Items/m/LocalTrailers']);
  });

  test(
    'Un identifiant de fiche dangereux ne déclenche aucune requête',
    () async {
      for (final id in ['../m', 'm?arg=1', '%2fm', 'm#frag', '']) {
        expect(await repo.localTrailerId(id), isNull);
        await expectLater(repo.detail(id), throwsA(isA<Failure>()));
      }
      expect(api.calls, isEmpty);
    },
  );

  test('Métadonnées incomplètes et réponses locales sans vidéo', () async {
    api.movie.addAll({
      'LocalTrailerCount': -1,
      'People': 42,
      'RemoteTrailers': 'bad',
    });
    final film = await repo.detail('m');
    expect(film.cast, isEmpty);
    expect(film.remoteTrailers, isEmpty);
    expect(film.hasLocalTrailer, isFalse);
    expect(await repo.localTrailerId('m'), isNull);
    api.trailers = {
      'Items': [
        {'Id': 't', 'Type': 'Trailer'},
      ],
    };
    expect(await repo.localTrailerId('m'), 't');
  });
}
