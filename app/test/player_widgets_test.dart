import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:nyafin/core/theme/app_theme.dart';
import 'package:nyafin/domain/entities/episode.dart';
import 'package:nyafin/features/player/widgets/episode_panel.dart';
import 'package:nyafin/features/player/widgets/language_panel.dart';
import 'package:nyafin/features/player/widgets/player_controls.dart';
import 'package:nyafin/jellyfin.dart';
import 'package:nyafin/playback.dart';

class _Playback extends Fake implements Playback {
  @override
  int? audio = 4;
  @override
  int? subtitle = 13;
  @override
  List<Json> tracks(String type) => switch (type) {
    'Audio' => [
      {'Index': 4, 'Language': 'jpn'},
      {'Index': 9, 'Language': 'fra'},
    ],
    'Subtitle' => [
      {'Index': 13, 'DisplayTitle': 'Français', 'IsExternal': true},
      {'Index': 18, 'Language': 'eng'},
    ],
    _ => throw ArgumentError(type),
  };
}

class _Streams extends Fake implements PlayerStream {
  @override
  final playing = const Stream<bool>.empty();
  @override
  final position = const Stream<Duration>.empty();
  @override
  final duration = const Stream<Duration>.empty();
  @override
  final buffer = const Stream<Duration>.empty();
  final volumes = StreamController<double>.broadcast();
  @override
  Stream<double> get volume => volumes.stream;
}

class _Player extends Fake implements Player {
  @override
  final _Streams stream = _Streams();
  @override
  PlayerState state = const PlayerState(
    position: Duration(minutes: 9, seconds: 32),
    duration: Duration(minutes: 24),
    playing: true,
    volume: 65,
  );

  @override
  Future<void> playOrPause() async {
    state = state.copyWith(playing: !state.playing);
  }

  @override
  Future<void> setVolume(double volume) async {
    state = state.copyWith(volume: volume);
    stream.volumes.add(volume);
  }
}

const phone = Size(862, 400);
const desktop = Size(1200, 675);

Widget panel(bool mobile, Widget child) => Stack(
  fit: StackFit.expand,
  children: [
    Positioned(
      top: 12,
      left: mobile ? 12 : 32,
      right: mobile ? 12 : 32,
      bottom: PlayerControls.panelBottom(mobile),
      child: Align(
        alignment: child is LanguagePanel
            ? Alignment.bottomRight
            : Alignment.bottomCenter,
        child: child,
      ),
    ),
  ],
);

Future<void> showWidget(
  WidgetTester tester,
  Size size,
  Widget child, {
  double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: MediaQuery(
        data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
        child: Scaffold(body: child),
      ),
    ),
  );
}

void main() {
  late _Player player;
  setUp(() => player = _Player());
  tearDown(() => player.stream.volumes.close());

  for (final size in [phone, desktop]) {
    final mobile = size == phone;
    testWidgets(
      'Commandes sur une ligne : lecture, son, temps et actions $size',
      (tester) async {
        final actions = <String>[];
        Duration? seek;
        await showWidget(
          tester,
          size,
          PlayerControls(
            player: player,
            title: 'Frieren',
            subtitle: 'S01 É03 · La magie meurtrière',
            visible: true,
            mobile: mobile,
            onBack: () => actions.add('retour'),
            onSeek: (d) => seek = d,
            onToggleLanguages: () => actions.add('langues'),
            onEpisodes: () => actions.add('épisodes'),
            onToggleFullScreen: () => actions.add('plein écran'),
          ),
        );
        final pause = find.byIcon(Icons.pause_rounded);
        final sound = find.byIcon(Icons.volume_up_rounded);
        final episodes = find.byTooltip('Épisodes');
        final languages = find.byIcon(Icons.subtitles_outlined);
        final fullScreen = find.byIcon(Icons.fullscreen_rounded);
        final row = [
          pause,
          sound,
          find.text('09:32'),
          find.byType(Slider),
          find.text('24:00'),
          episodes,
          languages,
          fullScreen,
        ];
        double x = 0;
        for (final item in row) {
          final center = tester.getCenter(item);
          expect(center.dy, closeTo(size.height - (mobile ? 32 : 44), 1));
          expect(center.dx, greaterThan(x));
          x = center.dx;
        }
        expect(
          tester.getCenter(find.text('Frieren')).dy,
          tester.getCenter(find.text('S1 É3')).dy,
        );
        await tester.tap(pause);
        expect(player.state.playing, isFalse);
        await tester.tap(sound);
        await tester.pump();
        expect(player.state.volume, 0);
        await tester.tap(find.byIcon(Icons.volume_off_rounded));
        expect(player.state.volume, 65);
        await tester.tap(find.byType(Slider));
        expect(seek?.inSeconds, closeTo(720, 1));
        for (final button in [
          episodes,
          languages,
          fullScreen,
          find.byIcon(Icons.arrow_back_rounded),
        ]) {
          await tester.tap(button);
        }
        expect(actions, ['épisodes', 'langues', 'plein écran', 'retour']);
      },
    );

    testWidgets('Saut discret actif sans les commandes $size', (tester) async {
      var skips = 0;
      final label = mobile ? 'Passer l’intro' : 'Passer le générique';
      await showWidget(
        tester,
        size,
        PlayerControls(
          player: player,
          title: 'Frieren',
          subtitle: 'S1 É3',
          visible: false,
          mobile: mobile,
          onBack: () {},
          onSeek: (_) {},
          onToggleLanguages: () {},
          skipLabel: label,
          skipProgress: .7,
          onSkip: () => skips++,
        ),
      );
      expect(find.byIcon(Icons.pause_rounded).hitTestable(), findsNothing);
      final ring = find.byType(CircularProgressIndicator);
      expect(tester.widget<CircularProgressIndicator>(ring).value, .7);
      expect(
        tester.getCenter(ring).dy,
        closeTo(size.height - (mobile ? 56 : 75), 1),
      );
      await tester.tap(find.text(label));
      expect(skips, 1);
    });

    testWidgets('Deux colonnes de langues et indices Jellyfin $size', (
      tester,
    ) async {
      final choices = <(String, int)>[];
      var closed = false;
      await showWidget(
        tester,
        size,
        panel(
          mobile,
          LanguagePanel(
            play: _Playback(),
            onTrack: (type, index) => choices.add((type, index)),
            onClose: () => closed = true,
          ),
        ),
      );
      expect(
        tester.getCenter(find.text('Audio')).dy,
        tester.getCenter(find.text('Sous-titres')).dy,
      );
      expect(find.byIcon(Icons.check_rounded), findsNWidgets(2));
      expect(find.textContaining('qualité'), findsNothing);
      expect(find.text('Japonais'), findsOneWidget);
      await tester.tap(find.text('Français').first);
      await tester.tap(find.text('Anglais'));
      await tester.tap(find.text('Sans'));
      expect(choices, [('Audio', 9), ('Subtitle', 18), ('Subtitle', -1)]);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      expect(closed, isTrue);
    });

    testWidgets(
      'Galerie centrée sur la lecture et choix d’un autre épisode $size',
      (tester) async {
        final episodes = List.generate(
          28,
          (i) => Episode(
            id: '$i',
            seasonNumber: 2,
            episodeNumber: i + 1,
            title: 'Title',
            titleFr: 'Titre $i',
            progressSeconds: i == 22 ? 60 : null,
            durationSeconds: 240,
          ),
        );
        Episode? selection;
        var closed = false;
        await showWidget(
          tester,
          size,
          panel(
            mobile,
            EpisodePanel(
              episodes: episodes,
              currentId: '22',
              onSelect: (e) => selection = e,
              onClose: () => closed = true,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Saison 2'), findsOneWidget);
        expect(find.text('23 / 28'), findsOneWidget);
        expect(find.text('Titre 22').hitTestable(), findsOneWidget);
        expect(
          tester
              .widget<LinearProgressIndicator>(
                find.byType(LinearProgressIndicator),
              )
              .value,
          .25,
        );
        await tester.tap(find.text('Titre 22'));
        expect(closed, isTrue);
        expect(selection, isNull);
        await tester.scrollUntilVisible(
          find.text('Titre 27'),
          300,
          maxScrolls: 5,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Titre 27'));
        expect(selection, episodes.last);
      },
    );
  }

  testWidgets(
    'Une longue saison s’ouvre sur la sélection et respecte la géométrie V2',
    (tester) async {
      await showWidget(
        tester,
        desktop,
        panel(
          false,
          EpisodePanel(
            episodes: List.generate(
              600,
              (i) => Episode(
                id: '$i',
                seasonNumber: 1,
                episodeNumber: i + 1,
                thumbnailUrl: '',
                title: 'E$i',
              ),
            ),
            currentId: '596',
            onSelect: (_) {},
            onClose: () {},
          ),
        ),
      );
      expect(find.text('E596').hitTestable(), findsOneWidget);
      expect(tester.getSize(find.byType(EpisodePanel)), const Size(979, 225));
      expect(tester.getTopLeft(find.text('Saison 1')).dx, closeTo(130, 1));
      expect(tester.getTopRight(find.text('597 / 600')).dx, closeTo(1069, 2));
    },
  );

  testWidgets(
    'Portrait étroit et texte agrandi : commandes et panneaux accessibles',
    (tester) async {
      const size = Size(320, 640);
      await showWidget(
        tester,
        size,
        PlayerControls(
          player: player,
          title: 'Un titre vraiment long',
          subtitle: 'S14 É24',
          visible: true,
          mobile: true,
          onBack: () {},
          onSeek: (_) {},
          onToggleLanguages: () {},
          onEpisodes: () {},
          onToggleFullScreen: () {},
          skipLabel: 'Passer le générique',
          onSkip: () {},
        ),
        scale: 2,
      );
      expect(find.byType(Slider).hitTestable(), findsOneWidget);
      expect(find.byTooltip('Épisodes').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await showWidget(
        tester,
        size,
        panel(
          true,
          LanguagePanel(play: _Playback(), onTrack: (_, _) {}, onClose: () {}),
        ),
        scale: 2,
      );
      expect(find.text('Sans').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await showWidget(
        tester,
        size,
        panel(
          true,
          EpisodePanel(
            episodes: const [
              Episode(id: '1', seasonNumber: 10, episodeNumber: 13),
            ],
            currentId: '1',
            onSelect: (_) {},
            onClose: () {},
          ),
        ),
        scale: 2,
      );
      expect(find.text('Épisode 13').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
