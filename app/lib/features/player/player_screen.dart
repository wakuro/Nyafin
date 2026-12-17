import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../core/di/providers.dart';
import '../../core/platform/viewport.dart';
import '../../core/platform/window_mode.dart';

import 'package:media_kit/media_kit.dart';

import '../../core/theme/app_theme.dart';
import '../../jellyfin.dart';
import '../../media.dart';
import '../../playback.dart';
import '../../domain/entities/continue_watching.dart';
import '../../domain/entities/episode.dart';
import '../../domain/entities/user.dart';
import '../settings/playback_cache.dart';
import '../../shared/widgets/clay/clay_button.dart';
import '../../shared/widgets/clay/clay_surface.dart';
import '../catalog/catalog_controller.dart';
import '../home/home_controller.dart';
import 'playback_next.dart';
import 'skip_segments.dart';
import 'widgets/player_loader.dart';
import 'widgets/player_controls.dart';
import 'widgets/premiere_card.dart';
import 'widgets/source_panel.dart';

bool get _mobile =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

class _MobileWindowMode implements WindowMode {
  bool _fullScreen = false;

  @override
  Future<bool> isFullScreen() async => _fullScreen;

  @override
  Future<void> setFullScreen(bool value) async {
    _fullScreen = value;
    // L'application laisse le système choisir l'orientation hors lecture.
    // Envoyer les deux ordres ensemble, même si la route se ferme aussitôt.
    try {
      await Future.wait([
        SystemChrome.setPreferredOrientations(
          value
              ? [
                  DeviceOrientation.landscapeLeft,
                  DeviceOrientation.landscapeRight,
                ]
              : [],
        ),
        SystemChrome.setEnabledSystemUIMode(
          value ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
        ),
      ]);
    } on PlatformException {
      // En multifenêtre, le système peut refuser le changement.
    } on MissingPluginException {
      // Hôte sans contrôle du mode immersif.
    }
  }
}

// La fenêtre appartient au lecteur, pas à l'épisode. Riverpod garde cette
// référence lors du remplacement de l'écran dans la même frame.
final _windowProvider = Provider.autoDispose<PlayerFullScreen>((ref) {
  final window = PlayerFullScreen(
    _mobile ? _MobileWindowMode() : const MethodChannelWindowMode(),
  );
  unawaited(window.remember());
  ref.onDispose(() => unawaited(window.restore()));
  return window;
});

class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({
    required this.episodeId,
    this.animeId,
    this.openSources = false,
    this.restart = false,
    super.key,
  });

  final String episodeId;

  final String? animeId;

  /// Ouvre directement le panneau de sources — c'est ce que fait le bouton
  /// « Choisir la version » de la fiche.
  final bool openSources;
  final bool restart;

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen> {
  Timer? _idleTimer;
  bool _controlsVisible = true;
  int _jumpSeconds = 0;
  bool _doubleTapRight = false;
  Timer? _jumpTimer;
  bool _sourcesOpen = false;
  bool _menuOpen = false;
  bool _buffering = false;

  bool _leaving = false, _declined = false, _dismissed = false;
  bool get _active => mounted && !_leaving;
  bool get _canSuggest => _active && finished && !_dismissed;
  List<ContinueWatchingItem>? _initialRail;
  late final api = ref.read(apiProvider);
  late final VoidCallback refreshCatalog;
  Json item = {};
  List<Json> get versions =>
      (item['MediaSources'] as List? ?? []).whereType<Json>().toList();
  Preferences prefs = const Preferences();
  final player = Player(
    configuration: const PlayerConfiguration(
      libass: true,
      libassAndroidFont: 'assets/fonts/Inter.ttf',
      libassAndroidFontName: 'Inter',
    ),
  );
  late final video = VideoController(player);
  Playback? playback;
  final subscriptions = <StreamSubscription>[];
  Timer? timer;
  bool loading = true, finished = false, syncError = false, transcoding = false;
  String? error;
  Duration last = Duration.zero;
  int attempt = 0;

  /// Les génériques qu'on sait sauter, et celui où l'on se trouve.
  List<SkipSegment> _skips = const [];
  SkipSegment? _skipNow;

  PlayerFullScreen get _fullScreen => ref.read(_windowProvider);

  @override
  void initState() {
    super.initState();
    _sourcesOpen = widget.openSources;
    refreshCatalog = ref.read(catalogRepositoryProvider).refresh;
    _initialRail = ref.read(nextEpisodesProvider).valueOrNull;
    subscriptions.addAll([
      player.stream.buffering.listen((b) {
        if (_active && b != _buffering) setState(() => _buffering = b);
      }),
      player.stream.playing.listen((_) {
        if (!loading && !finished) send('Progress');
      }),
      player.stream.position.listen((p) {
        if (!loading && !finished && p > Duration.zero) last = p;
        if (_active && !loading) {
          final segment = segmentAt(_skips, p);
          if (segment != _skipNow) setState(() => _skipNow = segment);
        }
      }),
      player.stream.completed.listen((done) {
        if (done && !loading && !finished && mounted) {
          if (player.state.duration > Duration.zero) {
            last = player.state.duration;
          }
          setState(() => finished = true);
          _restartIdleTimer();
          send('Stopped');
        }
      }),
      player.stream.error.listen((_) {
        if (_active && !loading && !finished && mounted && error == null) {
          if (!transcoding) {
            _retryTranscode();
          } else {
            setState(() => error = 'Impossible de décoder la vidéo.');
          }
        }
      }),
    ]);
    timer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!loading && !finished && player.state.playing) send('Progress');
    });
    _prepare();
  }

  Future<void> _prepare() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final cache = ref.read(playbackCacheProvider);
      final v = await api.get('Items/${widget.episodeId}') as Json;
      prefs =
          cache.value ??
          (await cache.refresh()).valueOrNull ??
          const Preferences();
      if (!_active) return;
      item = v;
      final start = widget.restart ? Duration.zero : fromTicks(position(item));
      final sources = versions;
      Json? selected;
      for (final res in prefs.preferredResolutions) {
        final height = int.tryParse(res.replaceAll('p', ''));
        selected = sources
            .where(
              (s) => (s['MediaStreams'] as List? ?? []).any(
                (t) => t['Type'] == 'Video' && t['Height'] == height,
              ),
            )
            .firstOrNull;
        if (selected != null) break;
      }
      await _version(selected ?? sources.firstOrNull, start, automatic: true);
    } catch (e) {
      if (_active) {
        setState(() {
          loading = false;
          error = problem(e);
        });
      }
    }
  }

  Future<void> _version(
    Json? source,
    Duration start, {
    bool automatic = false,
  }) {
    final tracks = (source?['MediaStreams'] as List? ?? []).whereType<Json>();
    final vf = Preferences.preferredVersion(prefs.preferredLangs) == 'vf';
    final choice = preferredTracks(tracks, vf: vf);
    return open(
      start,
      force: prefs.dataSaver,
      sourceId: source?['Id'],
      automatic: automatic,
      audio: choice.audio,
      subtitle: choice.subtitle,
    );
  }

  Future<void> send(String event) async {
    final current = playback;
    if (current == null) return;
    try {
      await current.report(event, last, !player.state.playing);
      if (_active && syncError) setState(() => syncError = false);
    } catch (_) {
      if (_active && !syncError) setState(() => syncError = true);
    }
  }

  Future<void> stop() async {
    final sent = send('Stopped');
    playback = null;
    await player.stop();
    await sent.timeout(const Duration(seconds: 3), onTimeout: () {});
  }

  Future<void> _retryTranscode() => open(
    last,
    force: true,
    sourceId: playback?.source['Id'],
    audio: playback?.audio,
    subtitle: playback?.subtitle,
  );

  Future<void> open(
    Duration start, {
    bool force = false,
    bool automatic = false,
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
      if (!_active || key != attempt) return;
      last = start;
      final play = await Playback.open(
        api,
        item['Id'],
        ticks(start),
        transcode: force,
        automatic: automatic,
        audio: audio,
        subtitle: subtitle,
        sourceId: sourceId,
      );
      if (!_active || key != attempt) return;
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
      if (!_active || key != attempt) return;
      _skips = segmentsFromChapters([
        for (final ch in item['Chapters'] ?? [])
          Chapter(
            title: ch['Name'] ?? '',
            start: fromTicks(ch['StartPositionTicks']),
          ),
      ], player.state.duration);
      setState(() => loading = false);
      _restartIdleTimer();
      if (widget.openSources && _sourcesOpen) await player.pause();
      send('Playing');
      if (!transcoding && play.audio != null) {
        await selectTrack('Audio', play.audio!);
      }
      if (mounted && key == attempt) {
        await selectTrack('Subtitle', play.subtitle ?? -1);
      }
    } catch (e) {
      if (!_active || key != attempt) return;
      if (!force && playback?.method == 'DirectPlay') {
        return _retryTranscode();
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

  @override
  void dispose() {
    _leaving = true;
    attempt++;
    _idleTimer?.cancel();
    _jumpTimer?.cancel();
    timer?.cancel();
    for (final sub in subscriptions) {
      sub.cancel();
    }
    if (playback != null) {
      unawaited(send('Stopped').whenComplete(refreshCatalog));
    }
    unawaited(player.dispose());
    super.dispose();
  }

  Future<void> _toggleFullScreen() async {
    if (!_active) return;
    _restartIdleTimer();
    await _fullScreen.toggle();
    if (mounted) setState(() {});
  }

  /// Saute le générique en cours, s'il y en a un. Lié à la touche « S ».
  void _skipCurrentSegment() {
    final segment = _skipNow;
    if (segment == null) return;
    player.seek(segment.targetIn(player.state.duration));
    setState(() => _skipNow = null);
  }

  // ── Commandes ─────────────────────────────────────────────────────────

  /// Les commandes s'effacent après trois secondes d'inactivité, mais jamais
  /// tant que le panneau de sources est ouvert : masquer une liste qu'on est
  /// en train de lire serait absurde.
  void _restartIdleTimer() {
    _idleTimer?.cancel();
    if (!_controlsVisible) setState(() => _controlsVisible = true);
    _idleTimer = Timer(const Duration(seconds: 3), () {
      if (!_active ||
          _sourcesOpen ||
          _menuOpen ||
          (_mobile && playback != null && !player.state.playing) ||
          MediaQuery.accessibleNavigationOf(context)) {
        return;
      }
      setState(() => _controlsVisible = false);
    });
  }

  /// Montre l'habillage s'il est masqué, le masque s'il est visible.
  void _toggleControls() {
    _idleTimer?.cancel();
    setState(() => _controlsVisible = !_controlsVisible);
    if (_controlsVisible) _restartIdleTimer();
  }

  void _jump(int seconds) {
    if (!_active || playback == null || loading) return;
    final state = player.state;
    final target = state.position + Duration(seconds: seconds);
    unawaited(
      player.seek(
        state.duration > Duration.zero && target > state.duration
            ? state.duration
            : target.isNegative
            ? Duration.zero
            : target,
      ),
    );
    setState(() => _jumpSeconds = seconds);
    _jumpTimer?.cancel();
    _jumpTimer = Timer(const Duration(milliseconds: 650), () {
      if (_active) setState(() => _jumpSeconds = 0);
    });
  }

  void _closeSources() {
    setState(() => _sourcesOpen = false);
    if (widget.openSources && !finished && playback != null && error == null) {
      player.play();
    }
    _restartIdleTimer();
  }

  void _leave() {
    if (_leaving) return;
    _leaving = true;
    attempt++;
    final animeId = widget.animeId;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(animeId == null ? '/home' : '/catalog/$animeId');
    }
  }

  void _playPremiere(PlaybackSuggestion next) {
    if (!_active ||
        !_canSuggest ||
        (_declined && next.kind != SuggestionKind.similar) ||
        _sourcesOpen ||
        _menuOpen ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _leaving = true;
    context.replace('/player/${next.episodeId}?animeId=${next.card.id}');
  }

  void _changeEpisode(Episode target) {
    if (!_active) return;
    _leaving = true;
    // Remplacer seulement la page du lecteur pour conserver la fiche (ou
    // l'écran d'origine) sous le geste de retour, même après plusieurs sauts.
    context.replace('/player/${target.id}?animeId=${widget.animeId}');
  }

  Future<void> _showEpisodes(List<Episode> episodes, int current) async {
    setState(() => _menuOpen = true);
    final episode = await showModalBottomSheet<Episode>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.palette.surfaceHigh,
      builder: (context) => FractionallySizedBox(
        heightFactor: .85,
        child: SafeArea(
          child: Column(
            children: [
              Row(
                children: [
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Text(
                      'Épisodes',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Fermer',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: episodes.length,
                  itemBuilder: (context, i) {
                    final episode = episodes[i];
                    final title = episode.titleFr ?? episode.title;
                    return ListTile(
                      selected: i == current,
                      title: Text(
                        'S${episode.seasonNumber} · Épisode ${episode.episodeNumber}',
                      ),
                      subtitle: title == null
                          ? null
                          : Text(
                              title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                      trailing: i == current
                          ? const Icon(Icons.equalizer_rounded)
                          : null,
                      onTap: () => Navigator.pop(context, episode),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!_active) return;
    setState(() => _menuOpen = false);
    if (episode != null && episode.id != widget.episodeId) {
      _changeEpisode(episode);
    } else {
      _restartIdleTimer();
    }
  }

  /// Les touches du lecteur.
  ///
  /// `KeyRepeatEvent` compte autant que `KeyDownEvent` : sans lui, maintenir
  /// une flèche enfoncée ne fait qu'un seul saut de dix secondes, et il faut
  /// marteler la touche pour traverser un générique.
  ///
  /// Le jeu suit ce que font les lecteurs vidéo depuis vingt ans — espace,
  /// flèches, F, M — plutôt qu'un jeu inventé : une touche qu'il faut
  /// apprendre est une touche qu'on n'utilise pas.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (_leaving) return KeyEventResult.handled;
    if (playback == null || loading || error != null) {
      if (event.logicalKey != LogicalKeyboardKey.escape) {
        return KeyEventResult.ignored;
      }
      if (event is KeyDownEvent) {
        if (_sourcesOpen && error != null) {
          setState(() => _sourcesOpen = false);
        } else {
          _leave();
        }
      }
      return KeyEventResult.handled;
    }
    _restartIdleTimer();

    final ampleur = HardwareKeyboard.instance.isShiftPressed
        ? const Duration(minutes: 1)
        : const Duration(seconds: 10);

    void deplacer(Duration delta) {
      final cible = player.state.position + delta;
      final duree = player.state.duration;
      player.seek(
        cible < Duration.zero
            ? Duration.zero
            : (duree > Duration.zero && cible > duree ? duree : cible),
      );
    }

    void volume(double delta) {
      player.setVolume((player.state.volume + delta).clamp(0.0, 100.0));
    }

    switch (event.logicalKey) {
      case LogicalKeyboardKey.space:
      case LogicalKeyboardKey.keyK:
        player.playOrPause();
      case LogicalKeyboardKey.arrowLeft:
      case LogicalKeyboardKey.keyJ:
        deplacer(-ampleur);
      case LogicalKeyboardKey.arrowRight:
      case LogicalKeyboardKey.keyL:
        deplacer(ampleur);
      case LogicalKeyboardKey.arrowUp:
        volume(10);
      case LogicalKeyboardKey.arrowDown:
        volume(-10);
      case LogicalKeyboardKey.keyM:
        player.setVolume(player.state.volume > 0 ? 0 : 100);
      case LogicalKeyboardKey.keyF:
        unawaited(_toggleFullScreen());
      case LogicalKeyboardKey.keyS:
        _skipCurrentSegment();
      case LogicalKeyboardKey.escape:
        // Échap sort d'abord du plein écran : c'est le geste attendu, et
        // quitter la lecture au premier appui surprendrait.
        if (_sourcesOpen) {
          _closeSources();
        } else if (!finished && _fullScreen.isFullScreen) {
          unawaited(_toggleFullScreen());
        } else {
          _leave();
        }
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  // ── Rendu ─────────────────────────────────────────────────────────────

  PlaybackSuggestion? _suggestion(
    String id,
    PlaybackSuggestion? next,
    List<ContinueWatchingItem> rail,
  ) {
    if (!_declined) {
      if (next != null) return next;
      final title = followingTitle(
        _initialRail ?? const [],
        rail,
        id,
        widget.episodeId,
      );
      if (title != null) {
        return (
          card: title.toCard(),
          episodeId: title.episodeId,
          label: title.label,
          kind: SuggestionKind.rail,
        );
      }
    }
    final similar = ref
        .watch(relatedProvider(id))
        .valueOrNull
        ?.where((c) => c.isMovie && c.id != id)
        .firstOrNull;
    if (similar == null) return null;
    return (
      card: similar,
      episodeId: similar.id,
      label: 'Film',
      kind: SuggestionKind.similar,
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) return;
      if (_sourcesOpen &&
          !loading &&
          (playback != null || versions.length > 1)) {
        _closeSources();
      } else {
        _leave();
      }
    },
    child: _buildPlayer(context),
  );

  Widget _buildPlayer(BuildContext context) {
    final p = context.palette;
    final window = ref.watch(_windowProvider);
    final phone = _mobile && isPhoneSize(MediaQuery.sizeOf(context));
    final controller = video;

    final animeId = widget.animeId;
    final rail = animeId == null
        ? const <ContinueWatchingItem>[]
        : ref.watch(nextEpisodesProvider).asData?.value ??
              const <ContinueWatchingItem>[];
    final detail = animeId == null
        ? null
        : ref.watch(animeDetailProvider(animeId)).valueOrNull;
    final episodes = [...?detail?.episodes]
      ..sort((a, b) {
        final season = a.seasonNumber.compareTo(b.seasonNumber);
        return season == 0
            ? a.episodeNumber.compareTo(b.episodeNumber)
            : season;
      });
    final index = episodes.indexWhere((e) => e.id == widget.episodeId);
    final episode = index < 0 ? null : episodes[index];
    final suggest = finished && !_dismissed && _active;
    final following = detail != null && episode != null
        ? immediateEpisode(detail, episode)
        : null;
    final next = following == null
        ? null
        : episodeSuggestion(detail!, following);
    final premiere = suggest && animeId != null
        ? _suggestion(animeId, next, rail)
        : null;
    final autoplay =
        premiere != null &&
        premiere.kind != SuggestionKind.similar &&
        !prefs.dataSaver;
    final episodeTitle = episode?.titleFr ?? episode?.title;

    return Scaffold(
      backgroundColor: p.voidBg,
      body: Focus(
        autofocus: true,
        onKeyEvent: _onKey,
        child: MouseRegion(
          onHover: (_) => _restartIdleTimer(),
          cursor: _controlsVisible || playback == null || loading
              ? SystemMouseCursors.basic
              : SystemMouseCursors.none,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Semantics(
                button: phone,
                label: !phone
                    ? null
                    : _controlsVisible
                    ? 'Masquer les commandes'
                    : 'Afficher les commandes',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  // Un clic sur l'image **montre ou masque** l'habillage.
                  // Il mettait la lecture en pause : sur un écran où l'on
                  // clique pour révéler la barre de progression, c'est le
                  // geste le plus fréquent qui interrompait le film.
                  onTap: _toggleControls,
                  // Le double-clic bureau reste associé au plein écran.
                  onDoubleTapDown: phone
                      ? (d) {
                          _doubleTapRight =
                              d.localPosition.dx >=
                              MediaQuery.sizeOf(context).width / 2;
                        }
                      : null,
                  onDoubleTap: phone
                      ? () => _jump(_doubleTapRight ? 10 : -10)
                      : () => unawaited(_toggleFullScreen()),
                  child: Video(
                    controller: controller,
                    controls: NoVideoControls,
                    fill: p.voidBg,
                    // Les sous-titres sont dessinés par libass à
                    // l'intérieur de l'image (voir [PlayerSession]).
                    // Laisser en plus la vue Flutter active afficherait
                    // la même réplique deux fois, l'une par-dessus
                    // l'autre.
                    subtitleViewConfiguration: const SubtitleViewConfiguration(
                      visible: false,
                    ),
                  ),
                ),
              ),
              if (_buffering && !loading && playback != null)
                IgnorePointer(
                  child: Center(
                    child: Semantics(
                      label: 'Mise en mémoire tampon',
                      child: const WaitingCat(width: 64),
                    ),
                  ),
                ),
              if (playback != null && !loading)
                PlayerControls(
                  mobile: phone,
                  skipLabel: _skipNow?.label,
                  onSkip: _skipCurrentSegment,
                  language: playback
                      ?.tracks('Audio')
                      .where((a) => a['Index'] == playback?.audio)
                      .firstOrNull?['Language']
                      ?.toString()
                      .toUpperCase(),
                  onJump: _jump,
                  onEpisodes: episodes.length < 2
                      ? null
                      : () => _showEpisodes(episodes, index),
                  onInteraction: _restartIdleTimer,
                  player: player,
                  onSeek: player.seek,
                  title:
                      detail?.titleFr ??
                      detail?.titleRomaji ??
                      detail?.canonicalTitle ??
                      title(item),
                  subtitle: item['Type'] == 'Movie'
                      ? 'Film'
                      : episode == null
                      ? 'Épisode'
                      : 'S${episode.seasonNumber.toString().padLeft(2, '0')}'
                            ' É${episode.episodeNumber.toString().padLeft(2, '0')}'
                            '${episodeTitle == null ? '' : ' · $episodeTitle'}',
                  visible: _controlsVisible && !_sourcesOpen,
                  onMenuChanged: (open) {
                    if (_active) setState(() => _menuOpen = open);
                    if (!open && _active) _restartIdleTimer();
                  },
                  onPrevious: index > 0
                      ? () => _changeEpisode(episodes[index - 1])
                      : null,
                  onNext: index >= 0 && index + 1 < episodes.length
                      ? () => _changeEpisode(episodes[index + 1])
                      : null,
                  onBack: _leave,
                  onToggleSources: () {
                    setState(() => _sourcesOpen = !_sourcesOpen);
                    _restartIdleTimer();
                  },
                  fullScreen: window.isFullScreen,
                  onToggleFullScreen: _toggleFullScreen,
                ),
              if (phone && _jumpSeconds != 0)
                IgnorePointer(
                  child: Align(
                    alignment: Alignment(_jumpSeconds > 0 ? .65 : -.65, -.36),
                    child: Semantics(
                      liveRegion: true,
                      child: Chip(
                        label: Text(_jumpSeconds > 0 ? '+10 s' : '−10 s'),
                      ),
                    ),
                  ),
                ),
              if (playback != null &&
                  !_sourcesOpen &&
                  !_menuOpen &&
                  !loading &&
                  (_skipNow != null && !(phone && _controlsVisible) ||
                      _canSuggest && premiere != null))
                Positioned.fill(
                  child: SafeArea(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        12,
                        _controlsVisible ? 58 : 12,
                        12,
                        _controlsVisible
                            ? (phone &&
                                      MediaQuery.orientationOf(context) ==
                                          Orientation.portrait
                                  ? 146
                                  : 110)
                            : 16,
                      ),
                      child: Align(
                        alignment: Alignment.bottomRight,
                        child: SingleChildScrollView(
                          reverse: true,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_skipNow != null &&
                                  !(phone && _controlsVisible))
                                _SkipButton(
                                  mobile: phone,
                                  label: _skipNow!.label,
                                  onPressed: _skipCurrentSegment,
                                ),
                              if (_canSuggest && premiere != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: Space.sm),
                                  child: PremiereCard(
                                    key: ValueKey((
                                      premiere.episodeId,
                                      premiere.kind,
                                      autoplay,
                                    )),
                                    suggestion: premiere,
                                    autoplay: autoplay,
                                    onPlay: () => _playPremiere(premiere),
                                    onCancel: () => setState(() {
                                      if (premiere.kind ==
                                          SuggestionKind.similar) {
                                        _dismissed = true;
                                      } else {
                                        _declined = true;
                                      }
                                    }),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              if (syncError)
                const Positioned(
                  top: 60,
                  right: 20,
                  child: Tooltip(
                    message: 'Synchronisation interrompue',
                    child: Icon(Icons.sync_problem, color: Colors.amber),
                  ),
                ),
              if (loading)
                PlayerLoader(
                  title: 'Préparation de la vidéo…',
                  message: 'Connexion à Jellyfin',
                  onCancel: _leave,
                ),
              if (error != null)
                _PlayerMessage(
                  icon: Icons.error_outline_rounded,
                  title: 'Lecture impossible',
                  message: error!,
                  onRetry: item.isEmpty ? _prepare : _retryTranscode,
                  retryLabel: item.isEmpty ? 'Réessayer' : 'Réessayer en HLS',
                  onRestart: item.isEmpty ? null : () => open(Duration.zero),
                  onChooseSource: versions.length > 1
                      ? () => setState(() => _sourcesOpen = true)
                      : null,
                  onBack: _leave,
                ),
              if (finished &&
                  (!_canSuggest || premiere == null) &&
                  !_sourcesOpen)
                _PlayerMessage(
                  icon: Icons.check_rounded,
                  title: 'Lecture terminée',
                  message: title(item),
                  onRestart: () => open(Duration.zero),
                  onBack: _leave,
                ),
              if (_sourcesOpen &&
                  !loading &&
                  (playback != null || versions.length > 1))
                Align(
                  alignment: Alignment.centerRight,
                  child: SourcePanel(
                    play: playback,
                    rows: versions,
                    onClose: _closeSources,
                    onVersion: (source) {
                      _closeSources();
                      _version(source, last);
                    },
                    onTrack: (type, index) {
                      _closeSources();
                      selectTrack(type, index);
                    },
                    onTranscode: () {
                      _closeSources();
                      open(
                        last,
                        force: !transcoding,
                        sourceId: playback?.source['Id'],
                        audio: playback?.audio,
                        subtitle: playback?.subtitle,
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Écran d'échec du lecteur.
///
/// L'attente, elle, a désormais son propre écran ([PlayerLoader]) : ce sont
/// deux situations différentes, et les traiter avec le même widget faisait
/// ressembler une panne à un chargement.
class _PlayerMessage extends StatelessWidget {
  const _PlayerMessage({
    required this.icon,
    required this.title,
    required this.message,
    this.onRetry,
    this.retryLabel = 'Réessayer',
    this.onRestart,
    this.onChooseSource,
    this.onBack,
  });

  final IconData icon;
  final String title;
  final String message;
  final VoidCallback? onRetry;
  final String retryLabel;
  final VoidCallback? onRestart;
  final VoidCallback? onChooseSource;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: ClaySurface(
              depth: Depth.floating,
              color: p.surface,
              borderRadius: Radii.rLg,
              padding: const EdgeInsets.all(Space.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 34, color: p.textLow),
                  const SizedBox(height: Space.lg),
                  Text(
                    title,
                    style: Theme.of(context).textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: Space.xs),
                  Text(
                    message,
                    style: Theme.of(context).textTheme.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                  if (onRetry != null) ...[
                    const SizedBox(height: Space.lg),
                    ClayButton(
                      label: retryLabel,
                      wrapLabel: true,
                      variant: ClayVariant.primary,
                      icon: Icons.refresh_rounded,
                      onPressed: onRetry,
                    ),
                  ],
                  if (onRestart != null) ...[
                    const SizedBox(height: Space.sm),
                    ClayButton(
                      label: 'Lire depuis le début',
                      wrapLabel: true,
                      onPressed: onRestart,
                    ),
                  ],
                  if (onChooseSource != null) ...[
                    const SizedBox(height: Space.lg),
                    ClayButton(
                      label: 'Choisir une autre version',
                      wrapLabel: true,
                      onPressed: onChooseSource,
                    ),
                  ],
                  if (onBack != null) ...[
                    const SizedBox(height: Space.lg),
                    ClayButton(
                      label: 'Retour',
                      icon: Icons.arrow_back_rounded,
                      onPressed: onBack,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Le bouton qui saute un générique.
///
/// Il apparaît **à droite et en bas**, là où l'œil ne suit pas l'action, et
/// se décale au-dessus des commandes quand elles sont visibles : recouvrir la
/// barre de progression au moment précis où l'on cherche à se déplacer serait
/// le pire endroit possible.
///
/// Il propose, il n'agit pas de lui-même. Les bornes de chapitre sont parfois
/// décalées de quelques secondes, et un lecteur qui saute tout seul au mauvais
/// moment coûte plus de confiance qu'il n'en fait gagner.
class _SkipButton extends StatelessWidget {
  const _SkipButton({
    required this.label,
    required this.onPressed,
    required this.mobile,
  });

  final String label;
  final bool mobile;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    if (mobile) {
      return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: ClayButton(
          label: label,
          icon: Icons.fast_forward_rounded,
          onPressed: onPressed,
          wrapLabel: true,
        ),
      );
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Motion.base,
      curve: Motion.emphasized,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, (1 - t) * 12),
          child: child,
        ),
      ),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onPressed,
          child: ClaySurface(
            depth: Depth.floating,
            color: p.surfaceHigh.withValues(alpha: 0.92),
            borderRadius: Radii.rPill,
            padding: const EdgeInsets.symmetric(
              horizontal: Space.lg,
              vertical: Space.sm,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.fast_forward_rounded, size: 18, color: p.accentGlow),
                const SizedBox(width: Space.xs),
                Flexible(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                const SizedBox(width: Space.xs),
                // Le raccourci est écrit sur le bouton : c'est le seul
                // endroit où l'on peut l'apprendre au moment où il sert.
                _Key(letter: 'S', palette: p),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({required this.letter, required this.palette});

  final String letter;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(
      borderRadius: Radii.rSm,
      border: Border.all(color: palette.hairline),
    ),
    child: Text(
      letter,
      style: Theme.of(context).textTheme.labelSmall
          ?.copyWith(color: palette.textLow),
    ),
  );
}
