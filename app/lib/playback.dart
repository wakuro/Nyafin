import 'dart:async';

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

const _originalBitrate = 0x7fffffff;
final profile = {
  'Name': 'Nyafin',
  'MaxStreamingBitrate': _originalBitrate,
  'MaxStaticBitrate': _originalBitrate,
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
      'VideoCodec': 'h264,hevc,mpeg2video',
      'AudioCodec': 'aac,ac3,eac3,mp3',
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
    for (final format in [
      'pgssub',
      'pgs',
      'dvdsub',
      'ass',
      'ssa',
      'subrip',
      'srt',
      'vtt',
    ])
      {'Format': format, 'Method': 'Embed'},
  ],
};

int _height(Json source) =>
    (source['MediaStreams'] as List? ?? [])
            .whereType<Json>()
            .where((s) => s['Type'] == 'Video')
            .firstOrNull?['Height']
        as int? ??
    0;

// Préserver l'ordre de Jellyfin quand les métadonnées sont équivalentes.
Json? _best(Iterable<Json> candidates) {
  Json? best;
  for (final source in candidates) {
    if (best == null ||
        _height(source) > _height(best) ||
        (_height(source) == _height(best) &&
            (source['Bitrate'] ?? 0) > (best['Bitrate'] ?? 0))) {
      best = source;
    }
  }
  return best;
}

bool _videoCopy(Json source) {
  if (source['DirectStreamUrl'] != null) return true;
  final query =
      Uri.tryParse(source['TranscodingUrl'] ?? '')?.queryParameters ?? {};
  final codec = query['VideoCodec'] ?? query['videoCodec'];
  if (query['allowVideoStreamCopy'] == 'false') return false;
  if (codec == 'copy' || source['SupportsDirectStream'] == true) return true;
  // Jellyfin peut copier la vidéo en HLS tout en convertissant le son.
  final video = (source['MediaStreams'] as List? ?? [])
      .whereType<Json>()
      .where((s) => s['Type'] == 'Video')
      .firstOrNull?['Codec'];
  final reasons = query['TranscodeReasons']?.split(',');
  return video != null &&
      codec?.split(',').contains(video) == true &&
      reasons != null &&
      reasons.every(
        (r) =>
            r.startsWith('Audio') ||
            r == 'ContainerNotSupported' ||
            r == 'DirectPlayError',
      );
}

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
    this._alternatives,
  );
  final Jellyfin api;
  final String id, session, method;
  final Json source;
  final Uri url;
  final Duration start;
  int? audio, subtitle;
  final List<Json> _alternatives;
  List<Json> tracks(String type) => (source['MediaStreams'] as List? ?? [])
      .whereType<Json>()
      .where((s) => s['Type'] == type)
      .toList();

  /// La reprise directe est un seek mpv : la négociation du fichier original
  /// n'a pas besoin d'attendre la position renvoyée par la fiche.
  static Future<({Json item, Playback play})> prepare(
    Jellyfin api,
    String id, {
    required bool restart,
    required FutureOr<bool> vf,
  }) async {
    final (item, initial, french) =
        await (
          api.get('Items/$id').then((v) => v as Json),
          open(api, id, 0, subtitle: -1),
          Future<bool>.value(vf),
        ).wait.onError<ParallelWaitError>((failure, stack) {
          final (a, b, c) =
              failure.errors as (AsyncError?, AsyncError?, AsyncError?);
          throw (a ?? b ?? c!).error;
        });
    final start = restart
        ? 0
        : (item['UserData']?['PlaybackPositionTicks'] as int? ?? 0);
    final streams = (initial.source['MediaStreams'] as List? ?? [])
        .whereType<Json>();
    final choice = preferredTracks(streams, vf: french);
    final audio = choice.audio ?? initial.audio;
    final subtitle = choice.subtitle ?? -1;
    if (initial.method != 'DirectPlay' &&
        (start != 0 ||
            audio != initial.audio ||
            subtitle != initial.subtitle)) {
      final play = await open(
        api,
        id,
        start,
        sourceId: initial.source['Id'],
        audio: audio,
        subtitle: subtitle,
      );
      return (item: item, play: play);
    }
    return (
      item: item,
      play: Playback._(
        api,
        id,
        initial.source,
        initial.session,
        initial.method,
        initial.url,
        fromTicks(start),
        audio,
        subtitle,
        initial._alternatives,
      ),
    );
  }

  static Future<Playback> open(
    Jellyfin api,
    String id,
    int position, {
    bool transcode = false,
    bool remux = false,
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
        'MaxStreamingBitrate': transcode ? 120000000 : _originalBitrate,
        'EnableDirectPlay': !transcode && !remux,
        'EnableDirectStream': !transcode,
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
    final originals = transcode || remux
        ? const <Json>[]
        : sources.where((s) => s['SupportsDirectPlay'] == true).toList();
    final direct = _best(originals);
    final compatible = sources.where(
      (s) =>
          s['TranscodingUrl'] != null ||
          (!transcode && s['DirectStreamUrl'] != null),
    );
    final copy = transcode || direct != null
        ? null
        : _best(compatible.where(_videoCopy));
    final source = direct ?? copy ?? _best(compatible);
    if (source == null) {
      // Les indices de pistes sont propres à la version écartée.
      if (automatic && sourceId != null) {
        return open(api, id, position, transcode: transcode, remux: remux);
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
        : streamUri(
            api.base,
            copy?['DirectStreamUrl'] ?? source['TranscodingUrl'],
          );
    return Playback._(
      api,
      id,
      source,
      session,
      direct != null
          ? 'DirectPlay'
          : copy != null
          ? 'DirectStream'
          : 'Transcode',
      url,
      fromTicks(position),
      audio ?? source['DefaultAudioStreamIndex'],
      subtitle ?? source['DefaultSubtitleStreamIndex'],
      originals.where((s) => s['Id'] != source['Id']).toList(),
    );
  }

  /// Un fichier annoncé compatible par Jellyfin peut échouer dans mpv.
  /// Les indices de pistes sont propres à chaque fichier de la même œuvre.
  Future<Playback> fallback(Duration position, {required bool vf}) async {
    if (method == 'Transcode') {
      throw const Failure('Impossible de décoder la vidéo.');
    }
    final remaining = [..._alternatives];
    while (remaining.isNotEmpty) {
      final next = _best(remaining)!;
      remaining.removeWhere((s) => s['Id'] == next['Id']);
      final choice = preferredTracks(
        (next['MediaStreams'] as List? ?? []).whereType<Json>(),
        vf: vf,
      );
      final play = await open(
        api,
        id,
        ticks(position),
        sourceId: next['Id'],
        audio: choice.audio,
        subtitle: choice.subtitle ?? -1,
      );
      if (play.method != 'DirectPlay' && remaining.isNotEmpty) continue;
      play._alternatives.addAll(remaining);
      return play;
    }
    return open(
      api,
      id,
      ticks(position),
      sourceId: source['Id'],
      remux: method == 'DirectPlay',
      transcode: method == 'DirectStream',
      audio: audio,
      subtitle: subtitle,
    );
  }

  // Les changements de piste HLS et les replis changent de PlaySessionId.
  // Ordonner les rapports du même client sans bloquer le démarrage de mpv.
  static final _reports = Expando<Future<void>>();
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
    final previous = _reports[api] ?? _pending;
    final sent = previous.then<void>((_) async {
      await api.post(
        event == 'Playing' ? 'Sessions/Playing' : 'Sessions/Playing/$event',
        data: body,
      );
    });
    _pending = sent.catchError((_) {});
    _reports[api] = _pending;
    return sent;
  }
}
