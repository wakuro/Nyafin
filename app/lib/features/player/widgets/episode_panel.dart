import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../core/platform/viewport.dart';
import '../../../domain/entities/episode.dart';
import '../../../shared/widgets/media/smart_image.dart';
import 'player_glass.dart';

/// Galerie des épisodes de la saison fournie, dans leur ordre de lecture.
class EpisodePanel extends StatelessWidget {
  const EpisodePanel({
    super.key,
    required this.episodes,
    required this.currentId,
    required this.onSelect,
    required this.onClose,
  });

  final List<Episode> episodes;
  final String currentId;
  final ValueChanged<Episode> onSelect;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    if (episodes.isEmpty) return const SizedBox.shrink();
    final mobile = isPhoneSize(MediaQuery.sizeOf(context));
    final current = episodes.indexWhere((episode) => episode.id == currentId);
    final card = mobile ? 161.0 : 222.0;
    final gap = mobile ? 12.0 : 17.0;
    final scaler = MediaQuery.textScalerOf(context);
    final heading = mobile ? 19.0 : 22.0;
    final font = mobile ? 14.0 : 17.0;
    final header = math.max(mobile ? 47.0 : 53.0, scaler.scale(heading) * 1.4);
    final caption = math.max(
      mobile ? 39.0 : 46.0,
      scaler.scale(font) * 1.4 + 16,
    );
    final count = math.min(episodes.length, 4);
    return SizedBox(
      width: count * (card + gap) - gap + 40,
      height: header + (card * .56).floor() + 2 + caption,
      child: PlayerGlass(
        onClose: onClose,
        radius: 23,
        color: const Color(0xdd21141e),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 20 - gap / 2),
          child: LayoutBuilder(
            builder: (context, box) {
              final width = math.min(card, box.maxWidth - gap);
              final visible = (box.maxWidth / (width + gap)).floor();
              final first = (current - visible ~/ 2).clamp(
                0,
                episodes.length - visible,
              );
              return Column(
                children: [
                  SizedBox(
                    height: math.min(header, box.maxHeight * .4),
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: gap / 2),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'Saison ${episodes.first.seasonNumber}',
                                style: TextStyle(
                                  color: PlayerGlass.high,
                                  fontSize: heading,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '${current < 0 ? '–' : current + 1} / ${episodes.length}',
                                style: const TextStyle(
                                  color: PlayerGlass.muted,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: _Gallery(
                      key: ValueKey((currentId, first, width)),
                      initialOffset: first * (width + gap),
                      itemCount: episodes.length,
                      width: width,
                      gap: gap,
                      itemBuilder: (_, i) => _EpisodeCard(
                        episode: episodes[i],
                        selected: i == current,
                        onTap: i == current
                            ? onClose
                            : () => onSelect(episodes[i]),
                        font: font,
                        caption: caption,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Gallery extends StatefulWidget {
  const _Gallery({
    super.key,
    required this.initialOffset,
    required this.itemCount,
    required this.itemBuilder,
    required this.width,
    required this.gap,
  });

  final double initialOffset, width, gap;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  @override
  State<_Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<_Gallery> {
  late final _scroll = ScrollController(
    initialScrollOffset: widget.initialOffset,
    keepScrollOffset: false,
  );

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final behavior = ScrollConfiguration.of(context);
    return Listener(
      onPointerSignal: (event) {
        if (event is PointerScrollEvent && event.scrollDelta.dx == 0) {
          GestureBinding.instance.pointerSignalResolver.register(event, (_) {
            _scroll.position.pointerScroll(event.scrollDelta.dy);
          });
        }
      },
      child: ScrollConfiguration(
        behavior: behavior.copyWith(
          dragDevices: {...behavior.dragDevices, PointerDeviceKind.mouse},
        ),
        // L'étendue fixe permet d'atteindre l'épisode courant sans construire
        // les centaines de vignettes qui peuvent le précéder.
        child: ListView.builder(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.zero,
          itemCount: widget.itemCount,
          itemExtent: widget.width + widget.gap,
          itemBuilder: (context, index) => Padding(
            padding: EdgeInsets.symmetric(horizontal: widget.gap / 2 - 2),
            child: widget.itemBuilder(context, index),
          ),
        ),
      ),
    );
  }
}

class _EpisodeCard extends StatelessWidget {
  const _EpisodeCard({
    required this.episode,
    required this.selected,
    required this.onTap,
    required this.font,
    required this.caption,
  });

  final Episode episode;
  final bool selected;
  final VoidCallback onTap;
  final double font, caption;

  @override
  Widget build(BuildContext context) {
    final number = episode.episodeNumber;
    final title = episode.titleFr ?? episode.title ?? 'Épisode $number';
    final duration = episode.durationSeconds ?? 0;
    final progress = duration > 0
        ? ((episode.progressSeconds ?? 0) / duration).clamp(0.0, 1.0)
        : 0.0;
    final still = episode.stillImageUrl?.trim();
    final completed = episode.isCompleted && !selected;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Épisode $number${completed ? ', vu' : ''}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                foregroundDecoration: selected
                    ? BoxDecoration(
                        border: Border.all(color: PlayerGlass.accent, width: 3),
                        borderRadius: BorderRadius.circular(14),
                      )
                    : null,
                padding: const EdgeInsets.only(top: 2, left: 2, right: 2),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      SmartImage(
                        url: (still?.isNotEmpty ?? false)
                            ? still
                            : episode.thumbnailUrl,
                        placeholderColor: const Color(0xff352531),
                      ),
                      if (completed)
                        const ColoredBox(
                          color: Colors.black45,
                          child: Icon(
                            Icons.check_rounded,
                            color: PlayerGlass.high,
                          ),
                        ),
                      Positioned(
                        left: 4,
                        top: 3,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: const Color(0xe5190f17),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1,
                            ),
                            child: ExcludeSemantics(
                              child: Text(
                                'É${number.toString().padLeft(2, '0')}',
                                style: TextStyle(
                                  color: PlayerGlass.high,
                                  fontSize: font * .55,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (!completed && progress > 0)
                        Positioned(
                          left: 7,
                          right: 7,
                          bottom: 4,
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 3,
                            trackGap: 0,
                            stopIndicatorRadius: 0,
                            color: PlayerGlass.accent,
                            backgroundColor: Colors.white38,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            SizedBox(
              height: caption,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: selected ? PlayerGlass.accent : PlayerGlass.high,
                      fontSize: font,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
