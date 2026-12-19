import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../../domain/entities/continue_watching.dart';
import '../../../shared/widgets/app_shell.dart';
import '../../../shared/widgets/clay/clay_button.dart';
import '../../../shared/widgets/media/smart_image.dart';

/// Catégories : pile droite sur téléphone, éventail sur grand écran.
/// Seule la carte active possède un menu et une progression.
class ResumeFan extends StatefulWidget {
  const ResumeFan({
    super.key,
    required this.items,
    required this.title,
    required this.cardWidth,
    required this.cardHeight,
    required this.cardBuilder,
    required this.imageUrl,
    this.captionBuilder,
    this.trailing,
    this.inline = false,
  }) : assert(items.length > 1);

  final List<ContinueWatchingItem> items;
  final String title;
  final double cardWidth, cardHeight;
  final IndexedWidgetBuilder cardBuilder;
  final IndexedWidgetBuilder? captionBuilder;
  final String? Function(int index) imageUrl;
  final Widget? trailing;
  final bool inline;

  @override
  State<ResumeFan> createState() => _ResumeFanState();
}

class _ResumeFanState extends State<ResumeFan>
    with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(
    vsync: this,
    lowerBound: -1,
    upperBound: 1,
    value: 0,
  );
  int _index = 0;
  bool _dragging = false;

  @override
  void didUpdateWidget(ResumeFan oldWidget) {
    super.didUpdateWidget(oldWidget);
    final id = oldWidget.items[_index].episodeId;
    final next = widget.items.indexWhere((item) => item.episodeId == id);
    if (next != _index || oldWidget.items.length != widget.items.length) {
      _turn.value = 0;
      _dragging = false;
      _index = next < 0 ? 0 : next;
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  Future<void> _move(int step) async {
    if (_turn.isAnimating || _dragging) return;
    final reduced = Motion.reduced(context);
    final duration = step.abs() == 1 ? Motion.base : Motion.fast;
    // Un clic sur la deuxième voisine parcourt les deux places. Un geste
    // horizontal ou une flèche n'en parcourt toujours qu'une.
    do {
      final delta = reduced ? step : step.sign;
      if (!reduced) {
        await _turn.animateTo(
          delta.toDouble(),
          duration: duration,
          curve: Motion.standard,
        );
      }
      if (!mounted) return;
      setState(() {
        _index = (_index + delta) % widget.items.length;
        _turn.value = 0;
      });
      step -= delta;
    } while (step != 0);
  }

  void _release([double velocity = 0]) {
    if (!_dragging) return;
    _dragging = false;
    final step = velocity.abs() > 460 && velocity * _turn.value < 0
        ? -velocity.sign.toInt()
        : _turn.value.abs() >= .3
        ? _turn.value.sign.toInt()
        : 0;
    _move(step);
  }

  void _cancelDrag() {
    if (!_dragging) return;
    _dragging = false;
    _move(0);
  }

  bool get _moving => _dragging || _turn.isAnimating;

  KeyEventResult _blockEarlyActivation(FocusNode _, KeyEvent event) {
    if (_moving &&
        const [
          LogicalKeyboardKey.enter,
          LogicalKeyboardKey.numpadEnter,
          LogicalKeyboardKey.space,
        ].contains(event.logicalKey)) {
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final phone = AppShell.isPhone(context);
    final theme = Theme.of(context).textTheme;
    final gutter = widget.inline
        ? 0.0
        : phone
        ? 20.0
        : MediaQuery.sizeOf(context).width < 720
        ? Space.md
        : Space.gutter;
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 21;
    final heading = Semantics(
      header: true,
      child: Text(
        widget.title,
        style: theme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w700,
          fontSize: phone ? 14 : null,
        ),
      ),
    );
    final caption = widget.captionBuilder == null
        ? null
        : AnimatedBuilder(
            animation: _turn,
            child: widget.captionBuilder!(context, _index),
            builder: (_, child) =>
                IgnorePointer(ignoring: _moving, child: child),
          );
    final counter = Semantics(
      liveRegion: true,
      child: Text(
        '${_index + 1} / ${widget.items.length}',
        style: phone ? theme.labelSmall : theme.labelMedium,
      ),
    );
    final controls = phone
        ? Tooltip(
            message: 'Épisode suivant',
            child: TextButton(
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(44, 44),
              ),
              onPressed: () => _move(1),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  counter,
                  const Icon(Icons.chevron_right_rounded, size: 16),
                ],
              ),
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClayIconButton(
                icon: Icons.chevron_left_rounded,
                variant: ClayVariant.ghost,
                tooltip: 'Épisode précédent',
                onPressed: () => _move(-1),
              ),
              counter,
              ClayIconButton(
                icon: Icons.chevron_right_rounded,
                variant: ClayVariant.ghost,
                tooltip: 'Épisode suivant',
                onPressed: () => _move(1),
              ),
            ],
          );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _move(-1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _move(1),
      },
      child: Focus(
        canRequestFocus: false,
        onKeyEvent: _blockEarlyActivation,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: gutter),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: phone && largeText
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [heading, ?widget.trailing],
                      )
                    : Row(
                        children: [
                          Expanded(child: heading),
                          ?widget.trailing,
                        ],
                      ),
              ),
            ),
            LayoutBuilder(
              builder: (context, constraints) {
                final width = widget.cardWidth;
                final spread = ((constraints.maxWidth / width - .94) / .82)
                    .clamp(.56, 1.0);
                return Center(
                  child: SizedBox(
                    width: phone ? width : width * 1.82,
                    height: widget.cardHeight + (phone ? 14 : width * .21),
                    // Un geste déjà accepté se termine aussi par DragEnd si le
                    // système l'interrompt. Intercepter cette annulation d'abord.
                    child: Listener(
                      onPointerCancel: (_) => _cancelDrag(),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onHorizontalDragStart: (_) {
                          _dragging = !_turn.isAnimating;
                        },
                        onHorizontalDragUpdate: (details) {
                          if (_dragging) {
                            _turn.value -= details.delta.dx / (width * .68);
                          }
                        },
                        onHorizontalDragEnd: (details) =>
                            _release(details.primaryVelocity ?? 0),
                        onHorizontalDragCancel: _cancelDrag,
                        child: AnimatedBuilder(
                          animation: _turn,
                          child: widget.cardBuilder(context, _index),
                          builder: (context, child) =>
                              phone ? _pile(child!) : _stack(spread, child!),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            if (caption == null)
              controls
            else
              Padding(
                padding: EdgeInsets.symmetric(horizontal: gutter),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: widget.cardWidth),
                  child: largeText
                      ? Column(children: [caption, controls])
                      : Row(
                          children: [
                            Expanded(child: caption),
                            controls,
                          ],
                        ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _pile(Widget front) {
    final count = widget.items.length;
    final t = _turn.value.abs();
    final direction = _turn.value.sign.toInt();
    final slots = <int>{
      0,
      1,
      if (count > 2) 2,
      if (direction > 0 && count > 3) 3,
      if (direction < 0) count - 1,
    };
    final layers = <({double depth, Widget card})>[];
    for (final slot in slots) {
      final end = (slot - direction) % count;
      final index = (_index + slot) % count;
      // La carte active glisse hors du cadre. La suivante passe devant
      // sans empiéter sur la fiche voisine, même avec deux épisodes.
      final depth = slot == 0
          ? 0.0
          : math.min(slot, 3) * (1 - t) + math.min(end, 3) * t;
      final dx = slot == 0 ? -_turn.value * widget.cardWidth : 0.0;
      final alpha = slot == 0 ? (1 - t) * 3 : 3 - depth;
      final card = Positioned(
        key: slot == 0
            ? const ValueKey(0)
            : ValueKey(widget.items[index].episodeId),
        top: 14 - 7 * depth,
        left: dx,
        width: widget.cardWidth,
        height: widget.cardHeight,
        child: Transform.scale(
          alignment: Alignment.topCenter,
          scale: 1 - .063 * depth,
          child: Opacity(
            opacity: alpha.clamp(0.0, 1.0),
            child: slot == 0
                ? IgnorePointer(ignoring: _moving, child: front)
                : _preview(index, slot, depth, Radii.rSm),
          ),
        ),
      );
      layers.add((depth: depth, card: card));
    }
    layers.sort((a, b) => b.depth.compareTo(a.depth));
    return Stack(
      fit: StackFit.expand,
      children: [for (final layer in layers) layer.card],
    );
  }

  Widget _stack(double spread, Widget front) {
    final count = widget.items.length;
    final turn = _turn.value;
    final t = turn.abs();
    final step = turn.sign.toInt();
    // Attribuer une seule place à chaque épisode, puis interpoler les deux
    // répartitions. À deux, la seule voisine part toujours de la droite.
    final left = math.min(2, (count - 1) ~/ 2);
    final right = math.min(2, count ~/ 2);
    final slots = [
      for (var i = -left; i <= right; i++) i,
      if (count > 5 && step != 0) 3 * step,
    ];
    final layers = <({double depth, Widget card})>[];
    for (final slot in slots) {
      final index = (_index + slot) % count;
      final end = count > 5 ? slot - step : (slot - step + left) % count - left;
      final depth = slot.abs() * (1 - t) + end.abs() * t;
      final wraps = (slot - end).abs() > 1;
      // La dernière carte passe derrière l'éventail et réapparaît de
      // l'autre côté sans traverser la carte centrale.
      final x = wraps
          ? (t < .5 ? slot : end).toDouble()
          : slot + (end - slot) * t;
      final opacity = wraps ? (1 - 2 * t).abs() : (3 - depth).clamp(0.0, 1.0);
      final arc = slot == 0 ? math.sin(math.pi * turn) : 0.0;
      final angle =
          x.sign * (depth <= 1 ? 10 * depth : 10 + 7 * (depth - 1)) - 6 * arc;
      final dx = .209 * x * spread - (count == 2 && step > 0 ? .42 : .26) * arc;
      final radius = widget.captionBuilder == null ? Radii.rSm : Radii.rMd;
      final card = Transform.translate(
        // La place centrale conserve le focus clavier quand l'épisode change.
        key: slot == 0
            ? const ValueKey(0)
            : ValueKey(widget.items[index].episodeId),
        offset: Offset(dx * widget.cardWidth, .044 * depth * widget.cardHeight),
        child: Transform.rotate(
          angle: angle * math.pi / 180,
          child: Transform.scale(
            scale: 1 - .107 * depth,
            child: Opacity(
              opacity: opacity,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: radius,
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black38,
                      blurRadius: 14,
                      offset: Offset(0, 6),
                    ),
                  ],
                ),
                child: SizedBox(
                  width: widget.cardWidth,
                  height: widget.cardHeight,
                  child: slot == 0
                      ? IgnorePointer(ignoring: _moving, child: front)
                      : _preview(index, slot, depth, radius),
                ),
              ),
            ),
          ),
        ),
      );
      layers.add((depth: depth, card: card));
    }
    layers.sort((a, b) => b.depth.compareTo(a.depth));
    return Stack(
      alignment: Alignment.center,
      children: [for (final layer in layers) layer.card],
    );
  }

  Widget _preview(int index, int step, double depth, BorderRadius radius) {
    return ExcludeSemantics(
      child: GestureDetector(
        onTap: () => _move(step),
        child: ClipRRect(
          borderRadius: radius,
          child: Stack(
            fit: StackFit.expand,
            children: [
              SmartImage(url: widget.imageUrl(index)),
              ColoredBox(color: Colors.black.withValues(alpha: .21 * depth)),
            ],
          ),
        ),
      ),
    );
  }
}
