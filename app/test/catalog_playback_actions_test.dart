import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nyafin/core/di/providers.dart';
import 'package:nyafin/core/theme/app_theme.dart';
import 'package:nyafin/data/jellyfin_catalog.dart' show Shelf;
import 'package:nyafin/domain/entities/anime.dart';
import 'package:nyafin/domain/entities/episode.dart';
import 'package:nyafin/features/catalog/catalog_controller.dart';
import 'package:nyafin/features/catalog/catalog_screen.dart';
import 'package:nyafin/features/catalog/widgets/episode_tile.dart';
import 'package:nyafin/features/home/home_controller.dart';
import 'package:nyafin/jellyfin.dart';

void main() {
  for (final size in [const Size(390, 844), const Size(1280, 900)]) {
    Future<void> open(WidgetTester tester, {required bool movie}) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      final item = Anime(
        id: 'a',
        canonicalTitle: 'Lune',
        kind: movie ? 'movie' : 'tv',
        status: 'finished',
        seasons: const [
          AnimeSeasonInfo(seasonNumber: 1),
          AnimeSeasonInfo(seasonNumber: 2),
        ],
        episodes: [
          const Episode(
            id: '1',
            seasonNumber: 1,
            episodeNumber: 1,
            title: 'Départ',
          ),
          if (!movie)
            const Episode(
              id: '2',
              seasonNumber: 2,
              episodeNumber: 1,
              title: 'Retour au port',
            ),
        ],
      );
      const Shelf shelf = (cards: {}, states: {}, sections: [], viewing: {});
      var requests = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            profileKeyProvider.overrideWithValue('test'),
            apiProvider.overrideWithValue(
              Jellyfin(Uri.parse('http://localhost/'), 'test'),
            ),
            shelfProvider.overrideWith((_) async => shelf),
            heroTasteProvider.overrideWith(
              (ref) => HeroTasteController(
                null,
                ref.watch(catalogRepositoryProvider),
              ),
            ),
            animeDetailProvider('a').overrideWith((_) async => item),
            relatedProvider('a').overrideWith((_) async {
              requests++;
              return const [
                AnimeCard(
                  id: 'b',
                  canonicalTitle: 'Soleil',
                  kind: 'movie',
                  status: 'finished',
                ),
              ];
            }),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: const Scaffold(body: CatalogScreen(animeId: 'a')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(requests, movie ? 1 : 0);
    }

    testWidgets('Film : lecture directe et même univers ($size)', (
      tester,
    ) async {
      await open(tester, movie: true);
      expect(find.text('Lire le film'), findsOneWidget);
      expect(find.text('Dans le même univers'), findsOneWidget);
      expect(find.text('Soleil'), findsOneWidget);
      expect(find.text('Bande-annonce'), findsNothing);
      expect(find.text('Distribution'), findsNothing);
      expect(find.textContaining('Choisir la version'), findsNothing);
    });

    testWidgets('Série : vraies saisons et menu de lecture simple ($size)', (
      tester,
    ) async {
      await open(tester, movie: false);
      expect(find.text('Autres saisons'), findsNothing);
      await tester.tap(find.text('Saison 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Saison 2'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Retour au port'), findsOneWidget);
      expect(find.textContaining('VERSION'), findsNothing);
      expect(find.byTooltip('Choisir la version'), findsNothing);
      await tester.longPress(find.byType(EpisodeTile));
      await tester.pumpAndSettle();
      expect(find.text('Lire depuis le début'), findsOneWidget);
      expect(find.textContaining('Choisir la version'), findsNothing);
    });
  }
}
