import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:nyafin/core/platform/window_mode.dart';
import 'package:nyafin/jellyfin.dart';
import 'package:nyafin/playback.dart';
import 'package:nyafin/features/player/widgets/source_panel.dart';
import 'package:nyafin/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

class Server extends Jellyfin {
  Server() : super(Uri.parse('https://host/jf/'), 'd');
  final reports = <String>[];
  final bodies = <Json>[];
  final negotiations = <Json>[];
  @override
  Future<dynamic> post(
    String path, {
    Object? data,
    Json query = const {},
  }) async {
    if (path.endsWith('PlaybackInfo')) {
      negotiations.add(data as Json);
      return {
        'PlaySessionId': 'p',
        'MediaSources': [
          {'Id': 'unsupported', 'SupportsDirectPlay': false},
          {
            'Id': 's',
            'SupportsDirectPlay': true,
            'TranscodingUrl': '/Videos/m/master.m3u8?x=1',
          },
          {
            'Id': 'hd',
            'SupportsDirectPlay': true,
            'TranscodingUrl': '/Videos/m/hd.m3u8',
          },
        ],
      };
    }
    reports.add(path);
    bodies.add(data as Json);
    return null;
  }
}

void main() {
  test('Une version automatique incompatible laisse Jellyfin en proposer une autre', () async {
    final api = Server();
    final play = await Playback.open(
      api,
      'm',
      300000000,
      sourceId: 'unsupported',
      audio: 7,
      subtitle: 8,
      automatic: true,
    );
    expect(play.source['Id'], 's');
    expect(play.start.inSeconds, 30);
    expect(api.negotiations.last.keys, isNot(contains('MediaSourceId')));
    expect(play.audio, isNull);
    expect(play.subtitle, isNull);
    await expectLater(
      Playback.open(api, 'm', 0, sourceId: 'unsupported'),
      throwsA(isA<Failure>()),
    );
  });
  test('VOSTFR exige des sous-titres français complets, sinon VF', () {
    final streams = <Json>[
      {'Type': 'Audio', 'Language': 'jpn', 'Index': 1},
      {'Type': 'Audio', 'Language': 'fra', 'Index': 2},
      {'Type': 'Subtitle', 'Language': 'fra', 'Index': 3, 'IsForced': true},
    ];
    expect(preferredTracks(streams, vf: false), (audio: 2, subtitle: -1));
    streams.add({'Type': 'Subtitle', 'Language': 'fre', 'Index': 4});
    expect(preferredTracks(streams, vf: false), (audio: 1, subtitle: 4));
    expect(preferredTracks(streams, vf: true), (audio: 2, subtitle: -1));
    streams.removeAt(1);
    expect(preferredTracks(streams, vf: true), (audio: 1, subtitle: 4));
  });
  testWidgets('Choisir une autre version même sans flux ouvert', (
    tester,
  ) async {
    String? selected;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: SourcePanel(
            play: null,
            rows: const [
              {'Id': 'hd', 'Name': 'HD'},
            ],
            onClose: () {},
            onVersion: (row) => selected = row['Id'],
            onTrack: (_, _) {},
            onTranscode: () {},
          ),
        ),
      ),
    );
    expect(find.text('Audio'), findsNothing);
    await tester.tap(find.text('HD'));
    expect(selected, 'hd');
  });
  test('Le choix de version prime aussi en HLS', () async {
    final api = Server();
    for (final hls in [false, true]) {
      final play = await Playback.open(
        api,
        'm',
        0,
        sourceId: 'hd',
        transcode: hls,
      );
      expect(play.source['Id'], 'hd');
    }
  });
  testWidgets('Le plein écran Windows restaure la fenêtre à la fermeture', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    var full = false;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('anima/window'),
      (call) async {
        if (call.method == 'isFullScreen') return full;
        full = call.arguments['fullScreen'];
        return null;
      },
    );
    try {
      final mode = PlayerFullScreen(const MethodChannelWindowMode());
      await mode.remember();
      await mode.toggle();
      expect(full, true);
      await mode.restore();
      expect(full, false);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
  test('Lecture directe, reprise et ordre des rapports', () async {
    final api = Server();
    final play = await Playback.open(api, 'm', 300000000);
    expect(play.url.path, '/jf/Videos/m/stream');
    expect(play.start.inSeconds, 30);
    await play.report('Playing', play.start, false);
    await play.report('Progress', const Duration(seconds: 44), true);
    await play.report('Stopped', const Duration(seconds: 45), true);
    expect(api.reports, [
      'Sessions/Playing',
      'Sessions/Playing/Progress',
      'Sessions/Playing/Stopped',
    ]);
    expect(api.bodies[1]['IsPaused'], true);
    expect(api.bodies.last['PositionTicks'], 450000000);
    expect(api.bodies.last['MediaSourceId'], 's');
    expect(api.bodies.last['PlaySessionId'], 'p');
  });
  test('HLS conserve le préfixe et les paramètres Jellyfin', () async {
    final api = Server();
    final play = await Playback.open(api, 'm', 0, transcode: true);
    expect(play.url.toString(), 'https://host/jf/Videos/m/master.m3u8?x=1');
    expect(play.method, 'Transcode');
    expect(
      () => streamUri(api.base, 'https://other.invalid/a'),
      throwsA(isA<Failure>()),
    );
  });
}
