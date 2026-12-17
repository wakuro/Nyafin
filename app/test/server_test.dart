import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:nyaniflix/jellyfin.dart';
import 'package:nyaniflix/playback.dart';

void main() {
  final env = Platform.environment;
  test(
    'Serveur de test : catalogue, reprise mpv, HLS et suivi',
    () async {
      final api = Jellyfin(
        serverUri(env['JF_TEST_URL']!),
        'nyaniflix-integration',
      );
      await api.login(env['JF_TEST_USER']!, env['JF_TEST_PASSWORD']!);
      addTearDown(() async {
        await api.post('Sessions/Logout');
        api.close();
      });
      expect((await api.get('Users/Me'))['Id'], api.userId);
      expect((await api.get('UserViews'))['Items'], isNotEmpty);
      final series = await api.get('Items', {
        'recursive': true,
        'includeItemTypes': 'Series',
        'sortBy': 'DateLastContentAdded',
        'sortOrder': 'Descending',
      });
      final show = series['Items'].first['Id'];
      final episodes = (await api.get('Shows/$show/Episodes', {
        'isMissing': false,
      }))['Items'];
      expect(episodes.length, 2);
      final following = await api.get('Shows/$show/Episodes', {
        'startItemId': episodes.first['Id'],
        'isMissing': false,
        'limit': 2,
      });
      expect(following['Items'].last['Id'], episodes.last['Id']);
      await api.get('Shows/NextUp', {'disableFirstEpisode': true});
      await api.get('UserItems/Resume', {'includeItemTypes': 'Movie,Episode'});
      final films = await api.get('Items', {
        'recursive': true,
        'includeItemTypes': 'Movie',
        'searchTerm': 'Lune',
      });
      final id = films['Items'].first['Id'];
      await api.post('UserFavoriteItems/$id');
      expect((await api.get('Items/$id'))['UserData']['IsFavorite'], true);
      await api.delete('UserFavoriteItems/$id');
      await api.post('UserPlayedItems/$id');
      await api.delete('UserPlayedItems/$id');
      MediaKit.ensureInitialized();
      final player = Player(
        configuration: const PlayerConfiguration(muted: true),
      );
      addTearDown(player.dispose);
      await (player.platform as NativePlayer).setProperty('ao', 'null');
      for (final transcode in [false, true]) {
        final play = await Playback.open(
          api,
          id,
          300000000,
          transcode: transcode,
        );
        expect(play.method, transcode ? 'Transcode' : 'DirectPlay');
        expect(play.tracks('Audio'), isNotEmpty);
        expect(play.tracks('Subtitle'), isNotEmpty);
        final sub = play.tracks('Subtitle').first;
        final text = await api.get(
          'Videos/$id/${play.source['Id']}/Subtitles/${sub['Index']}/Stream.srt',
        );
        expect(text, contains('Bonjour'));
        final ready = player.stream.position.firstWhere(
          (p) => p.inMilliseconds > 30000,
        );
        await player.open(
          Media(
            play.url.toString(),
            httpHeaders: api.headers,
            start: play.start,
          ),
        );
        await play.report('Playing', play.start, false);
        await player.setSubtitleTrack(SubtitleTrack.data(text));
        final pos = await ready.timeout(const Duration(seconds: 25));
        await player.pause();
        await play.report('Progress', pos, true);
        await player.stop();
        await play.report('Stopped', pos, true);
        final item = await api.get('Items/$id');
        expect(
          item['UserData']['PlaybackPositionTicks'],
          greaterThanOrEqualTo(300000000),
        );
      }
    },
    skip: env['JF_TEST_URL'] == null,
    timeout: const Timeout(Duration(seconds: 90)),
  );
}
