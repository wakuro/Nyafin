import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nyafin/core/di/providers.dart';
import 'package:nyafin/domain/entities/anime.dart';
import 'package:nyafin/features/catalog/catalog_controller.dart';
import 'package:nyafin/features/home/home_controller.dart';
import 'package:nyafin/jellyfin.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Library extends Jellyfin {
  _Library() : super(Uri.parse('http://localhost/'), 'test');
  final calls = <String>[];
  final pending = Completer<void>();
  final paging = Completer<void>();
  final delayedItems = <Completer<Json>>[];
  final deletions = <String>[];
  int? failedPage;
  bool played = false, fail = false;
  int total = 2;
  Json movie(int i) => {
    'Id': '$i',
    'Name': 'Film $i',
    'Type': 'Movie',
    'UserData': {'Played': i == 0 && played},
  };

  @override
  Future<dynamic> get(String path, [Json query = const {}]) async {
    calls.add(path);
    if (path == 'UserViews') {
      return {
        'Items': [
          {'Id': 'lib', 'Name': 'Cinéma'},
        ],
      };
    }
    if (path == 'Items') {
      final start = query['startIndex'] as int;
      if (start > 0) {
        if (!paging.isCompleted) paging.complete();
        await pending.future;
        if (start == failedPage) throw const Failure('page inaccessible');
      }
      return {
        'TotalRecordCount': total,
        'Items': [
          for (int i = start; i < total && i < start + 300; i++) movie(i),
        ],
      };
    }
    if (path.startsWith('Items/')) {
      if (delayedItems.isNotEmpty) return delayedItems.removeAt(0).future;
      if (fail) throw const Failure('indisponible');
      return movie(int.parse(path.substring(6)));
    }
    return {'Items': []};
  }

  @override
  Future<dynamic> delete(String path, [Json query = const {}]) async {
    deletions.add(path);
    return {};
  }

  @override
  Future<dynamic> post(
    String path, {
    Object? data,
    Json query = const {},
  }) async {
    if (path == 'UserPlayedItems/0') played = true;
    return {};
  }
}

void main() {
  late _Library api;
  late ProviderContainer c;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    api = _Library();
    c = ProviderContainer(overrides: [apiProvider.overrideWithValue(api)]);
    addTearDown(c.dispose);
    addTearDown(api.close);
  });
  test(
    'Accueil utilisable pendant la pagination, index final ordonné',
    () async {
      api.total = 950;
      final loaded = c.read(shelfProvider.future);
      await api.paging.future;
      final first = c.read(homeSectionsProvider).valueOrNull;
      api.pending.complete();
      final result = await loaded;
      expect(first?.single.items.length, 300);
      expect(result.cards.keys, [for (int i = 0; i < 950; i++) '$i']);
      expect(
        c.read(homeSectionsProvider).requireValue.single.items,
        hasLength(950),
      );
    },
  );
  Future<void> visit(String id) async {
    final listener = c.listen(animeDetailProvider(id), (_, _) {});
    try {
      await c.read(animeDetailProvider(id).future);
    } finally {
      listener.close();
      await c.pump();
    }
  }

  test('Une fiche terminée conserve son statut dès le premier lot', () async {
    api.total = 650;
    api.played = true;
    final loaded = c.read(shelfProvider.future);
    await api.paging.future;
    final state = c.read(animeStateProvider('0')).valueOrNull;
    final card = c.read(cachedCardProvider('0')).valueOrNull;
    api.pending.complete();
    await loaded;
    expect(state?.status, WatchStatus.completed);
    expect(card?.displayTitle, 'Film 0');
  });

  test(
    'Une action sans confirmation ne peut pas effacer un suivi terminé',
    () async {
      api.played = true;
      await c.read(shelfProvider.future);
      final result = await c.read(setWatchStatusProvider)(
        '0',
        WatchStatus.watching,
      );
      expect(api.deletions, isEmpty);
      expect(result.isErr, isTrue);
    },
  );

  test(
    'Réouverture sans requête, erreurs non retenues et cache borné',
    () async {
      api.fail = true;
      await expectLater(visit('0'), throwsA(isA<Failure>()));
      api.fail = false;
      await visit('0');
      await visit('0');
      expect(api.calls, ['Items/0', 'Items/0']);
      for (int i = 1; i <= 16; i++) {
        await visit('$i');
      }
      await visit('0');
      expect(api.calls.where((p) => p == 'Items/0'), hasLength(3));
    },
  );
  test(
    'Écriture ciblée : suivi à jour, les autres fiches restent en mémoire',
    () async {
      await c.read(shelfProvider.future);
      await visit('0');
      await visit('1');
      api.calls.clear();
      await c.read(catalogRepositoryProvider).mark(['0'], true);
      await c.pump();
      expect((await c.read(shelfProvider.future)).states, contains('0'));
      await visit('1');
      expect(api.calls, ['Items/0']);
      expect(
        (await c.read(animeDetailProvider('0').future))
            .episodes
            .single
            .isCompleted,
        isTrue,
      );
    },
  );
  test(
    'Les nouvelles pages attendent le démarrage du lecteur, hors première page',
    () async {
      api.total = 1500;
      final loaded = c.read(shelfProvider.future);
      await api.paging.future;
      final resume = c.read(catalogRepositoryProvider).prioritizePlayback();
      api.pending.complete();
      await Future<void>.delayed(Duration.zero);
      final calls = api.calls.where((p) => p == 'Items').length;
      resume();
      expect((await loaded).cards, hasLength(1500));
      expect(calls, 4);
    },
  );
  test(
    'Une écriture pendant la pagination prime sur la première page',
    () async {
      api.total = 650;
      final loaded = c.read(shelfProvider.future);
      await api.paging.future;
      await c.read(catalogRepositoryProvider).mark(['0'], true);
      api.pending.complete();
      await loaded;
      await c.pump();
      expect(c.read(shelfProvider).requireValue.states, contains('0'));
      expect(api.calls.where((p) => p == 'UserViews'), hasLength(1));
    },
  );
  test(
    'Deux comptes, même identifiant : fiches et écritures isolées',
    () async {
      final second = _Library()
        ..userId = 'other'
        ..played = true;
      final other = ProviderContainer(
        overrides: [apiProvider.overrideWithValue(second)],
      );
      addTearDown(second.close);
      addTearDown(other.dispose);
      await visit('0');
      final detail = await other.read(animeDetailProvider('0').future);
      expect(detail.episodes.single.isCompleted, isTrue);
      expect(
        (await c.read(animeDetailProvider('0').future))
            .episodes
            .single
            .isCompleted,
        isFalse,
      );
      other.read(catalogRepositoryProvider).changed('0');
      await visit('0');
      expect(api.calls, ['Items/0']);
    },
  );
  test(
    'Un échec de page conserve un aperçu et interrompt les pages suivantes',
    () async {
      api.total = 2700;
      api.failedPage = 300;
      final loaded = c.read(shelfProvider.future);
      await api.paging.future;
      api.pending.complete();
      await expectLater(loaded, throwsA(isA<Failure>()));
      expect(
        c.read(homeSectionsProvider).requireValue.single.items,
        hasLength(300),
      );
      expect(api.calls.where((p) => p == 'Items'), hasLength(4));
      api.failedPage = null;
      c.invalidate(revisionProvider);
      expect((await c.read(shelfProvider.future)).cards, hasLength(2700));
    },
  );
  test('Un catalogue remplacé ne complète pas le nouvel index', () async {
    api.total = 3000;
    final first = c.read(shelfProvider.future);
    await api.paging.future;
    api.total = 2;
    api.played = true;
    c.invalidate(revisionProvider);
    final latest = await c.read(shelfProvider.future);
    api.pending.complete();
    await first;
    await c.pump();
    expect(latest.cards, hasLength(2));
    expect(c.read(shelfProvider).requireValue.states, contains('0'));
    expect(api.calls.where((p) => p == 'Items'), hasLength(5));
  });
  test(
    'La réponse la plus récente prime si deux lectures du suivi se croisent',
    () async {
      await c.read(shelfProvider.future);
      final old = Completer<Json>();
      api.delayedItems.add(old);
      final repo = c.read(catalogRepositoryProvider);
      repo.changed('0');
      await repo.mark(['0'], true);
      await c.pump();
      expect(c.read(shelfProvider).requireValue.states, contains('0'));
      api.played = false;
      old.complete(api.movie(0));
      await c.pump();
      expect(c.read(shelfProvider).requireValue.states, contains('0'));
    },
  );
}
