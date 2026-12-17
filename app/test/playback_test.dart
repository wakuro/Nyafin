import 'package:flutter_test/flutter_test.dart';
import 'package:nyaniflix/jellyfin.dart';
import 'package:nyaniflix/playback.dart';

class Server extends Jellyfin {
  Server() : super(Uri.parse('https://host/jf/'), 'd');
  final reports = <String>[];
  final bodies = <Json>[];
  @override
  Future<dynamic> post(
    String path, {
    Object? data,
    Json query = const {},
  }) async {
    if (path.endsWith('PlaybackInfo')) {
      return {
        'PlaySessionId': 'p',
        'MediaSources': [
          {
            'Id': 's',
            'SupportsDirectPlay': true,
            'TranscodingUrl': '/Videos/m/master.m3u8?x=1',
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
