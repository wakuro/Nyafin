part of 'catalog_screen.dart';

const _portraitGutter = 20.0;

class _PortraitHeader extends StatelessWidget {
  const _PortraitHeader({required this.header, this.logo, this.synopsis});

  final _Header header;
  final String? logo;
  final String? synopsis;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    final size = MediaQuery.sizeOf(context);
    final height = (size.width * .91).clamp(
      272.0,
      size.height.clamp(600, 960) * .46,
    );
    final banner = header.bannerUrl?.trim();
    final hasBanner = banner != null && banner.isNotEmpty;
    final detail = header.detail;
    final card = header.fallbackCard;
    final title = Text(
      header.title,
      style: theme.textTheme.displaySmall?.copyWith(
        fontWeight: FontWeight.w800,
      ),
      textAlign: TextAlign.center,
    );
    final resume = header.resume;
    final meta = header.summary;
    final hasArt = hasBanner || (header.coverUrl?.isNotEmpty ?? false);
    return AnimeContextMenu(
      card: card,
      episodeId: resume?.id,
      child: Stack(
        children: [
          if (hasArt)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: height,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Positioned.fill(
                    bottom: 2,
                    child: SmartImage(
                      url: hasBanner ? banner : header.coverUrl,
                      backdrop: hasBanner,
                      tone: header.tone,
                      alignment: header.film
                          ? Alignment.topCenter
                          : const Alignment(.32, -1),
                    ),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0, .24, .47, .69, .86, .98],
                        colors: [
                          p.canvas.withValues(alpha: .56),
                          p.canvas.withValues(alpha: .05),
                          p.canvas.withValues(alpha: 0),
                          p.canvas.withValues(alpha: .55),
                          p.canvas.withValues(alpha: .8),
                          p.canvas,
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: _portraitGutter),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: hasArt
                      ? height * .62
                      : MediaQuery.paddingOf(context).top + Space.xxxl,
                ),
                Semantics(
                  header: true,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 56),
                    child: Center(
                      child: logo == null || logo!.isEmpty
                          ? title
                          : Image.network(
                              logo!,
                              headers: ArtworkScope.headersFor(context, logo!),
                              width: size.width * .62,
                              height: 62,
                              fit: BoxFit.contain,
                              semanticLabel: header.title,
                              filterQuality: FilterQuality.high,
                              cacheWidth: 1240,
                              frameBuilder: (_, child, frame, sync) =>
                                  frame == null && !sync ? title : child,
                              errorBuilder: (_, _, _) => title,
                            ),
                    ),
                  ),
                ),
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: Space.xs),
                  Text(
                    meta,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                      letterSpacing: -.35,
                      color: p.textHigh,
                    ),
                  ),
                ],
                const SizedBox(height: Space.sm),
                _PortraitActions(header),
                if (synopsis?.trim() case final text? when text.isNotEmpty) ...[
                  const SizedBox(height: Space.sm),
                  _Synopsis(text: text, portrait: true),
                ],
                if (detail != null)
                  _Directors(detail.directors, centered: true),
              ],
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.md,
                Space.xs,
                Space.md,
                0,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _OverlayButton(
                    icon: Icons.arrow_back_ios_new_rounded,
                    tooltip: 'Retour',
                    onPressed: () => pageBack(context),
                  ),
                  _OverlayButton(
                    icon: Icons.search_rounded,
                    tooltip: 'Rechercher',
                    onPressed: () => showSearchOverlay(context),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OverlayButton extends StatelessWidget {
  const _OverlayButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      minimumSize: const Size.square(48),
      padding: EdgeInsets.zero,
    ),
    icon: DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: context.palette.voidBg.withValues(alpha: .76),
      ),
      child: SizedBox.square(
        dimension: 40,
        child: Icon(icon, size: 20, color: context.palette.textHigh),
      ),
    ),
  );
}

class _PortraitActions extends StatelessWidget {
  const _PortraitActions(this.header);
  final _Header header;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final resume = header.resume;
    final verb = (header.resumeProgress ?? 0) > 0 ? 'Reprendre' : 'Lire';
    final label =
        header.hasTrailer && (!header.film || (header.resumeProgress ?? 0) > 0)
        ? verb
        : header.film
        ? '$verb le film'
        : resume == null
        ? verb
        : '$verb · Ép. ${resume.episodeNumber}';
    final player = '/player/${resume?.id}?animeId=${header.animeId}';
    final play = FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: p.galleryAccent,
        minimumSize: const Size(0, 44),
        visualDensity: VisualDensity.standard,
        padding: const EdgeInsets.symmetric(
          horizontal: Space.xs,
          vertical: Space.xs,
        ),
        textStyle: const TextStyle(
          fontFamily: 'Inter',
          fontWeight: FontWeight.w700,
          fontSize: 14,
          letterSpacing: -.4,
        ),
      ),
      icon: const Icon(Icons.play_arrow_rounded, size: 19),
      label: Text(label, textAlign: TextAlign.center),
      onPressed: resume == null ? null : () => context.push(player),
    );
    final library = LibraryAction(
      animeId: header.animeId,
      state: header.state,
      separateIcons: true,
      bookmarkOnly: header.hasTrailer,
    );
    final trailer = header.hasTrailer
        ? TrailerButton(header.detail!, compact: true)
        : null;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final stack =
        scale > 1.25 ||
        (trailer != null && MediaQuery.sizeOf(context).width < 372 * scale);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (stack) ...[
          play,
          const SizedBox(height: Space.xs),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: Space.xs,
            children: [?trailer, library],
          ),
        ] else
          Row(
            children: [
              Expanded(child: play),
              if (trailer != null) ...[
                const SizedBox(width: Space.xs),
                trailer,
              ],
              const SizedBox(width: Space.xs),
              library,
            ],
          ),
      ],
    );
  }
}

// Métadonnées de la fiche après la rangée d’épisodes.
extension on _Header {
  Widget additionalInfo(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final tagline = detail?.tagline?.trim();
    final watched = state?.totalWatchTimeSeconds ?? 0;
    final labels = titles.skip(1).toList();
    return Padding(
      padding: EdgeInsets.fromLTRB(
        portrait ? _portraitGutter : _gutter(context),
        Space.xl,
        portrait ? _portraitGutter : _gutter(context),
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.sm,
        children: [
          if (labels.isNotEmpty)
            Text(labels.join(' · '), style: text.bodyMedium),
          if (tagline != null &&
              tagline.isNotEmpty &&
              tagline != detail?.synopsis?.trim())
            Text(
              '« $tagline »',
              style: text.titleMedium?.copyWith(fontStyle: FontStyle.italic),
            ),
          if (watched > 0)
            Text(
              '${(watched / 60).ceil()} min de visionnage',
              style: text.bodySmall,
            ),
          if (film)
            _FilmMeta(detail, fallbackCard)
          else
            _MetaRow(detail: detail, card: fallbackCard),
          if (genres.isNotEmpty) _genreLinks(context),
          if (film && detail != null) _FilmCredits(detail!),
        ],
      ),
    );
  }
}
