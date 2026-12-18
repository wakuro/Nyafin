import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:nyafin/features/player/open_media.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:nyafin/core/platform/window_mode.dart';
import 'package:nyafin/jellyfin.dart';
import 'package:nyafin/playback.dart';
import 'package:nyafin/features/player/skip_segments.dart';

class Server extends Jellyfin {
  Server() : super(Uri.parse('https://host/jf/'), 'd');
  final reports = <String>[];
  final bodies = <Json>[];
  final negotiations = <Json>[];
  Completer<void>? stopped;
  List<Json>? sources;
  @override
  Future<dynamic> get(String path, [Json query = const {}]) async {
    await Future<void>.delayed(Duration.zero);
    expect(negotiations, isNotEmpty, reason: 'Ne pas attendre la fiche');
    return {
      'Id': 'm',
      'UserData': {'PlaybackPositionTicks': 300000000},
    };
  }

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
        'MediaSources':
            sources ??
            [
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
    if (path.endsWith('/Stopped')) await stopped?.future;
    return null;
  }
}

class _Streams extends Fake implements PlayerStream {
  final failed = StreamController<String>.broadcast();
  final durations = StreamController<Duration>.broadcast();
  @override
  Stream<String> get error => failed.stream;
  @override
  Stream<Duration> get duration => durations.stream;
}

class _Player extends Fake implements Player {
  @override
  final _Streams stream = _Streams();
  Media? queued;
  @override
  Future<void> add(Media media) async {
    queued = media;
  }

  @override
  Future<void> jump(int index) async {
    expect(index, 0);
    stream.durations.add(const Duration(minutes: 10));
  }

  @override
  Future<void> open(Playable playable, {bool play = true}) async {
    stream.durations.add(Duration.zero);
    stream.failed.add('Failed to open stream');
  }
}

void main() {
  test(
    'Premier démarrage sans playlist sur disque : reprise et authentification',
    () async {
      final player = _Player();
      final api = Server();
      final play = await Playback.open(api, 'm', 300000000);
      await openMedia(player, play, firstLoad: true);
      expect(player.queued?.httpHeaders, api.headers);
      expect(player.queued?.start, const Duration(seconds: 30));
      expect(player.queued?.uri, play.url.toString());
      await player.stream.failed.close();
      await player.stream.durations.close();
    },
  );
  test(
    'Échec mpv au démarrage : repli immédiat et libération des abonnements',
    () async {
      final player = _Player();
      final play = await Playback.open(Server(), 'm', 0);
      await expectLater(
        openMedia(player, play).timeout(const Duration(seconds: 2)),
        throwsA(isA<Failure>()),
      );
      expect(player.stream.failed.hasListener, isFalse);
      expect(player.stream.durations.hasListener, isFalse);
      await player.stream.failed.close();
      await player.stream.durations.close();
    },
  );
  test(
    'La fiche et la négociation démarrent ensemble, reprise au tick exact',
    () async {
      final api = Server()
        ..sources = [
          {
            'Id': 's',
            'SupportsDirectPlay': true,
            'MediaStreams': [
              {'Type': 'Audio', 'Language': 'fra', 'Index': 1},
              {'Type': 'Audio', 'Language': 'jpn', 'Index': 2},
              {'Type': 'Subtitle', 'Language': 'fra', 'Index': 5},
            ],
          },
        ];
      final result = await Playback.prepare(
        api,
        'm',
        restart: false,
        vf: false,
      );
      expect(api.negotiations, hasLength(1));
      expect(result.play.start.inSeconds, 30);
      expect(result.play.audio, 2);
      expect(result.play.subtitle, 5);
      final restarted = await Playback.prepare(
        api,
        'm',
        restart: true,
        vf: true,
      );
      expect(restarted.play.start, Duration.zero);
      expect(restarted.play.audio, 1);
      expect(restarted.play.subtitle, -1);
    },
  );
  test('Les segments explicites priment par type et préservent les scènes post-générique', () {
    const duration = Duration(seconds: 600);
    final skips = jellyfinSegments(
      [
        {'Type': 'Intro', 'StartTicks': 20000000, 'EndTicks': 220000000},
        {'Type': 'Outro', 'StartTicks': 5100000000, 'EndTicks': 5400000000},
        {'Type': 'Recap', 'StartTicks': 0, 'EndTicks': 20000000},
        {'Type': 'Intro', 'StartTicks': 120000000, 'EndTicks': 0},
      ],
      [
        const Chapter(title: 'Opening', start: Duration.zero),
        const Chapter(title: 'Suite', start: Duration(seconds: 45)),
      ],
      duration,
    );
    expect(skips, hasLength(2));
    expect(segmentAt(skips, Duration.zero), isNull);
    expect(
      segmentAt(
        skips,
        const Duration(seconds: 12),
      )!.progress(const Duration(seconds: 12)),
      .5,
    );
    expect(segmentAt(skips, const Duration(seconds: 23)), isNull);
    expect(skips.last.targetIn(duration).inSeconds, 540);
    expect(
      jellyfinSegments([], [
        const Chapter(title: 'Intro', start: Duration.zero),
      ], duration),
      isEmpty,
    );
  });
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
  test(
    'Le meilleur fichier direct prime sur le premier et sur le HLS',
    () async {
      final api = Server()
        ..sources = [
          {'Id': 'hls', 'TranscodingUrl': '/master.m3u8', 'Bitrate': 240000000},
          for (final height in [720, 2160, 1080])
            {
              'Id': '$height',
              'SupportsDirectPlay': true,
              'MediaStreams': [
                {'Type': 'Video', 'Height': height},
              ],
            },
        ];
      final play = await Playback.open(api, 'm', 0);
      expect(play.source['Id'], '2160');
      expect(play.method, 'DirectPlay');
      expect(api.negotiations.single['EnableDirectStream'], true);
      expect(
        api.negotiations.single['MaxStreamingBitrate'],
        greaterThan(240000000),
      );
    },
  );
  test(
    'Fichier 4K illisible : autre original avant HLS, pistes recalculées',
    () async {
      final api = Server()
        ..sources = [
          for (final height in [720, 2160, 1080])
            {
              'Id': '$height',
              'SupportsDirectPlay': true,
              'TranscodingUrl': '/master.m3u8?VideoCodec=copy',
              'MediaStreams': [
                {'Type': 'Video', 'Height': height},
                {'Type': 'Audio', 'Language': 'fra', 'Index': height ~/ 100},
              ],
            },
        ];
      var play = (await Playback.prepare(
        api,
        'm',
        restart: false,
        vf: true,
      )).play;
      expect(play.source['Id'], '2160');
      const position = Duration(seconds: 43);
      for (final height in [1080, 720]) {
        play = await play.fallback(position, vf: true);
        expect(play.source['Id'], '$height');
        expect(play.method, 'DirectPlay');
        expect(play.start, position);
        expect(play.audio, height ~/ 100);
      }
      play = await play.fallback(position, vf: true);
      expect(play.method, 'DirectStream');
      play = await play.fallback(position, vf: true);
      expect(play.method, 'Transcode');
      await expectLater(
        play.fallback(position, vf: true),
        throwsA(isA<Failure>()),
      );
    },
  );
  test('Copie vidéo avant réencodage, y compris si l’audio change', () async {
    final api = Server()
      ..sources = [
        {'Id': 'hls', 'TranscodingUrl': '/master.m3u8?VideoCodec=h264'},
        {
          'Id': 'remux',
          'SupportsDirectStream': true,
          'TranscodingUrl': '/other.m3u8?VideoCodec=copy&AudioCodec=aac',
        },
      ];
    final play = await Playback.open(api, 'm', 0);
    expect(play.method, 'DirectStream');
    expect(play.source['Id'], 'remux');
    expect(play.url.path, '/jf/other.m3u8');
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
  test(
    'Changement de flux : le nouveau Playing attend le précédent Stopped',
    () async {
      final api = Server()..stopped = Completer<void>();
      final first = await Playback.open(api, 'm', 0);
      final next = await Playback.open(api, 'm', 0, transcode: true);
      final stop = first.report('Stopped', Duration.zero, true);
      final start = next.report('Playing', Duration.zero, false);
      await Future<void>.delayed(Duration.zero);
      expect(api.reports, ['Sessions/Playing/Stopped']);
      api.stopped!.complete();
      await Future.wait([stop, start]);
      expect(api.reports.last, 'Sessions/Playing');
    },
  );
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
