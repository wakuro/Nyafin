import 'jellyfin.dart';

Duration fromTicks(int? ticks) => Duration(microseconds: (ticks ?? 0) ~/ 10);
int ticks(Duration position) => position.inMicroseconds * 10;

({int? audio, int? subtitle}) preferredTracks(
  Iterable<Json> tracks, {
  required bool vf,
}) {
  bool french(Json t) =>
      ['fra', 'fre', 'fr'].contains(t['Language']?.toString().toLowerCase());
  final audio = tracks.where((t) => t['Type'] == 'Audio');
  final dub = audio.where(french).firstOrNull;
  final original = audio.where((t) => !french(t)).firstOrNull;
  final sub = tracks
      .where(
        (t) => t['Type'] == 'Subtitle' && french(t) && t['IsForced'] != true,
      )
      .firstOrNull;
  if (dub != null && (vf || original == null || sub == null)) {
    return (audio: dub['Index'], subtitle: -1);
  }
  return (audio: original?['Index'], subtitle: sub?['Index']);
}

Uri streamUri(Uri base, String path) {
  final uri = Uri.parse(path);
  final result =
      uri.hasAuthority || uri.hasScheme || uri.path.startsWith(base.path)
      ? base.resolveUri(uri)
      : base.resolve(path.replaceFirst(RegExp(r'^/+'), ''));
  if (result.scheme != base.scheme ||
      result.host != base.host ||
      result.port != base.port ||
      result.userInfo.isNotEmpty) {
    throw const Failure('Le flux vidéo pointe vers un autre serveur.');
  }
  return result;
}

const profile = {
  'Name': 'Nyafin',
  'MaxStreamingBitrate': 150000000,
  'MaxStaticBitrate': 150000000,
  'DirectPlayProfiles': [
    {
      'Type': 'Video',
      'Container':
          'mp4,m4v,mov,mkv,webm,ts,mpegts,avi,flv,mpg,mpeg,m2ts,wmv,ogv',
    },
  ],
  'TranscodingProfiles': [
    {
      'Type': 'Video',
      'Container': 'ts',
      'Protocol': 'hls',
      'Context': 'Streaming',
      'VideoCodec': 'h264',
      'AudioCodec': 'aac',
      'MaxAudioChannels': '2',
      'MinSegments': 1,
      'BreakOnNonKeyFrames': false,
    },
  ],
  'SubtitleProfiles': [
    {'Format': 'srt', 'Method': 'External'},
    {'Format': 'vtt', 'Method': 'External'},
    {'Format': 'ass', 'Method': 'External'},
    {'Format': 'ssa', 'Method': 'External'},
    {'Format': 'subrip', 'Method': 'External'},
    {'Format': 'pgssub', 'Method': 'Encode'},
    {'Format': 'dvdsub', 'Method': 'Encode'},
  ],
};

class Playback {
  Playback._(
    this.api,
    this.id,
    this.source,
    this.session,
    this.method,
    this.url,
    this.start,
    this.audio,
    this.subtitle,
  );
  final Jellyfin api;
  final String id, session, method;
  final Json source;
  final Uri url;
  final Duration start;
  int? audio, subtitle;
  List<Json> tracks(String type) => (source['MediaStreams'] as List? ?? [])
      .whereType<Json>()
      .where((s) => s['Type'] == type)
      .toList();
  static Future<Playback> open(
    Jellyfin api,
    String id,
    int position, {
    bool transcode = false,
    bool automatic = false,
    int? audio,
    int? subtitle,
    String? sourceId,
  }) async {
    final info = await api.post(
      'Items/$id/PlaybackInfo',
      data: {
        'UserId': api.userId,
        'StartTimeTicks': position,
        'DeviceProfile': profile,
        'MaxStreamingBitrate': transcode ? 8000000 : 150000000,
        'EnableDirectPlay': !transcode,
        'EnableDirectStream': false,
        'EnableTranscoding': true,
        'AllowVideoStreamCopy': !transcode,
        'AllowAudioStreamCopy': !transcode,
        'AudioStreamIndex': ?audio,
        'SubtitleStreamIndex': ?subtitle,
        'MediaSourceId': ?sourceId,
      },
    );
    final sources = (info['MediaSources'] as List? ?? [])
        .whereType<Json>()
        .where((s) => sourceId == null || s['Id'] == sourceId);
    final direct = transcode
        ? null
        : sources.where((s) => s['SupportsDirectPlay'] == true).firstOrNull;
    final source =
        direct ?? sources.where((s) => s['TranscodingUrl'] != null).firstOrNull;
    if (source == null) {
      // Les indices de pistes sont propres à la version écartée.
      if (automatic && sourceId != null) {
        return open(api, id, position, transcode: transcode);
      }
      throw const Failure(
        'Aucun flux compatible. Vérifiez les droits de lecture et de transcodage sur Jellyfin.',
      );
    }
    final session = info['PlaySessionId'] as String;
    final url = direct != null
        ? api.base
              .resolve('Videos/$id/stream')
              .replace(
                queryParameters: {
                  'static': 'true',
                  'mediaSourceId': source['Id'],
                  'playSessionId': session,
                  'deviceId': api.device,
                },
              )
        : streamUri(api.base, source['TranscodingUrl']);
    return Playback._(
      api,
      id,
      source,
      session,
      direct == null ? 'Transcode' : 'DirectPlay',
      url,
      fromTicks(position),
      audio ?? source['DefaultAudioStreamIndex'],
      subtitle ?? source['DefaultSubtitleStreamIndex'],
    );
  }

  Future<void> _pending = Future.value();
  bool _ended = false;
  Future<void> report(String event, Duration position, bool paused) {
    if (_ended) return _pending;
    _ended = event == 'Stopped';
    final body = {
      'ItemId': id,
      'MediaSourceId': source['Id'],
      'PlaySessionId': session,
      'PositionTicks': ticks(position),
      'IsPaused': paused,
      'CanSeek': true,
      'PlayMethod': method,
      if (audio != null) 'AudioStreamIndex': audio,
      if (subtitle != null) 'SubtitleStreamIndex': subtitle,
    };
    final sent = _pending.then<void>((_) async {
      await api.post(
        event == 'Playing' ? 'Sessions/Playing' : 'Sessions/Playing/$event',
        data: body,
      );
    });
    _pending = sent.catchError((_) {});
    return sent;
  }
}
