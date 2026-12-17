import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'jellyfin.dart';
import 'media.dart';
import 'playback.dart';

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({
    super.key,
    required this.api,
    required this.item,
    this.restart = false,
  });
  final Jellyfin api;
  final Json item;
  final bool restart;
  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  final player = Player(
    configuration: const PlayerConfiguration(
      libass: true,
      libassAndroidFont: 'assets/fonts/Inter.ttf',
      libassAndroidFontName: 'Inter',
    ),
  );
  late final video = VideoController(player);
  late Json item = widget.item;
  Jellyfin get api => widget.api;
  Playback? playback;
  Json? next;
  final subscriptions = <StreamSubscription>[];
  Timer? timer;
  bool loading = true,
      finished = false,
      leaving = false,
      syncError = false,
      transcoding = false;
  String? error;
  Duration last = Duration.zero;
  int attempt = 0;

  @override
  void initState() {
    super.initState();
    subscriptions.addAll([
      player.stream.playing.listen((_) {
        if (!loading && !finished) send('Progress');
      }),
      player.stream.position.listen((p) {
        if (!loading && !finished && p > Duration.zero) last = p;
      }),
      player.stream.completed.listen((done) {
        if (done && !loading && !finished && mounted) {
          if (player.state.duration > Duration.zero) {
            last = player.state.duration;
          }
          setState(() => finished = true);
          send('Stopped');
        }
      }),
      player.stream.error.listen((_) {
        if (!loading && !finished && mounted && error == null) {
          if (!transcoding) {
            open(last, force: true);
          } else {
            setState(() => error = 'Impossible de décoder la vidéo.');
          }
        }
      }),
    ]);
    timer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!loading && !finished && player.state.playing) send('Progress');
    });
    findNext();
    open(widget.restart ? Duration.zero : fromTicks(position(item)));
  }

  Future<void> findNext() async {
    final id = item['Id'];
    if (item['SeriesId'] == null) return;
    try {
      final list = items(
        await api.get('Shows/${item['SeriesId']}/Episodes', {
          'startItemId': id,
          'isMissing': false,
          'limit': 2,
        }),
      );
      if (mounted && item['Id'] == id) {
        setState(() => next = list.where((e) => e['Id'] != id).firstOrNull);
      }
    } catch (_) {
      /* La lecture reste possible si la série a été retirée. */
    }
  }

  Future<void> send(String event) async {
    final current = playback;
    if (current == null) return;
    try {
      await current.report(event, last, !player.state.playing);
      if (mounted && syncError) setState(() => syncError = false);
    } catch (_) {
      if (mounted && !syncError) setState(() => syncError = true);
    }
  }

  Future<void> stop() async {
    final sent = send('Stopped');
    playback = null;
    await player.stop();
    await sent.timeout(const Duration(seconds: 3), onTimeout: () {});
  }

  Future<void> open(
    Duration start, {
    bool force = false,
    int? audio,
    int? subtitle,
    String? sourceId,
  }) async {
    final key = ++attempt;
    setState(() {
      loading = true;
      error = null;
      finished = false;
    });
    try {
      if (playback != null) await stop();
      if (!mounted || key != attempt) return;
      last = start;
      final play = await Playback.open(
        api,
        item['Id'],
        ticks(start),
        transcode: force,
        audio: audio,
        subtitle: subtitle,
        sourceId: sourceId,
      );
      if (!mounted || key != attempt) return;
      playback = play;
      transcoding = play.method == 'Transcode';
      final ready = player.stream.duration
          .firstWhere((d) => d > Duration.zero)
          .timeout(const Duration(seconds: 25));
      await Future.wait([
        ready,
        player.open(
          Media(play.url.toString(), httpHeaders: api.headers, start: start),
        ),
      ]);
      if (!mounted || key != attempt) return;
      setState(() => loading = false);
      send('Playing');
      if (!transcoding && play.audio != null) {
        await selectTrack('Audio', play.audio!);
      }
      if (mounted && key == attempt) {
        await selectTrack('Subtitle', play.subtitle ?? -1);
      }
    } catch (e) {
      if (!mounted || key != attempt) return;
      if (!force && playback?.method == 'DirectPlay') {
        return open(start, force: true, audio: audio, subtitle: subtitle);
      }
      setState(() {
        loading = false;
        error = e is Failure ? e.message : 'Lecture impossible. Essayez le transcodage ou vérifiez votre serveur.';
      });
    }
  }

  Future<void> selectTrack(String type, int index) async {
    final play = playback;
    if (play == null) return;
    final audio = type == 'Audio';
    final tracks = play.tracks(type);
    final track = tracks.where((s) => s['Index'] == index).firstOrNull;
    try {
      if (transcoding &&
          ((audio && index != play.audio) ||
              (!audio &&
                  (track?['IsTextSubtitleStream'] == false ||
                      tracks.any(
                        (s) =>
                            s['Index'] == play.subtitle &&
                            s['IsTextSubtitleStream'] == false,
                      )) &&
                  index != play.subtitle))) {
        await open(
          last,
          force: true,
          audio: audio ? index : play.audio,
          subtitle: audio ? play.subtitle : index,
          sourceId: play.source['Id'],
        );
        return;
      }
      if (!audio && index < 0) {
        await player.setSubtitleTrack(SubtitleTrack.no());
      } else if (track == null) {
        return;
      } else if (!audio && (track['IsExternal'] == true || transcoding)) {
        if (track['IsTextSubtitleStream'] == false) return;
        final text = await api.get(
          'Videos/${play.id}/${play.source['Id']}/Subtitles/$index/Stream.srt',
        );
        if (playback != play) return;
        await player.setSubtitleTrack(
          SubtitleTrack.data(
            text,
            title: track['DisplayTitle'],
            language: track['Language'],
          ),
        );
      } else if (!transcoding) {
        final n =
            tracks
                .where((s) => s['IsExternal'] != true)
                .toList()
                .indexOf(track) +
            1;
        if (n == 0) throw const Failure('Piste externe indisponible.');
        if (audio) {
          await player.setAudioTrack(
            AudioTrack('$n', track['Title'], track['Language']),
          );
        } else {
          await player.setSubtitleTrack(
            SubtitleTrack('$n', track['Title'], track['Language']),
          );
        }
      }
      if (audio) {
        play.audio = index;
      } else {
        play.subtitle = index;
      }
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Piste indisponible. Essayez une autre version.'),
          ),
        );
      }
    }
  }

  void options(BuildContext overlay) {
    final play = playback;
    if (play == null) return;
    showModalBottomSheet(
      context: overlay,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) => FractionallySizedBox(
        heightFactor: .75,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ListTile(
              title: Text(transcoding ? 'Transcodage HLS' : 'Lecture directe'),
              subtitle: const Text('Qualité vidéo'),
              trailing: TextButton(
                onPressed: () {
                  Navigator.pop(sheet);
                  open(
                    last,
                    force: !transcoding,
                    audio: play.audio,
                    subtitle: play.subtitle,
                  );
                },
                child: Text(transcoding ? 'Automatique' : 'Transcoder'),
              ),
            ),
            for (final type in ['Audio', 'Subtitle']) ...[
              const Divider(),
              ListTile(
                title: Text(
                  type == 'Audio' ? 'Audio' : 'Sous-titres',
                  style: Theme.of(sheet).textTheme.titleLarge,
                ),
              ),
              for (final track in [
                if (type == 'Subtitle')
                  <String, dynamic>{'Index': -1, 'DisplayTitle': 'Désactivés'},
                ...play.tracks(type),
              ])
                ListTile(
                  title: Text(
                    track['DisplayTitle'] ??
                        track['Language'] ??
                        'Piste ${track['Index']}',
                  ),
                  selected:
                      track['Index'] ==
                      (type == 'Audio' ? play.audio : play.subtitle ?? -1),
                  onTap: () {
                    Navigator.pop(sheet);
                    selectTrack(type, track['Index']);
                  },
                ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> advance() async {
    if (next == null || loading) return;
    final following = next!;
    setState(() {
      next = null;
      item = following;
    });
    findNext();
    await open(fromTicks(position(following)));
  }

  Future<void> leave() async {
    if (leaving) return;
    leaving = true;
    attempt++;
    await stop();
    if (mounted) Navigator.pop(context);
  }

  @override
  void dispose() {
    timer?.cancel();
    for (final s in subscriptions) {
      s.cancel();
    }
    if (playback != null) send('Stopped');
    player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = <Widget>[
      Builder(
        builder: (overlay) => IconButton(
          color: Colors.white,
          tooltip: 'Retour',
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (Navigator.of(overlay).canPop() &&
                ModalRoute.of(overlay) != ModalRoute.of(context)) {
              Navigator.pop(overlay);
            } else {
              leave();
            }
          },
        ),
      ),
      Expanded(
        child: Text(
          title(item),
          style: const TextStyle(color: Colors.white),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      if (syncError)
        const Tooltip(
          message: 'Synchronisation interrompue',
          child: Icon(Icons.sync_problem, color: Colors.amber),
        ),
      Builder(
        builder: (overlay) => IconButton(
          color: Colors.white,
          tooltip: 'Audio, sous-titres et qualité',
          onPressed: () => options(overlay),
          icon: const Icon(Icons.tune),
        ),
      ),
      if (next != null)
        IconButton(
          color: Colors.white,
          tooltip: 'Épisode suivant',
          onPressed: advance,
          icon: const Icon(Icons.skip_next),
        ),
    ];
    final mobile = MaterialVideoControlsThemeData(topButtonBar: top);
    final desktop = MaterialDesktopVideoControlsThemeData(topButtonBar: top);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) leave();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Stack(
            fit: StackFit.expand,
            children: [
              MaterialVideoControlsTheme(
                normal: mobile,
                fullscreen: mobile,
                child: MaterialDesktopVideoControlsTheme(
                  normal: desktop,
                  fullscreen: desktop,
                  child: Video(controller: video),
                ),
              ),
              if (loading || finished || error != null)
                ColoredBox(
                  color: Colors.black87,
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(30),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (loading) const CircularProgressIndicator(),
                          const SizedBox(height: 12),
                          Text(
                            error ??
                                (loading
                                    ? 'Préparation de la vidéo…'
                                    : 'Lecture terminée'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white),
                          ),
                          const SizedBox(height: 12),
                          if (error != null)
                            FilledButton(
                              onPressed: () => open(last, force: true),
                              child: const Text('Réessayer en HLS'),
                            ),
                          if (finished && next != null)
                            FilledButton(
                              onPressed: advance,
                              child: Text('Suivant : ${next!['Name']}'),
                            ),
                          if (finished)
                            TextButton(
                              onPressed: () => open(Duration.zero),
                              child: const Text('Revoir'),
                            ),
                          TextButton(
                            onPressed: leave,
                            child: const Text('Retour'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
