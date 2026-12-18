import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:nyafin/core/di/providers.dart';
import 'package:nyafin/core/router/app_router.dart';
import 'package:nyafin/features/catalog/catalog_controller.dart';
import 'package:nyafin/features/catalog/widgets/library_action.dart';
import 'package:nyafin/domain/entities/anime.dart';
import 'package:nyafin/core/theme/app_theme.dart';
import 'package:nyafin/features/profile/profile_screen.dart';
import 'package:nyafin/features/search/search_overlay.dart';
import 'package:nyafin/features/search/search_result_tile.dart';
import 'package:nyafin/data/repositories/local_settings.dart';
import 'package:nyafin/main.dart';
import 'package:nyafin/shared/widgets/app_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nyafin/jellyfin.dart';
import 'package:nyafin/session.dart';

class Library extends Jellyfin {
  Library() : super(Uri.parse('http://localhost/'), 'device') {
    server = 'Serveur maison';
    name = 'Léa';
    userId = 'lea';
  }
  bool favorite = false;
  int progress = 0;
  bool played = false;
  @override
  Future<dynamic> get(String path, [Json query = const {}]) async {
    final movie = {
      'Name': 'Lune',
      'Id': 'm',
      'Type': 'Movie',
      'RunTimeTicks': 54000000000,
      'UserData': {
        'IsFavorite': favorite,
        'PlaybackPositionTicks': progress,
        'Played': played,
      },
    };
    if (path == 'UserViews') {
      return {
        'Items': [
          {'Name': 'Mes animés', 'Id': 'a', 'CollectionType': 'mixed'},
          {'Name': 'Albums', 'Id': 'b', 'CollectionType': 'music'},
        ],
      };
    }
    if (path == 'Items/m') return movie;
    if (path == 'Users/Me') return {'Name': name};
    if (path == 'Items') {
      return {
        'Items': [movie],
        'TotalRecordCount': 1,
      };
    }
    return {'Items': []};
  }

  @override
  Future<dynamic> post(
    String path, {
    Object? data,
    Json query = const {},
  }) async {
    if (path == 'UserFavoriteItems/m') favorite = true;
    if (path == 'UserPlayedItems/m') played = true;
    return {};
  }

  @override
  Future<dynamic> delete(String path, [Json query = const {}]) async {
    if (path == 'UserPlayedItems/m') played = false;
    return {};
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  test('À voir explicite reste sélectionné après actualisation, même après une reprise', () async {
    final api = Library();
    final container = ProviderContainer(
      overrides: [sessionProvider.overrideWithValue(Session()..api = api)],
    );
    addTearDown(container.dispose);
    await container.read(addToLibraryProvider)('m');
    api.progress = 300000000;
    final repo = container.read(catalogRepositoryProvider);
    expect((await repo.shelf()).states['m']?.status, WatchStatus.watching);
    await container.read(setWatchStatusProvider)('m', WatchStatus.planToWatch);
    expect((await repo.shelf()).states['m']?.status, WatchStatus.planToWatch);
  });
  testWidgets(
    'Annuler le changement de statut préserve les lectures Jellyfin',
    (tester) async {
      final api = Library()..played = true;
      final container = ProviderContainer(
        overrides: [sessionProvider.overrideWithValue(Session()..api = api)],
      );
      addTearDown(container.dispose);
      final shelf = await container.read(shelfProvider.future);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: LibraryAction(
                animeId: 'm',
                state: shelf.states['m'],
                compact: true,
              ),
            ),
          ),
        ),
      );
      Future<void> change() async {
        await tester.tap(find.text('Terminé'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('En pause'));
        await tester.pumpAndSettle();
      }

      await change();
      expect(api.played, isTrue);
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(api.played, isTrue);
      await change();
      await tester.tap(find.text('Marquer non vu'));
      await tester.pumpAndSettle();
      expect(api.played, isFalse);
    },
  );
  test('Les réglages de lecture sont isolés par serveur et compte', () async {
    final first = LocalSettingsRepository('serveur1#lea');
    final second = LocalSettingsRepository('serveur2#lea');
    final otherUser = LocalSettingsRepository('serveur1#noe');
    await first.updatePlaybackPreferences(preferredLangs: ['vf']);
    final saved = (await LocalSettingsRepository(
      'serveur1#lea',
    ).getPreferences()).valueOrNull!;
    expect(saved.preferredLangs, ['vf']);
    for (final profile in [second, otherUser]) {
      expect((await profile.getPreferences()).valueOrNull!.preferredLangs, [
        'vostfr',
      ]);
    }
    await first.resetPreferences();
    expect((await first.getPreferences()).valueOrNull!.preferredLangs, [
      'vostfr',
    ]);
  });
  for (final size in [const Size(360, 720), const Size(1360, 820)]) {
    testWidgets('Bibliothèque mixte, détail et favori ($size)', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      final api = Library();
      final session = Session()
        ..api = api
        ..busy = false;
      await tester.pumpWidget(NyafinApp(session: session));
      Future<void> render() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump();
      }

      await render();
      expect(find.byType(AppShell), findsOneWidget);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AppShell)),
        listen: false,
      );
      expect(
        container.read(shelfProvider).requireValue.sections.single.title,
        'Mes animés',
      );
      final router = container.read(routerProvider);
      router.go('/browse');
      await render();
      expect(find.text('Genres'), findsOneWidget);
      expect(find.text('Mes animés'), findsWidgets);
      expect(find.text('Calendrier'), findsNothing);
      expect(find.text('Film · 90 min'), findsOneWidget);
      showSearchOverlay(tester.element(find.byType(AppShell)));
      await render();
      await tester.enterText(find.byType(EditableText), 'Lune');
      await render();
      await tester.tap(find.byType(SearchResultTile));
      await render();
      expect(router.state.uri.path, '/catalog/m');
      expect(find.text('Lune'), findsWidgets);
      await container.read(toggleFavoriteProvider)('m');
      await render();
      expect(api.favorite, isTrue);
      expect(
        container.read(animeStateProvider('m')).requireValue?.isFavorite,
        true,
      );
      router.go('/library');
      await render();
      expect(find.text('Lune'), findsWidgets);
      router.go('/profile');
      await render();
      expect(find.textContaining('Serveur maison'), findsWidgets);
      final history = find.text('Historique');
      await tester.scrollUntilVisible(
        history,
        240,
        scrollable: find
            .descendant(
              of: find.byType(ProfileScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await render();
      await tester.tap(history);
      await render();
      expect(find.byType(CloseButton), findsOneWidget);
      await tester.tap(find.byType(CloseButton));
      await render();
      router.go('/settings');
      await render();
      expect(find.text('Serveur Jellyfin'), findsWidgets);
      await tester.ensureVisible(find.text('Serveur Jellyfin').first);
      await tester.tap(find.text('Serveur Jellyfin').first);
      await render();
      await tester.tap(find.text('Changer de serveur'));
      await render();
      await render();
      expect(find.byKey(const Key('server')), findsOneWidget);
      expect(find.text('Se connecter'), findsOneWidget);
      await tester.tap(find.text('Se connecter'));
      await render();
      expect(find.text('Indiquez votre identifiant.'), findsOneWidget);
      final other = Library()
        ..name = 'Noé'
        ..userId = 'noe';
      session.api = other;
      session.clearError();
      await render();
      final otherContainer = ProviderScope.containerOf(
        tester.element(find.byType(AppShell)),
        listen: false,
      );
      expect(otherContainer.read(apiProvider).name, 'Noé');
      expect(otherContainer.read(shelfProvider).requireValue.states, isEmpty);
    });
  }
}
