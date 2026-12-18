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
import 'open_media.dart';
import 'skip_segments.dart';
import 'widgets/player_loader.dart';
import 'widgets/player_controls.dart';
import 'widgets/premiere_card.dart';
import 'widgets/language_panel.dart';
import 'widgets/episode_panel.dart';

enum _Panel { languages, episodes }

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
    this.restart = false,
    super.key,
  });

  final String episodeId;

  final String? animeId;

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
  _Panel? _panel;
  bool _buffering = false;

  bool _leaving = false, _declined = false, _dismissed = false;
  bool get _active => mounted && !_leaving;
  bool get _canSuggest => _active && finished && !_dismissed;
  List<ContinueWatchingItem>? _initialRail;
  late final api = ref.read(apiProvider);
  late final VoidCallback refreshCatalog;
  Json item = {};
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
  bool loading = true, finished = false, syncError = false;
  int _subtitleRequest = 0;
  bool _reported = false;
  String? error;
  Duration last = Duration.zero;
  int attempt = 0;

  /// Les génériques qu'on sait sauter, et celui où l'on se trouve.
  List<SkipSegment> _skips = const [];
  SkipSegment? _skipNow;
  int _skipSecond = -1;

  PlayerFullScreen get _fullScreen => ref.read(_windowProvider);

  @override
  void initState() {
    super.initState();
    final repo = ref.read(catalogRepositoryProvider);
    final parent = widget.animeId;
    final id = widget.episodeId;
    refreshCatalog = () {
      if (item['Type'] != 'Trailer') {
        repo.changed(parent ?? item['SeriesId'] as String? ?? id);
      }
    };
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
          if (segment != _skipNow ||
              (segment != null && _skipSecond != p.inSeconds)) {
            setState(() {
              _skipNow = segment;
              _skipSecond = p.inSeconds;
            });
          }
        }
      }),
      player.stream.completed.listen((done) {
        if (done && !loading && !finished && _active && error == null) {
          if (player.state.duration > Duration.zero) {
            last = player.state.duration;
          }
          setState(() {
            finished = true;
            _skipNow = null;
            _panel = null;
          });
          _restartIdleTimer();
          send('Stopped');
        }
      }),
      player.stream.error.listen((_) {
        if (_active && !loading && !finished && error == null) _fallback();
      }),
    ]);
    timer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!loading && !finished && player.state.playing) send('Progress');
    });
    _prepare();
  }

  Future<bool> _preferFrench() async {
    final cache = ref.read(playbackCacheProvider);
    final prefs =
        cache.value ??
        (await cache.refresh()).valueOrNull ??
        const Preferences();
    return Preferences.preferredVersion(prefs.preferredLangs) == 'vf';
  }

  Future<void> _prepare({bool restart = false}) => _open(() async {
    final result = await Playback.prepare(
      api,
      widget.episodeId,
      restart: restart || widget.restart,
      vf: _preferFrench(),
    );
    item = result.item;
    return result.play;
  });

  Future<void> send(String event) async {
    final current = playback;
    if (current == null || !_reported) return;
    try {
      await current.report(event, last, !player.state.playing);
      if (_active && syncError) setState(() => syncError = false);
    } catch (_) {
      if (_active && !syncError) setState(() => syncError = true);
    }
  }

  void _fallback() {
    final play = playback;
    if (play == null || play.method == 'Transcode') {
      setState(() {
        loading = false;
        error = 'Impossible de décoder la vidéo.';
      });
      return;
    }
    final position = last;
    unawaited(
      _open(() async => play.fallback(position, vf: await _preferFrench())),
    );
  }

  Future<void> _reopen(
    Playback play, {
    required bool force,
    int? audio,
    int? subtitle,
  }) {
    final start = ticks(last);
    return _open(
      () => Playback.open(
        api,
        play.id,
        start,
        remux: !force,
        transcode: force,
        sourceId: play.source['Id'],
        audio: audio ?? play.audio,
        subtitle: subtitle ?? play.subtitle,
      ),
    );
  }

  Future<void> _open(Future<Playback> Function() negotiate) async {
    final key = ++attempt;
    final resumeIndex = ref
        .read(catalogRepositoryProvider)
        .prioritizePlayback();
    setState(() {
      loading = true;
      error = null;
      finished = false;
      _panel = null;
      _skipNow = null;
      _skips = const [];
    });
    try {
      if (playback != null) {
        unawaited(send('Stopped'));
        playback = null;
        _reported = false;
        await player.stop();
      }
      if (!_active || key != attempt) return;
      final play = await negotiate();
      if (!_active || key != attempt) return;
      playback = play;
      last = play.start;
      await openMedia(player, play, firstLoad: key == 1);
      if (!_active || key != attempt) return;
      _initialRail ??= ref.read(nextEpisodesProvider).valueOrNull;
      _reported = true;
      setState(() => loading = false);
      _restartIdleTimer();
      send('Playing');
      unawaited(_loadSegments(play));
      if (play.method == 'DirectPlay' && play.audio != null) {
        await selectTrack('Audio', play.audio!);
      }
      if (_active && key == attempt) {
        await selectTrack('Subtitle', play.subtitle ?? -1);
      }
    } catch (e) {
      if (!_active || key != attempt) return;
      if (playback != null) {
        _fallback();
        return;
      }
      setState(() {
        loading = false;
        error = problem(e);
      });
    } finally {
      resumeIndex();
    }
  }

  Future<void> _loadSegments(Playback play) async {
    final chapters = [
      for (final ch in (item['Chapters'] as List? ?? []).whereType<Json>())
        if (ch['StartPositionTicks'] is int)
          Chapter(
            title: ch['Name'] ?? '',
            start: fromTicks(ch['StartPositionTicks']),
          ),
    ];
    final duration = player.state.duration > Duration.zero
        ? player.state.duration
        : fromTicks(item['RunTimeTicks']);
    _skips = segmentsFromChapters(chapters, duration);
    try {
      final result = await api.get('MediaSegments/${play.id}');
      if (!_active || playback != play) return;
      _skips = jellyfinSegments(items(result), chapters, duration);
    } catch (_) {
      // Serveurs sans MediaSegments : conserver les chapitres nommés.
    }
  }

  Future<void> selectTrack(String type, int index) async {
    final play = playback;
    if (play == null) return;
    final audio = type == 'Audio';
    final request = audio ? 0 : ++_subtitleRequest;
    final streaming = play.method != 'DirectPlay';
    final tracks = play.tracks(type);
    final track = tracks.where((s) => s['Index'] == index).firstOrNull;
    try {
      if (streaming &&
          ((audio && index != play.audio) ||
              (!audio &&
                  (track?['IsTextSubtitleStream'] == false ||
                      tracks.any(
                        (s) =>
                            s['Index'] == play.subtitle &&
                            s['IsTextSubtitleStream'] == false,
                      )) &&
                  index != play.subtitle))) {
        await _reopen(
          play,
          force: play.method == 'Transcode',
          audio: audio ? index : play.audio,
          subtitle: audio ? play.subtitle : index,
        );
        return;
      }
      if (!audio && index < 0) {
        await player.setSubtitleTrack(SubtitleTrack.no());
      } else if (track == null) {
        return;
      } else if (!audio && (track['IsExternal'] == true || streaming)) {
        if (track['IsTextSubtitleStream'] == false) return;
        final text = await api.get(
          'Videos/${play.id}/${play.source['Id']}/Subtitles/$index/Stream.srt',
        );
        if (!_active || playback != play || request != _subtitleRequest) return;
        await player.setSubtitleTrack(
          SubtitleTrack.data(
            text,
            title: track['DisplayTitle'],
            language: track['Language'],
          ),
        );
      } else if (!streaming) {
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
      if (!_active ||
          playback != play ||
          (!audio && request != _subtitleRequest)) {
        return;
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
          const SnackBar(content: Text('Cette piste est indisponible.')),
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
  /// tant qu'un panneau est ouvert : masquer une liste qu'on est
  /// en train de lire serait absurde.
  void _restartIdleTimer() {
    _idleTimer?.cancel();
    if (!_controlsVisible) setState(() => _controlsVisible = true);
    _idleTimer = Timer(const Duration(seconds: 3), () {
      if (!_active ||
          _panel != null ||
          (_mobile && playback != null && !player.state.playing) ||
          MediaQuery.accessibleNavigationOf(context)) {
        return;
      }
      setState(() => _controlsVisible = false);
    });
  }

  /// Montre l'habillage s'il est masqué, le masque s'il est visible.
  void _toggleControls() {
    if (_panel != null) return _closePanel();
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

  void _closePanel() => _togglePanel(null);

  void _togglePanel(_Panel? panel) {
    setState(() => _panel = _panel == panel ? null : panel);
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
        _panel != null ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _leaving = true;
    context.replace('/player/${next.episodeId}?animeId=${next.card.id}');
  }

  void _changeEpisode(Episode target) {
    if (!_active) return;
    if (target.id == widget.episodeId) return _closePanel();
    _leaving = true;
    // Remplacer seulement la page du lecteur pour conserver la fiche (ou
    // l'écran d'origine) sous le geste de retour, même après plusieurs sauts.
    context.replace(
      '/player/${target.id}?animeId=${widget.animeId ?? item['SeriesId']}',
    );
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
      if (event is KeyDownEvent) _leave();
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
        if (_panel != null) {
          _closePanel();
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
      if (_panel != null) {
        _closePanel();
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

    final animeId = widget.animeId ?? item['SeriesId'] as String?;
    final ready = !loading && error == null && animeId != null;
    final rail = !ready
        ? const <ContinueWatchingItem>[]
        : ref.watch(nextEpisodesProvider).asData?.value ??
              const <ContinueWatchingItem>[];
    final detail = !ready || item['Type'] == 'Movie'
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
        premiere != null && premiere.kind != SuggestionKind.similar;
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
              if (playback != null && !loading && error == null)
                PlayerControls(
                  mobile: phone,
                  skipLabel: _panel == null ? _skipNow?.label : null,
                  skipProgress: _skipNow?.progress(player.state.position) ?? 0,
                  onSkip: _skipCurrentSegment,
                  onJump: _jump,
                  onEpisodes: episode == null
                      ? null
                      : () => _togglePanel(_Panel.episodes),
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
                  visible: _controlsVisible,
                  onPrevious: index > 0
                      ? () => _changeEpisode(episodes[index - 1])
                      : null,
                  onNext: index >= 0 && index + 1 < episodes.length
                      ? () => _changeEpisode(episodes[index + 1])
                      : null,
                  onBack: _leave,
                  onToggleLanguages: () => _togglePanel(_Panel.languages),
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
                  _panel == null &&
                  !loading &&
                  _canSuggest &&
                  premiere != null)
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
                              if (premiere.kind == SuggestionKind.similar) {
                                _dismissed = true;
                              } else {
                                _declined = true;
                              }
                            }),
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
                  onRetry: _prepare,
                  onRestart: item.isEmpty
                      ? null
                      : () => _prepare(restart: true),
                  onBack: _leave,
                ),
              if (finished &&
                  (!_canSuggest || premiere == null) &&
                  _panel == null)
                _PlayerMessage(
                  icon: Icons.check_rounded,
                  title: 'Lecture terminée',
                  message: title(item),
                  onRestart: () => _prepare(restart: true),
                  onBack: _leave,
                ),
              if (_panel != null &&
                  !loading &&
                  error == null &&
                  playback != null)
                SafeArea(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      phone ? 12 : 32,
                      12,
                      phone ? 12 : 32,
                      PlayerControls.panelBottom(phone),
                    ),
                    child: Align(
                      alignment: _panel == _Panel.languages
                          ? Alignment.bottomRight
                          : Alignment.bottomCenter,
                      child: _panel == _Panel.languages
                          ? LanguagePanel(
                              play: playback!,
                              onClose: _closePanel,
                              onTrack: selectTrack,
                            )
                          : EpisodePanel(
                              episodes: episodes
                                  .where(
                                    (e) =>
                                        e.seasonNumber == episode?.seasonNumber,
                                  )
                                  .toList(),
                              currentId: widget.episodeId,
                              onSelect: _changeEpisode,
                              onClose: _closePanel,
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
    this.onRestart,
    this.onBack,
  });

  final IconData icon;
  final String title;
  final String message;
  final VoidCallback? onRetry;
  final VoidCallback? onRestart;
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
                      label: 'Réessayer',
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
