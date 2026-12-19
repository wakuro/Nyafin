import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nyafin/core/router/app_router.dart';
import 'package:nyafin/core/theme/app_theme.dart';
import 'package:nyafin/data/jellyfin_catalog.dart';
import 'package:nyafin/features/catalog/catalog_controller.dart';
import 'package:nyafin/features/home/home_controller.dart';
import 'package:nyafin/features/home/widgets/hero_carousel.dart';
import 'package:nyafin/features/home/widgets/home_rail.dart';
import 'package:nyafin/jellyfin.dart';
import 'package:nyafin/main.dart';
import 'package:nyafin/session.dart';
import 'package:nyafin/shared/widgets/app_shell.dart';
import 'package:nyafin/shared/widgets/clay/clay_tappable.dart';
import 'package:nyafin/shared/widgets/media/artwork_scope.dart';
import 'package:nyafin/shared/widgets/media/media_logo.dart';
import 'package:nyafin/shared/widgets/media/poster_card.dart';
import 'package:nyafin/shared/widgets/media/smart_image.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Mixed extends Jellyfin {
  _Mixed() : super(Uri.parse('http://localhost/'), 'device');

  final titles = <Json>[
    {
      'Id': 'a',
      'Name': 'Horizon',
      'Type': 'Series',
      'Genres': ['Animation', 'Adventure'],
      'ProductionLocations': ['Japan'],
      'RecursiveItemCount': 28,
    },
    {
      'Id': 'b',
      'Name': 'Soleil',
      'PremiereDate': '2024-01-15T00:00:00Z',
      'DateCreated': '2026-03-01T00:00:00Z',
      'Type': 'Movie',
      'Tags': ['Anime'],
      'Genres': ['Adventure'],
    },
    {
      'Id': 'c',
      'Name': 'Nuages',
      'PremiereDate': '2024-08-03T00:00:00Z',
      'Type': 'Series',
      'Genres': ['Animé', 'Aventure'],
    },
    {
      'Id': 'd',
      'Name': 'Lune',
      'Type': 'Movie',
      'Genres': ['Animation', 'Adventure'],
    },
    {
      'Id': 'e',
      'Name': 'Vent',
      'Type': 'Series',
      'Genres': ['Animation', 'Adventure'],
    },
    {
      'Id': 'f',
      'Name': 'Pluie',
      'Type': 'Series',
      'ProductionLocations': ['Japon'],
    },
  ];
  Json episode(String series, String name) => {
    'SeriesId': series,
    'SeriesName': name,
    'Id': '${series}3',
    'Type': 'Episode',
    'IndexNumber': 3,
    'RunTimeTicks': 9000000000,
    'UserData': {'PlaybackPositionTicks': 3000000000},
  };

  @override
  Future<dynamic> get(String path, [Json query = const {}]) async {
    if (path == 'UserViews') {
      return {
        'Items': [
          {'Id': 'mix', 'Name': 'Vidéos', 'CollectionType': 'mixed'},
        ],
      };
    }
    if (path == 'UserItems/Resume') {
      return {
        'Items': [episode('e', 'Vent'), episode('a', 'Horizon')],
      };
    }
    if (path == 'Items' && query['isPlayed'] == true) {
      return {
        'Items': [titles[3], titles[1]],
      };
    }
    if (path == 'Items' || path.endsWith('/Similar')) return {'Items': titles};
    if (path == 'Items/d') {
      return {...titles[3], 'UserData': <String, dynamic>{}};
    }
    return {'Items': []};
  }
}

void main() {
  void expectEdgeBar(WidgetTester tester, String title) {
    final rail = find.byWidgetPredicate(
      (w) => w is HomeRail && w.title == title,
    );
    final image = find
        .descendant(of: rail, matching: find.byType(SmartImage))
        .first;
    final bar = find.descendant(
      of: rail,
      matching: find.byType(LinearProgressIndicator),
    );
    expect(bar, findsWidgets);
    final track = tester.getRect(bar.first);
    final frame = tester.getRect(image);
    expect(track, Rect.fromLTWH(frame.left, frame.bottom - 4, frame.width, 4));
    expect(
      tester.widget<LinearProgressIndicator>(bar.first).value,
      closeTo(1 / 3, .001),
    );
    expect(
      find.descendant(of: rail, matching: find.byType(CircleAvatar)),
      findsNothing,
    );
  }

  testWidgets(
    'Grand angle : seul le fond Jellyfin accompagne le logo sur mobile et bureau',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final api = _Mixed();
      addTearDown(api.close);
      final repo = JellyfinCatalog(api, 'test', () {});
      final cards = [
        for (final id in ['a', 'b'])
          repo.card({
            'Id': id,
            'Name': 'Horizon',
            'Type': 'Series',
            'ImageTags': {
              'Primary': 'poster',
              'Thumb': 'thumb',
              'Logo': 'title',
            },
            if (id == 'a') 'BackdropImageTags': ['scene'],
          }),
      ];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            continueWatchingProvider.overrideWith((_) async => []),
            for (final c in cards)
              animeStateProvider(c.id).overrideWithValue(const AsyncData(null)),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: ArtworkScope(
                server: Uri.parse('https://offline.invalid/'),
                headers: null,
                child: ListView(
                  children: [
                    HeroCarousel(
                      items: cards,
                      immersive: true,
                      interval: null,
                      onOpen: (_) {},
                      onPlay: (_) {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final image = find.byType(SmartImage);
      for (final screen in const [
        Size(1360, 926),
        Size(1920, 1080),
        Size(2560, 1440),
      ]) {
        tester.view.physicalSize = screen;
        await tester.pumpAndSettle();
        expect(
          tester
              .widgetList<SmartImage>(image)
              .where((w) => w.backdrop)
              .single
              .url,
          contains('/Images/Backdrop?'),
        );
        expect(
          tester.getRect(find.text('Regarder')).bottom,
          lessThan(screen.height),
        );
      }
      for (final screen in const [
        Size(360, 720),
        Size(412, 920),
        Size(390, 844),
      ]) {
        tester.view.physicalSize = screen;
        await tester.pumpAndSettle();
        final hero = tester.getSize(find.byType(HeroCarousel));
        expect(hero.height, closeTo(screen.height * .79, 1));
        expect(
          tester.getSize(image).height,
          closeTo(hero.height - screen.width * .34, 1),
        );
      }
      expect(
        tester.widget<SmartImage>(image).url,
        contains('/Images/Backdrop?'),
      );
      expect(
        tester.getRect(image).bottom,
        lessThan(tester.getRect(find.text('Regarder')).top),
      );
      expect(
        tester.widget<MediaLogo>(find.byType(MediaLogo)).width,
        closeTo(390 * .60, 1),
      );
      await tester.drag(find.byType(HeroCarousel), const Offset(-240, 0));
      await tester.pumpAndSettle();
      expect(image, findsNothing);
      expect(find.text('Horizon'), findsOneWidget);
      tester.view.physicalSize = const Size(1360, 926);
      await tester.pumpAndSettle();
      expect(
        find.byWidgetPredicate((w) => w is SmartImage && w.backdrop),
        findsNothing,
      );
    },
  );

  void expectCapsules(WidgetTester tester, String action) {
    Rect button(String label) => tester.getRect(
      find
          .ancestor(of: find.text(label), matching: find.byType(ClayTappable))
          .first,
    );
    final play = button(action);
    final list = button('Ma liste');
    expect(play.size, list.size);
    expect(play.height, greaterThanOrEqualTo(48));
    expect(play.top, list.top);
    expect(play.right, lessThan(list.left));
  }

  for (final size in [const Size(360, 720), const Size(1360, 926)]) {
    testWidgets(
      'Sans reprise, la nouveauté et le premier visuel sont distincts ($size)',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        final api = _Mixed();
        api.titles[0]['Genres'] = <String>[];
        final session = Session()
          ..api = api
          ..busy = false;
        await tester.pumpWidget(NyafinApp(session: session));
        await tester.pumpAndSettle();
        AppShell.navigate(
          tester.element(find.byType(AppShell)),
          '/home/category/anime',
        );
        await tester.pumpAndSettle();
        final hero = find.byType(HeroCarousel);
        expect(tester.widget<HeroCarousel>(hero).items.first.id, 'b');
        await tester.drag(hero, const Offset(0, -320));
        await tester.pumpAndSettle();
        expect(
          find.byWidgetPredicate(
            (w) =>
                w is ClayTappable &&
                w.semanticLabel == 'Voir la fiche de Nuages',
          ),
          findsOneWidget,
        );
      },
    );
    testWidgets(
      'Tous les animés en reprise : la grille reste accessible ($size)',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        final api = _Mixed();
        for (final i in [1, 2]) {
          api.titles[i]['Genres'] = <String>[];
          api.titles[i].remove('Tags');
        }
        final session = Session()
          ..api = api
          ..busy = false;
        await tester.pumpWidget(NyafinApp(session: session));
        await tester.pumpAndSettle();
        AppShell.navigate(
          tester.element(find.byType(AppShell)),
          '/home/category/anime',
        );
        await tester.pumpAndSettle();
        expect(find.text('Reprendre la lecture'), findsOneWidget);
        await tester.drag(find.byType(HeroCarousel), const Offset(0, -340));
        await tester.pumpAndSettle();
        expect(find.text('Tous les titres'), findsOneWidget);
        final all = find.byTooltip('Voir tout · Animés');
        expect(all, findsOneWidget);
        await tester.ensureVisible(all);
        await tester.pumpAndSettle();
        await tester.tap(all);
        await tester.pumpAndSettle();
        expect(tester.widget<PosterCard>(find.byType(PosterCard)).card.id, 'a');
      },
    );
    testWidgets('Sélection B : en-tête lisible et grille compacte ($size)', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      final api = _Mixed();
      for (var i = 0; i < 5; i++) {
        api.titles.add({
          'Id': 'extra$i',
          'Name': 'Bonus $i',
          'Type': 'Series',
          'Tags': ['Anime'],
        });
      }
      final session = Session()
        ..api = api
        ..busy = false;
      await tester.pumpWidget(NyafinApp(session: session));
      await tester.pumpAndSettle();
      AppShell.navigate(
        tester.element(find.byType(AppShell)),
        '/home/category/anime',
      );
      await tester.pumpAndSettle();
      final hero = find.byType(HeroCarousel);
      final position = Scrollable.of(tester.element(hero)).position;
      position.jumpTo(tester.getSize(hero).height - 20);
      await tester.pumpAndSettle();
      if (size.width < 600) {
        final title = find.text('Animés');
        final header = find
            .ancestor(of: title, matching: find.byType(DecoratedBox))
            .first;
        final decoration =
            tester.widget<DecoratedBox>(header).decoration as BoxDecoration;
        expect(decoration.gradient?.colors.map((c) => c.a), everyElement(1));
      } else {
        final cards = tester
            .widgetList<ClayTappable>(
              find.byWidgetPredicate(
                (w) =>
                    w is ClayTappable &&
                    w.semanticLabel?.startsWith('Voir la fiche de ') == true,
              ),
            )
            .skip(1);
        final rects = cards
            .map((w) => tester.getRect(find.byWidget(w)))
            .toList();
        expect(rects, hasLength(6));
        expect(rects.map((r) => r.width.round()).toSet(), hasLength(1));
        expect(rects.where((r) => r.top == rects.first.top), hasLength(3));
      }
    });
    testWidgets('Plein cadre, navigation et recommandations filtrées ($size)', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      final session = Session()
        ..api = _Mixed()
        ..busy = false;
      await tester.pumpWidget(NyafinApp(session: session));
      await tester.pumpAndSettle();
      final router = ProviderScope.containerOf(
        tester.element(find.byType(AppShell)),
        listen: false,
      ).read(routerProvider);
      final phone = size.width < 600;
      expect(find.text('Collection'), findsOneWidget);
      if (phone) {
        expect(find.text('Animés'), findsNothing);
        final rail = tester.widget<HomeRail>(
          find.byWidgetPredicate(
            (w) => w is HomeRail && w.title == 'Continuer à regarder',
          ),
        );
        expect(rail.itemWidth, closeTo(size.width * .62, .01));
        expect(find.text('Bibliothèque'), findsOneWidget);
        expect(find.text('Profil'), findsOneWidget);
      } else {
        expect(find.text('Ma bibliothèque'), findsOneWidget);
        expect(find.text('Séries'), findsOneWidget);
        expect(find.text('Films'), findsOneWidget);
      }
      expectEdgeBar(tester, 'Continuer à regarder');
      expect(find.text('Dernières sorties'), findsOneWidget);
      expect(find.textContaining('Parce que vous avez vu'), findsNothing);
      if (phone) {
        await tester.tap(find.text('Collection'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Animés').first);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/home/category/anime');
      if (phone) {
        expect(
          find.byWidgetPredicate(
            (w) =>
                w is Semantics &&
                w.properties.label == 'Navigation : Collection' &&
                w.properties.selected == true,
          ),
          findsOneWidget,
        );
        expect(find.byTooltip('Rechercher'), findsOneWidget);
      }
      if (phone) {
        expectCapsules(tester, 'Reprendre');
        final rail = tester.widget<HomeRail>(
          find.byWidgetPredicate(
            (w) => w is HomeRail && w.title == 'Reprendre la lecture',
          ),
        );
        expect(rail.itemWidth, 168);
        expect(rail.itemHeight, closeTo(168 * 9 / 16, .01));
      } else {
        expect(find.text('Reprendre · Ép. 3'), findsOneWidget);
      }
      expect(find.text('Reprendre la lecture'), findsOneWidget);
      expectEdgeBar(tester, 'Reprendre la lecture');
      expect(find.text('Vent'), findsNothing);
      final hero = find.byType(HeroCarousel);
      expect(
        tester.widget<HeroCarousel>(hero).items.map((c) => c.id),
        unorderedEquals(['a', 'b', 'c']),
      );
      expect(tester.getSize(hero).width, size.width);
      await tester.tap(find.byTooltip('Voir tout · Reprendre la lecture'));
      await tester.pumpAndSettle();
      expect(find.text('Vent'), findsNothing);
      expect(find.text('Horizon'), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      if (phone) {
        await tester.drag(hero, const Offset(-240, 0));
        await tester.pumpAndSettle();
        expectCapsules(tester, 'Regarder');
      }
      // La rangée suivante est sous le premier écran en grand format.
      await tester.drag(hero, const Offset(0, -320));
      await tester.pumpAndSettle();
      expect(find.text('Dernières sorties'), findsOneWidget);
      expect(find.text('Autres titres'), findsOneWidget);
      expect(find.textContaining('Parce que vous avez vu'), findsNothing);
      expect(
        tester.getTopLeft(find.text('Nuages').last).dy,
        lessThan(tester.getTopLeft(find.text('Autres titres')).dy),
      );
      final all = find.byTooltip('Voir tout · Animés');
      await Scrollable.ensureVisible(tester.element(all), alignment: .5);
      await tester.pumpAndSettle();
      await tester.tap(all);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/home/category/anime_all');
      final ids = <String>{};
      for (var i = 0; i < 6; i++) {
        ids.addAll(
          tester
              .widgetList<PosterCard>(find.byType(PosterCard))
              .map((w) => w.card.id),
        );
        if (ids.length >= 3) break;
        await tester.drag(
          find.byType(CustomScrollView).last,
          const Offset(0, -400),
        );
        await tester.pumpAndSettle();
      }
      expect(ids.toList(), ['c', 'b', 'a']);
      router.pop();
      await tester.pumpAndSettle();
      if (phone) {
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/browse');
      }
      await tester.tap(find.text('Séries').first);
      await tester.pumpAndSettle();
      expect(
        tester.widget<HeroCarousel>(hero).items.map((c) => c.id),
        unorderedEquals(['e', 'f']),
      );
      if (phone) {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/browse');
      }
      await tester.tap(find.text('Films').first);
      await tester.pumpAndSettle();
      expect(tester.widget<HeroCarousel>(hero).items.single.id, 'd');
      expect(find.text('Regarder'), findsOneWidget);
      expect(find.text('Reprendre la lecture'), findsNothing);
      expect(find.textContaining('Parce que vous avez vu'), findsNothing);
      if (phone) {
        expectCapsules(tester, 'Regarder');
        await tester.tap(find.text('Ma liste'));
        await tester.pumpAndSettle();
        expect(find.text('Ajouté à ma liste.'), findsOneWidget);
        expect(
          find.descendant(of: hero, matching: find.byIcon(Icons.check_rounded)),
          findsOneWidget,
        );
        await tester.tap(find.text('Annuler'));
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: hero,
            matching: find.byIcon(Icons.bookmark_outline_rounded),
          ),
          findsOneWidget,
        );
        expect(router.state.uri.path, '/home/category/movies');
      }
    });
    testWidgets('Collection : filtres, bibliothèque mixte et A–Z ($size)', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      final session = Session()
        ..api = _Mixed()
        ..busy = false;
      await tester.pumpWidget(NyafinApp(session: session));
      await tester.pumpAndSettle();
      Future<void> tap(String label) async {
        final target = find.text(label).first;
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap('Collection');
      expect(find.text('Collection'), findsNWidgets(size.width < 600 ? 1 : 2));
      expect(find.text('Explorer'), findsOneWidget);
      if (size.width < 600) {
        await tester.drag(find.text('Séries').first, const Offset(-265, 0));
        await tester.pumpAndSettle();
      }
      expect(find.text('Vidéos'), findsWidgets);
      await tap('Vidéos');
      expect(tester.widget<HomeRail>(find.byType(HomeRail)).itemCount, 6);
      await tap('Genres');
      await tap('Aventure');
      Future<List<String>> titles() async {
        // La grille mobile ne construit les dernières lignes qu'au défilement.
        final found = <String>{};
        void collect() => found.addAll(
          tester
              .widgetList<PosterCard>(find.byType(PosterCard))
              .map((w) => w.card.displayTitle),
        );
        collect();
        if (size.width < 600) {
          await tester.drag(
            find.byType(CustomScrollView),
            const Offset(0, -510),
          );
          await tester.pumpAndSettle();
          collect();
          await tester.drag(
            find.byType(CustomScrollView),
            const Offset(0, 700),
          );
          await tester.pumpAndSettle();
        }
        return found.toList();
      }

      expect(await titles(), ['Horizon', 'Lune', 'Nuages', 'Soleil', 'Vent']);
      await tap('A–Z');
      expect(await titles(), [
        'Horizon',
        'Lune',
        'Nuages',
        'Pluie',
        'Soleil',
        'Vent',
      ]);
      await tap('L');
      expect(tester.widget<PosterCard>(find.byType(PosterCard)).card.id, 'd');
      await tap('Bibliothèques');
      expect(find.text('Explorer'), findsOneWidget);
    });
  }
}
