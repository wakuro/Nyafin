import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:media_kit/media_kit.dart';

import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/clay/clay_progress.dart' show formatDuration;
import 'player_glass.dart';

class PlayerControls extends StatelessWidget {
  const PlayerControls({
    super.key,
    required this.player,
    required this.title,
    required this.subtitle,
    required this.visible,
    required this.onBack,
    required this.onSeek,
    required this.onToggleLanguages,
    this.onPrevious,
    this.onNext,
    this.mobile = false,
    this.onEpisodes,
    this.onJump,
    this.onInteraction,
    this.skipLabel,
    this.skipProgress = 0,
    this.onSkip,
    this.fullScreen = false,
    this.onToggleFullScreen,
  });

  final Player player;
  final String title;
  final String subtitle;
  final bool visible;
  final VoidCallback onBack;
  final ValueChanged<Duration> onSeek;
  final VoidCallback onToggleLanguages;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final bool mobile;
  final VoidCallback? onEpisodes;
  final ValueChanged<int>? onJump;
  final VoidCallback? onInteraction;
  final String? skipLabel;
  final double skipProgress;
  final VoidCallback? onSkip;
  final bool fullScreen;
  final VoidCallback? onToggleFullScreen;

  static double panelBottom(bool mobile) => mobile ? 77 : 107;

  static final _episode = RegExp(r'^S0*(\d+) É0*(\d+)(?: · .*)?$');

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => onInteraction?.call(),
    onPointerMove: (_) => onInteraction?.call(),
    onPointerUp: (_) => onInteraction?.call(),
    child: Stack(
      fit: StackFit.expand,
      children: [
        ExcludeFocus(
          excluding: !visible,
          child: ExcludeSemantics(
            excluding: !visible,
            child: IgnorePointer(
              ignoring: !visible,
              child: AnimatedOpacity(
                duration: Motion.duration(context, Motion.base),
                opacity: visible ? 1 : 0,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    const IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: [0, .23, .56, .72, .89, 1],
                            colors: [
                              Color(0xa30e0810),
                              Color(0x040e0810),
                              Color(0x000e0810),
                              Color(0x0a0e0810),
                              Color(0x610e0810),
                              Color(0xcf0e0810),
                            ],
                          ),
                        ),
                      ),
                    ),
                    SafeArea(
                      child: IconButtonTheme(
                        data: IconButtonThemeData(
                          style: IconButton.styleFrom(
                            foregroundColor: PlayerGlass.high,
                            fixedSize: const Size.square(48),
                            padding: EdgeInsets.zero,
                            iconSize: 26,
                          ),
                        ),
                        child: LayoutBuilder(builder: _layout),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        // Le bouton de saut reste utilisable quand la barre s'efface.
        if (skipLabel != null && onSkip != null)
          SafeArea(
            child: Padding(
              padding: EdgeInsets.only(
                left: 12,
                right: mobile ? 24 : 38,
                bottom: visible ? panelBottom(mobile) : (mobile ? 35 : 52),
              ),
              child: Align(
                alignment: Alignment.bottomRight,
                child: _SkipButton(
                  mobile: mobile,
                  label: skipLabel!,
                  progress: skipProgress,
                  onTap: onSkip!,
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _layout(BuildContext context, BoxConstraints box) {
    final episode = _episode.firstMatch(subtitle);
    final narrow = box.maxWidth < 520;
    final pad = narrow ? 4.0 : (mobile ? 14.0 : 26.0);
    final actions = <Widget>[
      if (onEpisodes != null)
        Semantics(
          customSemanticsActions: {
            const CustomSemanticsAction(label: 'Épisode précédent'):
                ?onPrevious,
            const CustomSemanticsAction(label: 'Épisode suivant'): ?onNext,
          },
          child: IconButton(
            icon: const Icon(Icons.video_library_outlined),
            tooltip: 'Épisodes',
            onPressed: onEpisodes,
          ),
        ),
      IconButton(
        icon: const Icon(Icons.subtitles_outlined),
        tooltip: 'Audio et sous-titres',
        onPressed: onToggleLanguages,
      ),
      if (onToggleFullScreen != null)
        IconButton(
          iconSize: 32,
          icon: Icon(
            fullScreen
                ? Icons.fullscreen_exit_rounded
                : Icons.fullscreen_rounded,
          ),
          tooltip:
              '${fullScreen ? 'Quitter le plein écran' : 'Plein écran'}${mobile ? '' : ' (F)'}',
          onPressed: onToggleFullScreen,
        ),
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(pad, mobile ? 11 : 22, pad, mobile ? 8 : 20),
      child: Column(
        children: [
          Row(
            spacing: narrow ? 0 : 5,
            children: [
              IconButton(
                iconSize: 27,
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: mobile ? 'Retour' : 'Retour (Échap)',
                onPressed: onBack,
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(left: narrow ? 0 : 8),
                  child: Flex(
                    direction: narrow ? Axis.vertical : Axis.horizontal,
                    crossAxisAlignment: narrow
                        ? CrossAxisAlignment.start
                        : CrossAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    spacing: narrow ? 0 : 16,
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: PlayerGlass.high,
                            fontSize: mobile ? 18 : 21,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Flexible(
                        child: Text(
                          episode == null
                              ? subtitle
                              : 'S${episode[1]} É${episode[2]}',
                          semanticsLabel: subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: const Color(0xfff8f2f5),
                            fontSize: mobile ? 16 : 18,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (narrow) ...actions,
            ],
          ),
          const Spacer(),
          Row(
            spacing: narrow ? 0 : 5,
            children: [
              StreamBuilder<bool>(
                stream: player.stream.playing,
                initialData: player.state.playing,
                builder: (_, snap) {
                  final playing = snap.data ?? false;
                  return IconButton(
                    iconSize: 32,
                    icon: Icon(
                      playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    ),
                    tooltip:
                        '${playing ? 'Pause' : 'Lire'}${mobile ? '' : ' (Espace)'}',
                    onPressed: player.playOrPause,
                  );
                },
              ),
              _Volume(
                player: player,
                mobile: mobile,
                expandable: !mobile && box.maxWidth >= 680,
              ),
              Expanded(
                child: Padding(
                  padding: narrow
                      ? EdgeInsets.zero
                      : const EdgeInsets.only(left: 16, right: 7),
                  child: _Timeline(
                    player: player,
                    onSeek: onSeek,
                    onJump: onJump,
                  ),
                ),
              ),
              if (!narrow) ...actions,
            ],
          ),
        ],
      ),
    );
  }
}

class _SkipButton extends StatelessWidget {
  const _SkipButton({
    required this.mobile,
    required this.label,
    required this.progress,
    required this.onTap,
  });

  final bool mobile;
  final String label;
  final double progress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => PlayerGlass(
    radius: 99,
    color: const Color(0xb0150d15),
    child: Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: mobile ? 42 : 46),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(11, 4, 25, 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(
                  child: SizedBox.square(
                    dimension: 24,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CircularProgressIndicator(
                          value: progress.clamp(0, 1),
                          strokeWidth: 2,
                          trackGap: 0,
                          padding: EdgeInsets.zero,
                          color: PlayerGlass.accent,
                          backgroundColor: const Color(0x55ffffff),
                        ),
                        const Icon(
                          Icons.skip_next_rounded,
                          color: PlayerGlass.high,
                          size: 15,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: PlayerGlass.high,
                      fontSize: mobile ? 16 : 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

String _time(Duration value) => formatDuration(value).padLeft(5, '0');

class _Timeline extends StatefulWidget {
  const _Timeline({
    required this.player,
    required this.onSeek,
    required this.onJump,
  });

  final Player player;
  final ValueChanged<Duration> onSeek;
  final ValueChanged<int>? onJump;

  @override
  State<_Timeline> createState() => _TimelineState();
}

class _TimelineState extends State<_Timeline> {
  Duration? _preview;

  @override
  Widget build(BuildContext context) {
    final player = widget.player;
    return StreamBuilder<Duration>(
      stream: player.stream.duration,
      initialData: player.state.duration,
      builder: (_, total) => StreamBuilder<Duration>(
        stream: player.stream.position,
        initialData: player.state.position,
        builder: (_, current) => StreamBuilder<Duration>(
          stream: player.stream.buffer,
          initialData: player.state.buffer,
          builder: (_, buffer) => _buildBar(
            total.data ?? Duration.zero,
            _preview ?? current.data ?? Duration.zero,
            buffer.data ?? Duration.zero,
          ),
        ),
      ),
    );
  }

  Widget _buildBar(Duration duration, Duration position, Duration buffered) {
    final max = duration.isNegative ? 0.0 : duration.inMilliseconds.toDouble();
    Duration target(int seconds) => Duration(
      milliseconds: (position.inMilliseconds + seconds * 1000).clamp(
        0,
        max.toInt(),
      ),
    );
    void jump(int seconds) {
      final callback = widget.onJump;
      if (callback != null) {
        callback(seconds);
      } else {
        widget.onSeek(target(seconds));
      }
    }

    final bar = Semantics(
      slider: true,
      excludeSemantics: true,
      label: 'Position de lecture',
      value: '${_time(position)} sur ${_time(duration)}',
      decreasedValue: _time(target(-10)),
      increasedValue: _time(target(10)),
      onDecrease: position > Duration.zero ? () => jump(-10) : null,
      onIncrease: position < duration ? () => jump(10) : null,
      child: SizedBox(
        height: 48,
        child: SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 4,
            trackGap: 0,
            trackShape: const RectangularSliderTrackShape(),
            activeTrackColor: PlayerGlass.accent,
            inactiveTrackColor: const Color(0x60ffffff),
            secondaryActiveTrackColor: Colors.white54,
            thumbColor: PlayerGlass.accent,
            thumbShape: const RoundSliderThumbShape(
              enabledThumbRadius: 5,
              elevation: 0,
            ),
            showValueIndicator: ShowValueIndicator.onDrag,
          ),
          child: Slider(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            value: position.inMilliseconds.toDouble().clamp(0, max),
            max: max,
            secondaryTrackValue: buffered.inMilliseconds.toDouble().clamp(
              0,
              max,
            ),
            label: _time(position),
            onChanged: max <= 0
                ? null
                : (value) => setState(
                    () => _preview = Duration(milliseconds: value.round()),
                  ),
            onChangeEnd: (value) {
              setState(() => _preview = null);
              widget.onSeek(Duration(milliseconds: value.round()));
            },
          ),
        ),
      ),
    );
    Widget time(Duration value, double width) => ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          _time(value),
          maxLines: 1,
          style: const TextStyle(
            color: PlayerGlass.high,
            fontSize: 16,
            fontWeight: FontWeight.w600,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final gap = box.maxWidth < 320 ? 2.0 : 14.0;
        return Row(
          spacing: gap,
          children: [
            time(position, box.maxWidth * .28),
            Expanded(child: bar),
            time(duration, box.maxWidth * .28),
          ],
        );
      },
    );
  }
}

class _Volume extends StatefulWidget {
  const _Volume({
    required this.player,
    required this.mobile,
    required this.expandable,
  });
  final Player player;
  final bool mobile, expandable;

  @override
  State<_Volume> createState() => _VolumeState();
}

class _VolumeState extends State<_Volume> {
  double _previous = 100;
  bool _hover = false;

  @override
  Widget build(BuildContext context) => StreamBuilder<double>(
    stream: widget.player.stream.volume,
    initialData: widget.player.state.volume,
    builder: (_, snap) {
      final volume = (snap.data ?? 100).clamp(0.0, 100.0);
      void adjust(double delta) => widget.player.setVolume(
        (widget.player.state.volume + delta).clamp(0.0, 100.0),
      );
      return MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              value: 'Volume ${volume.round()} %',
              increasedValue: 'Volume ${(volume + 5).round().clamp(0, 100)} %',
              decreasedValue: 'Volume ${(volume - 5).round().clamp(0, 100)} %',
              onIncrease: volume < 100 ? () => adjust(5) : null,
              onDecrease: volume > 0 ? () => adjust(-5) : null,
              child: Listener(
                onPointerSignal: (event) {
                  if (event is PointerScrollEvent) {
                    adjust(-event.scrollDelta.dy.sign * 5);
                  }
                },
                child: GestureDetector(
                  onVerticalDragUpdate: (details) => adjust(-details.delta.dy),
                  child: IconButton(
                    icon: Icon(
                      volume == 0
                          ? Icons.volume_off_rounded
                          : Icons.volume_up_rounded,
                    ),
                    tooltip:
                        '${volume == 0 ? 'Rétablir le son' : 'Couper le son'}${widget.mobile ? '' : ' (M)'}',
                    onPressed: () {
                      if (volume > 0) _previous = volume;
                      widget.player.setVolume(volume == 0 ? _previous : 0);
                    },
                  ),
                ),
              ),
            ),
            if (widget.expandable && _hover)
              SizedBox(
                width: 112,
                child: SliderTheme(
                  data: const SliderThemeData(
                    trackHeight: 2,
                    activeTrackColor: Colors.white,
                    inactiveTrackColor: Colors.white38,
                    thumbColor: Colors.white,
                    thumbShape: RoundSliderThumbShape(enabledThumbRadius: 5),
                  ),
                  child: Slider(
                    value: volume,
                    max: 100,
                    onChanged: widget.player.setVolume,
                    semanticFormatterCallback: (value) =>
                        'Volume ${value.round()} %',
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}
