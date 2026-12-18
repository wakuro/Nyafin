import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nyafin/core/di/providers.dart';
import 'package:nyafin/core/theme/app_theme.dart';
import 'package:nyafin/data/jellyfin_catalog.dart' show Shelf;
import 'package:nyafin/domain/entities/continue_watching.dart';
import 'package:nyafin/features/catalog/catalog_controller.dart';
import 'package:nyafin/features/catalog/catalog_screen.dart';
import 'package:nyafin/features/home/home_controller.dart';
import 'package:nyafin/jellyfin.dart';
import 'package:nyafin/shared/widgets/app_shell.dart';

class _Server extends Jellyfin {
  _Server(this.movie, this.anime)
    : super(Uri.parse('https://localhost/jf/'), 'test');
  final bool movie, anime;
  int requests = 0;
  bool missing = false;

  @override
  Future<dynamic> get(String path, [Json query = const {}]) async {
    switch (path) {
      case 'Items/a':
        return {
          'Id': 'a',
          'Name': 'Lune',
          'Type': movie ? 'Movie' : 'Series',
          'Overview': 'Un voyage sur la Lune.',
          'Genres': [if (anime) 'Animé', 'Adventure'],
          'People': [
            {'Name': 'Lou Durand', 'Type': 'Director'},
            {'Name': 'Sam Martin', 'Role': 'Éli', 'Type': 'Actor'},
            for (var i = 0; i < 15; i++)
              {'Name': 'Artiste $i', 'Type': 'Actor'},
          ],
          'LocalTrailerCount': 1,
        };
      case 'Shows/a/Episodes':
        return {
          'Items': [
            {
              'Id': 'b',
              'Name': 'Le départ',
              'IndexNumber': 1,
              'Overview': 'Les préparatifs du voyage.',
              'RunTimeTicks': 14400000000,
            },
            {
              'Id': 'c',
              'Name': 'Retour',
              'IndexNumber': 1,
              'ParentIndexNumber': 2,
            },
          ],
          'TotalRecordCount': 2,
        };
      case 'Items/a/LocalTrailers':
        requests++;
        return [
          if (!missing)
            {'Id': '123456781234123412341234567890ab', 'Type': 'Trailer'},
        ];
      default:
        throw StateError(path);
    }
  }
}

Future<void> _open(WidgetTester tester, Size size, _Server api) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    routes: [
      ShellRoute(
        builder: (_, _, child) => AppShell(child: child),
        routes: [
          GoRoute(
            path: '/catalog/a',
            builder: (_, _) => const CatalogScreen(animeId: 'a'),
          ),
        ],
      ),
      GoRoute(
        path: '/player/:id',
        builder: (_, state) => Scaffold(body: Text(state.uri.toString())),
      ),
    ],
    initialLocation: '/catalog/a',
  );
  addTearDown(router.dispose);
  const Shelf empty = (cards: {}, states: {}, sections: [], viewing: {});
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        profileKeyProvider.overrideWithValue('test'),
        authStateProvider.overrideWithValue(false),
        apiProvider.overrideWithValue(api),
        shelfProvider.overrideWith((_) async => empty),
        continueWatchingProvider.overrideWith(
          (_) async => [
            ContinueWatchingItem(
              animeId: 'a',
              episodeId: 'b',
              animeTitle: 'Lune',
              seasonNumber: 1,
              episodeNumber: 1,
              progressSeconds: 60,
              updatedAt: DateTime.utc(2026),
            ),
          ],
        ),
        heroTasteProvider.overrideWith(
          (ref) =>
              HeroTasteController(null, ref.watch(catalogRepositoryProvider)),
        ),
        relatedProvider('a').overrideWith((_) async => []),
      ],
      child: MaterialApp.router(theme: AppTheme.dark(), routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  await ProviderScope.containerOf(
    tester.element(find.byType(CatalogScreen)),
    listen: false,
  ).read(continueWatchingProvider.future);
}

void main() {
  testWidgets(
    'Le menu de la fiche respecte la saison sélectionnée malgré la reprise globale',
    (tester) async {
      await _open(tester, const Size(1280, 900), _Server(false, false));
      await tester.tap(find.text('Saison 2'));
      await tester.pumpAndSettle();
      expect(find.text('Lire S02 É01'), findsOneWidget);
      await tester.longPress(find.text('Lune'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining(RegExp(r'^(Lire|Reprendre)$')));
      await tester.pumpAndSettle();
      expect(find.text('/player/c?animeId=a'), findsOneWidget);
    },
  );
  testWidgets(
    'Sur mobile, passer de la liste compacte aux détails puis au rail',
    (tester) async {
      await _open(tester, const Size(390, 844), _Server(false, false));
      expect(find.text('Les préparatifs du voyage.'), findsNothing);
      for (final mode in ['Détails', 'Carrousel', 'Liste compacte']) {
        final trigger = find.text('1 épisode').first;
        await tester.ensureVisible(trigger);
        await tester.tap(trigger);
        await tester.pumpAndSettle();
        await tester.tap(find.text(mode));
        await tester.pumpAndSettle();
        expect(
          find.text('Les préparatifs du voyage.'),
          mode == 'Détails' ? findsOneWidget : findsNothing,
        );
        expect(
          find.text('1. Le départ'),
          mode == 'Carrousel' ? findsOneWidget : findsNothing,
        );
      }
    },
  );
  for (final size in [const Size(390, 844), const Size(1280, 900)]) {
    for (final (movie, anime) in [
      (true, false),
      (false, true),
      (false, false),
    ]) {
      testWidgets(
        'Panorama $size film=$movie animé=$anime : réalisation, distribution et lecture locale',
        (tester) async {
          final api = _Server(movie, anime);
          await _open(tester, size, api);
          expect(api.requests, 0);
          if (size.width < 600) {
            expect(find.text('Collection'), findsOneWidget);
            expect(find.byTooltip('Rechercher'), findsOneWidget);
          }
          expect(find.text('Bande-annonce'), findsOneWidget);
          expect(find.text('Lou Durand'), findsOneWidget);
          expect(
            find.text(anime ? 'Personnages et voix' : 'Distribution'),
            findsOneWidget,
          );
          expect(find.text('Éli'), findsOneWidget);
          expect(
            tester.getTopLeft(find.text('Éli')).dy,
            greaterThan(tester.getTopLeft(find.text('Lou Durand')).dy),
          );
          await Scrollable.ensureVisible(
            tester.element(find.text('Sam Martin')),
            alignment: .5,
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('Sam Martin'));
          await tester.pumpAndSettle();
          expect(
            find.descendant(
              of: find.byType(Dialog),
              matching: find.text('Sam Martin'),
            ),
            findsOneWidget,
          );
          await tester.tap(find.byTooltip('Fermer'));
          await tester.pumpAndSettle();
          // La barre flottante recouvre le haut de la fenêtre sur bureau.
          await Scrollable.ensureVisible(
            tester.element(find.text('Bande-annonce')),
            alignment: .5,
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('Bande-annonce'));
          await tester.pumpAndSettle();
          expect(api.requests, 1);
          expect(
            find.text('/player/123456781234123412341234567890ab?restart=1'),
            findsOneWidget,
          );
        },
      );
    }
  }
  testWidgets('Une bande-annonce retirée laisse la fiche utilisable', (
    tester,
  ) async {
    await _open(
      tester,
      const Size(320, 568),
      _Server(true, false)..missing = true,
    );
    await tester.tap(find.text('Bande-annonce'));
    await tester.pumpAndSettle();
    expect(find.text('Bande-annonce indisponible.'), findsOneWidget);
    expect(find.text('Lire le film'), findsOneWidget);
  });
}
