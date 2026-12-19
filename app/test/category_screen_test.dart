import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nyafin/core/di/providers.dart';
import 'package:nyafin/core/router/app_router.dart';
import 'package:nyafin/core/theme/app_theme.dart';
import 'package:nyafin/data/jellyfin_catalog.dart';
import 'package:nyafin/domain/entities/continue_watching.dart';
import 'package:nyafin/features/catalog/menus/episode_menu.dart';
import 'package:nyafin/features/catalog/catalog_controller.dart';
import 'package:nyafin/features/home/home_controller.dart';
import 'package:nyafin/features/home/widgets/continue_watching_rail.dart';
import 'package:nyafin/features/home/widgets/hero_carousel.dart';
import 'package:nyafin/features/home/widgets/home_rail.dart';
import 'package:nyafin/features/home/widgets/resume_fan.dart';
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

  bool moreEpisodes = false;
  bool withNext = false;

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
    if (path == 'Shows/NextUp' && withNext) {
      return {
        'Items': [episode('f', 'Pluie'), episode('c', 'Nuages')],
      };
    }
    if (path == 'UserItems/Resume') {
      return {
        'Items': [
          episode('e', 'Vent'),
          episode('a', 'Horizon'),
          if (moreEpisodes) episode('c', 'Nuages'),
        ],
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
    expect(
      find
          .text(title)
          .evaluate()
          .where(
            (e) => e.findAncestorWidgetOfExactType<HeroCarousel>() == null,
          ),
      hasLength(1),
    );
    final rail = find.byType(ContinueWatchingContextMenu).first;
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
          tester.getSize(find.byType(HeroCarousel)).height,
          closeTo(screen.height * .74, 1),
        );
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

  testWidgets('Accueil mobile : les mêmes capsules que dans les catégories', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final api = _Mixed();
    addTearDown(api.close);
    final repo = JellyfinCatalog(api, 'test', () {});
    final cards = [repo.card(api.titles[0]), repo.card(api.titles[1])];
    final played = <String>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          continueWatchingProvider.overrideWith(
            (_) async => [repo.reading(api.episode('a', 'Horizon'))],
          ),
          for (final c in cards)
            animeStateProvider(c.id).overrideWithValue(const AsyncData(null)),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: ListView(
              children: [
                HeroCarousel(
                  items: cards,
                  interval: null,
                  onOpen: (_) {},
                  onPlay: (card) => played.add(card.id),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Reprendre'), findsOneWidget);
    expectCapsules(tester, 'Reprendre');
    final list = tester.widget<Text>(find.text('Ma liste'));
    final background = tester.element(find.text('Ma liste')).palette.canvas;
    final contrast =
        (background.computeLuminance() + .05) /
        (list.style!.color!.computeLuminance() + .05);
    expect(contrast, greaterThanOrEqualTo(4.5));
    await tester.tap(find.text('Reprendre'));
    await tester.drag(
      find.byWidgetPredicate(
        (w) =>
            w is ClayTappable && w.semanticLabel == 'Voir la fiche de Horizon',
      ),
      const Offset(-175, 0),
    );
    await tester.pumpAndSettle();
    expectCapsules(tester, 'Regarder');
    await tester.tap(find.text('Regarder'));
    expect(played, ['a', 'b']);
  });

  testWidgets(
    'Éventail : sélection directe, actualisation et reprise au clavier',
    (tester) async {
      final opened = <String>[];
      const Shelf empty = (cards: {}, states: {}, sections: [], viewing: {});
      Future<void> show(List<int> ids) async {
        final items = [
          for (final id in ids)
            ContinueWatchingItem(
              animeId: 'a$id',
              episodeId: 'e$id',
              animeTitle: 'Titre $id',
              seasonNumber: 1,
              episodeNumber: 3,
              progressSeconds: 60,
              updatedAt: DateTime.utc(2026),
            ),
        ];
        await tester.pumpWidget(
          ProviderScope(
            overrides: [shelfProvider.overrideWith((_) async => empty)],
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: Scaffold(
                body: ResumeFan(
                  title: 'Reprendre la lecture',
                  items: items,
                  cardWidth: 280,
                  cardHeight: 230,
                  imageUrl: (_) => null,
                  cardBuilder: (_, i) => ContinueCard(
                    item: items[i],
                    onResume: () => opened.add(items[i].episodeId),
                    onOpenAnime: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await show([0, 1, 2, 3, 4, 5]);
      final card = find.byType(ContinueCard);
      final center = tester.getCenter(card);
      await tester.tapAt(center + Offset(tester.getSize(card).width * .76, 0));
      await tester.pumpAndSettle();
      expect(find.text('Titre 2'), findsOneWidget);
      await show([2, 4, 5, 0]);
      expect(find.text('Titre 2'), findsOneWidget);
      expect(find.text('1 / 4'), findsOneWidget);
      Focus.of(
        tester.element(
          find.descendant(of: card, matching: find.byType(AnimatedScale)).first,
        ),
      ).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 110));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(opened, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(opened, ['e4']);
    },
  );

  for (final size in [const Size(360, 720), const Size(1360, 926)]) {
    testWidgets(
      'Accueil classique : deux rangées indépendantes avant les sorties ($size)',
      (tester) async {
        SharedPreferences.setMockInitialValues({'autoRotate': false});
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        final api = _Mixed()..withNext = true;
        addTearDown(api.close);
        final session = Session()
          ..api = api
          ..busy = false;
        await tester.pumpWidget(NyafinApp(session: session));
        await tester.pumpAndSettle();
        expect(find.byType(ResumeFan), findsNothing);
        Finder rail(String title) =>
            find.byWidgetPredicate((w) => w is HomeRail && w.title == title);
        final resume = rail('Continuer à regarder');
        final next = rail('À suivre');
        final latest = rail('Dernières sorties');
        expect(
          tester.getRect(resume).bottom,
          lessThanOrEqualTo(tester.getRect(next).top),
        );
        expect(
          tester.getRect(next).bottom,
          lessThanOrEqualTo(tester.getRect(latest).top),
        );
        for (final row in [resume, next]) {
          final cards = find.descendant(
            of: row,
            matching: find.byType(ContinueCard),
          );
          expect(cards, findsNWidgets(2));
          expect(
            tester.getTopLeft(cards.first).dy,
            tester.getTopLeft(cards.last).dy,
          );
          if (size.width < 600) {
            expect(
              tester.getSize(cards.first).width,
              closeTo(size.width * .62, .01),
            );
          }
        }
        final all = find.descendant(
          of: latest,
          matching: find.text('Voir tout'),
        );
        await Scrollable.ensureVisible(tester.element(all), alignment: .5);
        await tester.pumpAndSettle();
        await tester.tap(all);
        await tester.pumpAndSettle();
        final posters = find.byType(PosterCard);
        expect(tester.widget<PosterCard>(posters.first).card.id, 'c');
        if (size.width < 600) {
          await tester.drag(
            find.byType(CustomScrollView).last,
            const Offset(0, -450),
          );
          await tester.pumpAndSettle();
        }
        expect(tester.widget<PosterCard>(posters.last).card.id, 'b');
      },
    );
    testWidgets(
      'Catégories : pile mobile ou éventail PC, gestes et reprise filtrée ($size)',
      (tester) async {
        SharedPreferences.setMockInitialValues({'autoRotate': false});
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        final api = _Mixed()..moreEpisodes = true;
        addTearDown(api.close);
        final session = Session()
          ..api = api
          ..busy = false;
        await tester.pumpWidget(NyafinApp(session: session));
        await tester.pumpAndSettle();
        final menus = find.byType(ContinueWatchingContextMenu);
        final card = menus.first;
        String active() =>
            tester.widget<ContinueWatchingContextMenu>(card).item.episodeId;
        final phone = size.width < 600;
        Future<void> swipe(double dx) async {
          await tester.drag(
            card,
            Offset(dx, 0),
            kind: phone ? PointerDeviceKind.touch : PointerDeviceKind.mouse,
          );
          await tester.pumpAndSettle();
        }

        AppShell.navigate(
          tester.element(find.byType(AppShell)),
          '/home/category/anime',
        );
        await tester.pumpAndSettle();
        expect(find.text('1 / 2'), findsOneWidget);
        await Scrollable.ensureVisible(tester.element(card), alignment: .5);
        await tester.pumpAndSettle();
        final feature = find.byWidgetPredicate(
          (w) =>
              w is ClayTappable && w.semanticLabel == 'Voir la fiche de Soleil',
        );
        final frame = tester.getRect(feature);
        final film = find.descendant(
          of: feature,
          matching: find.text('Film · Aventure'),
        );
        if (phone) {
          expect(film, findsOneWidget);
          final image = tester.getRect(
            find.descendant(of: feature, matching: find.byType(SmartImage)),
          );
          final year = tester.getRect(
            find.descendant(of: feature, matching: find.text('2024')),
          );
          expect(image.contains(year.center), isTrue);
          expect(year.left, greaterThan(image.center.dx));
          expect(year.top, greaterThan(image.center.dy));
          expect(tester.getTopLeft(film).dy, greaterThan(image.bottom));
        } else {
          expect(film, findsNothing);
        }
        expect(tester.getRect(card).right, lessThan(frame.left));
        expect(
          frame.contains(Offset(frame.center.dx, tester.getCenter(card).dy)),
          isTrue,
        );
        expect(active(), 'a3');
        await tester.pump(const Duration(minutes: 2));
        await swipe(-27);
        expect(active(), 'a3');
        await swipe(124);
        expect(active(), 'c3');
        expect(tester.getRect(feature), frame);
        await tester.tap(find.byTooltip('Épisode suivant'));
        await tester.pumpAndSettle();
        expect(active(), 'a3');
        FocusNode focus() => Focus.of(
          tester.element(
            find
                .descendant(of: card, matching: find.byType(AnimatedScale))
                .first,
          ),
        );
        focus().requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        expect(active(), 'c3');
        expect(
          focus().hasFocus,
          isTrue,
          reason: 'La nouvelle carte doit garder le focus clavier',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pumpAndSettle();
        expect(active(), 'a3');
        if (phone) {
          expect(tester.getSize(card).aspectRatio, closeTo(16 / 9, .001));
          final before = tester.getCenter(card).dy;
          await tester.drag(card, const Offset(0, 85));
          await tester.pumpAndSettle();
          expect(tester.getCenter(card).dy, greaterThan(before));
          expect(active(), 'a3');
        }
        // Même à deux reprises, la voisine ne doit pas sauter d'un côté à
        // l'autre au premier pixel d'un geste interrompu.
        final images = find.descendant(
          of: find.byType(ResumeFan),
          matching: find.byType(SmartImage),
        );
        expect(images, findsNWidgets(2));
        final rear = images.first;
        final x = tester.getCenter(rear).dx;
        if (phone) {
          expect(x, closeTo(tester.getCenter(card).dx, .01));
          expect(
            tester.getTopLeft(rear).dy,
            lessThan(tester.getTopLeft(card).dy),
          );
          expect(
            find.descendant(
              of: find.byType(ResumeFan),
              matching: find.text('Horizon'),
            ),
            findsOneWidget,
          );
        }
        final finger = await tester.startGesture(tester.getCenter(card));
        await finger.moveBy(const Offset(20, 0));
        await finger.moveBy(const Offset(4, 0));
        await tester.pump();
        expect(tester.getCenter(rear).dx, closeTo(x, 10));
        await finger.moveBy(const Offset(105, 0));
        await tester.pump();
        await finger.cancel();
        await tester.pumpAndSettle();
        expect(active(), 'a3');
        await swipe(-120);
        expect(active(), 'c3');
        expectEdgeBar(tester, phone ? 'Reprendre' : 'Reprendre la lecture');
        if (phone) {
          await tester.longPress(card);
        } else {
          await tester.tap(card, buttons: kSecondaryMouseButton);
        }
        await tester.pumpAndSettle();
        expect(find.text('Lire depuis le début'), findsOneWidget);
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        expect(active(), 'c3');
        await swipe(-120);
        expect(active(), 'a3');
        await tester.tap(find.byTooltip('Voir tout · Reprendre la lecture'));
        await tester.pumpAndSettle();
        expect(menus, findsNWidgets(2));
        expect(find.text('Vent'), findsNothing);
      },
    );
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
    testWidgets('Autres titres : affiches défilantes ou grille PC ($size)', (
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
        expect(find.text('Série · Aventure'), findsOneWidget);
        final rail = find.byWidgetPredicate(
          (w) => w is HomeRail && w.title == 'Autres titres',
        );
        expect(tester.widget<HomeRail>(rail).itemCount, 6);
        final posters = find.descendant(
          of: rail,
          matching: find.byType(PosterCard),
        );
        final first = posters.first;
        expect(tester.widget<PosterCard>(first).card.id, 'b');
        final image = tester.getRect(
          find.descendant(of: first, matching: find.byType(SmartImage)),
        );
        expect(image.size.aspectRatio, closeTo(2 / 3, .001));
        expect(
          tester
              .getTopLeft(
                find.descendant(of: first, matching: find.text('Soleil')),
              )
              .dy,
          greaterThan(image.bottom),
        );
        expect(tester.getRect(posters.at(2)).right, lessThan(size.width));
        expect(tester.getRect(posters.at(3)).left, lessThan(size.width));
        expect(tester.getRect(posters.at(3)).right, greaterThan(size.width));
        await tester.ensureVisible(first);
        await tester.pumpAndSettle();
        await tester.drag(posters.at(2), const Offset(-320, 0));
        await tester.pumpAndSettle();
        expect(
          tester.getRect(posters.last).right,
          lessThanOrEqualTo(size.width),
        );
        await tester.tap(
          find.descendant(of: rail, matching: find.text('Voir tout')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Animés'), findsOneWidget);
        expect(rail, findsNothing);
        return;
      }
      final cards = tester
          .widgetList<ClayTappable>(
            find.byWidgetPredicate(
              (w) =>
                  w is ClayTappable &&
                  w.semanticLabel?.startsWith('Voir la fiche de ') == true,
            ),
          )
          .skip(1);
      final rects = cards.map((w) => tester.getRect(find.byWidget(w))).toList();
      expect(rects, hasLength(6));
      expect(rects.map((r) => r.width.round()).toSet(), hasLength(1));
      expect(rects.where((r) => r.top == rects.first.top), hasLength(3));
      expect(find.text('Série · Aventure'), findsNothing);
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
        final image = find
            .descendant(
              of: find.byType(ContinueWatchingContextMenu).first,
              matching: find.byType(SmartImage),
            )
            .first;
        expect(tester.getSize(image).width, closeTo(size.width * .62, .01));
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
        final single = find.byType(ContinueWatchingContextMenu);
        expect(tester.getSize(single).aspectRatio, closeTo(16 / 9, .001));
        expect(tester.getRect(single).right, lessThan(size.width / 2));
        expect(find.byType(ResumeFan), findsNothing);
      } else {
        expect(find.text('Reprendre · Ép. 3'), findsOneWidget);
      }
      expectEdgeBar(tester, phone ? 'Reprendre' : 'Reprendre la lecture');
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
      expect(
        find.text(phone ? 'Dernière sortie' : 'Dernières sorties'),
        findsOneWidget,
      );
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
