import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:nyafin/jellyfin.dart';
import 'package:nyafin/playback.dart';
import 'package:nyafin/data/jellyfin_catalog.dart';
import 'package:nyafin/domain/entities/anime.dart';
import 'package:nyafin/features/player/playback_next.dart';
import 'package:nyafin/features/player/open_media.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final env = Platform.environment;
  test(
    'Serveur de test : catalogue, reprise mpv, HLS et suivi',
    () async {
      final api = Jellyfin(
        serverUri(env['JF_TEST_URL']!),
        'nyafin-integration',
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
      SharedPreferences.setMockInitialValues({});
      final catalog = JellyfinCatalog(api, api.userId, () {});
      expect((await catalog.shelf()).cards, contains(show));
      final seriesDetail = await catalog.detail(show);
      expect(seriesDetail.episodes, hasLength(2));
      expect(
        immediateEpisode(seriesDetail, seriesDetail.episodes.first),
        seriesDetail.episodes.last,
      );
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
      final selection = await catalog.setTaste(
        lovedIds: [id],
        dislikedIds: [show],
      );
      expect(selection.valueOrNull?.loved.single.id, id);
      expect(selection.valueOrNull?.disliked.single.id, show);
      final version = (await api.get('Items/$id'))['MediaSources'].first['Id'];
      expect((await catalog.detail(id)).episodes.single.id, id);
      await api.post('UserFavoriteItems/$id');
      expect((await catalog.shelf()).states[id]?.isFavorite, true);
      expect((await api.get('Items/$id'))['UserData']['IsFavorite'], true);
      await api.delete('UserFavoriteItems/$id');
      expect((await catalog.search('Lune')).valueOrNull!.single.isMovie, true);
      await catalog.mark([episodes.first['Id']], true);
      expect((await catalog.detail(show)).episodes.first.isCompleted, true);
      expect(
        (await catalog.resume(next: true)).first.episodeId,
        episodes.last['Id'],
      );
      await catalog.mark([episodes.first['Id']], false);
      await catalog.mark([id], false);
      await api.post('UserFavoriteItems/$id');
      await catalog.shelf();
      await catalog.editAnimeState(
        id,
        (s) => s!.copyWith(status: WatchStatus.completed),
      );
      expect((await api.get('Items/$id'))['UserData']['Played'], true);
      await catalog.mark([id], false);
      expect(
        (await catalog.shelf()).states[id]?.status,
        WatchStatus.planToWatch,
      );
      await api.delete('UserFavoriteItems/$id');
      MediaKit.ensureInitialized();
      final player = Player(
        configuration: const PlayerConfiguration(muted: true),
      );
      addTearDown(player.dispose);
      await (player.platform as NativePlayer).setProperty('ao', 'null');
      for (final method in ['DirectPlay', 'DirectStream', 'Transcode']) {
        final play = await Playback.open(
          api,
          id,
          300000000,
          transcode: method == 'Transcode',
          remux: method == 'DirectStream',
          sourceId: version,
        );
        expect(play.method, method);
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
        await openMedia(player, play, firstLoad: method == 'DirectPlay');
        await play.report('Playing', play.start, false);
        await player.setSubtitleTrack(SubtitleTrack.data(text));
        final pos = await ready.timeout(const Duration(seconds: 25));
        await player.pause();
        await play.report('Progress', pos, true);
        await player.stop();
        await play.report('Stopped', pos, true);
        final item = await api.get('Items/$id');
        expect((await catalog.resume()).map((e) => e.episodeId), contains(id));
        expect(
          item['UserData']['PlaybackPositionTicks'],
          greaterThanOrEqualTo(300000000),
        );
      }
    },
    skip: env['JF_TEST_URL'] == null,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
