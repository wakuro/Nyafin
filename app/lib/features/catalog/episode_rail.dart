part of 'catalog_screen.dart';

String _episodeCount(int count) => '$count épisode${count > 1 ? 's' : ''}';

enum _EpisodeView {
  compact('Liste compacte'),
  detailed('Détails'),
  rail('Carrousel');

  const _EpisodeView(this.label);
  final String label;
}

class _EpisodeViewButton extends StatelessWidget {
  const _EpisodeViewButton({
    required this.count,
    required this.view,
    required this.onSelected,
  });

  final int count;
  final _EpisodeView view;
  final ValueChanged<_EpisodeView> onSelected;

  @override
  Widget build(BuildContext context) => MenuAnchor(
    style: MenuStyle(
      backgroundColor: WidgetStatePropertyAll(context.palette.surfaceHigh),
      shape: const WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: Radii.rMd),
      ),
    ),
    menuChildren: [
      for (final option in _EpisodeView.values)
        MenuItemButton(
          onPressed: () => onSelected(option),
          leadingIcon: Icon(
            option == view
                ? Icons.radio_button_checked_rounded
                : Icons.radio_button_unchecked_rounded,
            size: 16,
          ),
          child: Semantics(selected: option == view, child: Text(option.label)),
        ),
    ],
    builder: (context, controller, _) => TextButton(
      onPressed: () =>
          controller.isOpen ? controller.close() : controller.open(),
      style: TextButton.styleFrom(
        foregroundColor: context.palette.galleryAccent,
        padding: EdgeInsets.zero,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              _episodeCount(count),
              semanticsLabel:
                  '${_episodeCount(count)} · Modifier l’affichage : ${view.label}',
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(color: context.palette.galleryAccent),
            ),
          ),
          Icon(
            controller.isOpen
                ? Icons.expand_less_rounded
                : Icons.expand_more_rounded,
            size: 20,
          ),
        ],
      ),
    ),
  );
}

class _EpisodeRail extends StatefulWidget {
  const _EpisodeRail({
    super.key,
    required this.episodes,
    required this.resume,
    required this.tile,
  });

  final List<Episode> episodes;
  final Episode? resume;
  final Widget Function(int) tile;

  @override
  State<_EpisodeRail> createState() => _EpisodeRailState();
}

class _EpisodeRailState extends State<_EpisodeRail> {
  static const _gap = 10.0;
  ScrollController? _controller;

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context).width;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final width =
        ((screen - _portraitGutter) / 2 - 20).clamp(140.0, 220.0) *
        scale.clamp(1.0, 1.5);
    final extent = width + _gap;
    final episodes = widget.episodes;
    if (_controller == null) {
      final start = episodes.indexWhere((e) => e.id == widget.resume?.id);
      _controller = ScrollController(
        initialScrollOffset: start > 0 ? start * extent : 0,
      );
    }
    return Padding(
      padding: const EdgeInsets.only(left: _portraitGutter),
      child: SizedBox(
        height: EpisodeTile.railExtentFor(width, scale),
        child: CustomScrollView(
          // Le passage en paysage du lecteur démonte le rail. Restaurer la
          // position choisie même si la reprise a changé pendant la lecture.
          key: PageStorageKey((episodes.first.id, extent)),
          scrollDirection: Axis.horizontal,
          controller: _controller,
          slivers: [
            SliverLayoutBuilder(
              builder: (context, constraints) {
                return SliverPadding(
                  padding: const EdgeInsets.only(right: _portraitGutter - _gap),
                  sliver: SliverFixedExtentList.builder(
                    itemExtent: extent,
                    itemCount: episodes.length,
                    itemBuilder: (_, i) => Padding(
                      padding: const EdgeInsets.only(right: _gap),
                      child: widget.tile(i),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
