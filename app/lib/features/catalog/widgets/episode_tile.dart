import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../domain/entities/episode.dart';
import '../../../domain/entities/user_anime_state.dart';
import '../../../shared/widgets/clay/clay_chip.dart';
import '../../../shared/widgets/clay/clay_progress.dart';
import '../../../shared/widgets/clay/clay_surface.dart';
import '../../../shared/widgets/clay/clay_tappable.dart';
import '../../../shared/widgets/media/smart_image.dart';

class _EpisodeImage extends StatefulWidget {
  const _EpisodeImage(this.episode, this.tone);
  final Episode episode;
  final Color tone;

  @override
  State<_EpisodeImage> createState() => _EpisodeImageState();
}

class _EpisodeImageState extends State<_EpisodeImage> {
  String? failed;

  @override
  Widget build(BuildContext context) {
    final still = widget.episode.stillImageUrl?.trim();
    final thumbnail = widget.episode.thumbnailUrl?.trim();
    final useStill = still != null && still.isNotEmpty && still != failed;
    return SmartImage(
      url: useStill ? still : thumbnail,
      tone: widget.tone,
      onError:
          useStill &&
              thumbnail != null &&
              thumbnail.isNotEmpty &&
              thumbnail != still
          ? (_) => setState(() => failed = still)
          : null,
    );
  }
}

/// Une tuile d'épisode.
///
/// Carte plutôt que ligne : quatre par rangée, pour que la miniature — la
/// seule information qui aide vraiment à reconnaître un épisode — occupe une
/// vraie surface au lieu d'un timbre-poste au bord d'un tableau.
class EpisodeTile extends StatelessWidget {
  const EpisodeTile({
    super.key,
    required this.episode,
    required this.onPlay,
    required this.tone,
    this.progress,
    this.inRail = false,
    this.compactRow = false,
  });

  final Episode episode;
  final VoidCallback onPlay;
  final UserEpisodeProgress? progress;
  final Color tone;
  final bool inRail;
  final bool compactRow;

  static double railExtentFor(double width, double scale) =>
      width * .6 + Space.md + 80 * scale.clamp(1, double.infinity);

  /// Hauteur de tout ce qui n'est pas la miniature : titre, synopsis, note,
  /// date, durée, progression, marges internes et filet.
  ///
  /// La grille doit la connaître. Elle dimensionnait ses tuiles par un
  /// `childAspectRatio` fixe, or seule la miniature suit la largeur (en
  /// 16/9) — cette légende, elle, garde la même hauteur quelle que soit la
  /// taille de la fenêtre. Les deux ne pouvant pas tenir dans un rapport
  /// constant, la tuile débordait dès que les colonnes se resserraient.
  ///
  /// La valeur couvre le **cas le plus chargé** : un épisode qui a tout
  /// (synopsis sur deux lignes, note, date et reprise en cours).
  static const double captionExtent = 124;

  /// Ce que la carte consomme en largeur autour de la miniature.
  static const double horizontalInsets = Space.xs * 2 + 2;

  /// Hauteur totale d'une tuile pour une largeur donnée.
  static double extentFor(double width) =>
      (width - horizontalInsets) * 9 / 16 + captionExtent;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    final e = episode;
    final pr = progress;
    final watched = pr?.isCompleted ?? false;

    final duration = pr?.durationSeconds ?? e.durationSeconds;
    final fraction = (duration != null && duration > 0 && pr != null)
        ? (pr.progressSeconds / duration).clamp(0.0, 1.0)
        : 0.0;

    if (compactRow) {
      final title = e.titleFr ?? e.title;
      return ClayTappable(
        onTap: onPlay,
        hoverLift: 0,
        builder: (_, hovered, pressed) => Row(
          spacing: Space.sm,
          children: [
            SizedBox(
              width: (MediaQuery.sizeOf(context).width * .31).clamp(84, 150),
              child: ClipRRect(
                borderRadius: Radii.rSm,
                child: AspectRatio(
                  aspectRatio: MediaRatio.thumbnail,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _EpisodeImage(e, tone),
                      if (fraction > 0 && !watched)
                        Align(
                          alignment: Alignment.bottomCenter,
                          child: ClayProgressBar(value: fraction, height: 4),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: Space.xxs,
                children: [
                  Text(
                    'Épisode ${e.episodeNumber}',
                    style: theme.textTheme.bodySmall,
                  ),
                  if (title != null && title.isNotEmpty)
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
            ),
            Icon(
              watched ? Icons.check_rounded : Icons.play_arrow_rounded,
              semanticLabel: watched ? 'Vu' : 'Lire',
              color: hovered || pressed ? p.galleryAccent : p.textHigh,
            ),
          ],
        ),
      );
    }

    if (inRail) {
      final title = e.titleFr ?? e.title;
      final elapsed = pr?.progressSeconds ?? 0;
      final remaining = (duration ?? 0) - elapsed;
      final caption = watched
          ? 'Vu'
          : elapsed > 0 && remaining > 0
          ? '${(remaining / 60).ceil()} min restante${remaining > 60 ? 's' : ''}'
          : duration != null && duration > 0
          ? '${(duration / 60).ceil()} min'
          : null;
      return ClayTappable(
        onTap: onPlay,
        hoverLift: 0,
        builder: (_, hovered, pressed) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: Radii.rSm,
              child: AspectRatio(
                aspectRatio: 5 / 3,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _EpisodeImage(e, tone),
                    if (watched || elapsed > 0 || hovered || pressed)
                      Center(
                        child: CircleAvatar(
                          radius: 19,
                          backgroundColor: p.voidBg.withValues(alpha: .72),
                          child: Icon(
                            watched
                                ? Icons.check_rounded
                                : Icons.play_arrow_rounded,
                            color: p.textHigh,
                          ),
                        ),
                      ),
                    if (fraction > 0 && !watched)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: LinearProgressIndicator(
                          value: fraction,
                          stopIndicatorRadius: 0,
                          trackGap: 0,
                          minHeight: 4,
                          color: p.galleryAccent,
                          backgroundColor: p.textHigh.withValues(alpha: .3),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: Space.xs),
            Text(
              title == null || title.isEmpty
                  ? 'Épisode ${e.episodeNumber}'
                  : '${e.episodeNumber}. $title',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -.25,
              ),
            ),
            if (caption != null) ...[
              const SizedBox(height: Space.xs),
              Text(
                caption,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: p.textMid,
                  fontSize: 13,
                ),
              ),
            ],
          ],
        ),
      );
    }

    return ClayTappable(
      onTap: onPlay,
      hoverLift: 0,
      builder: (context, hovered, pressed) {
        final active = hovered || pressed;
        return ClaySurface(
          relief: active ? ClayRelief.raised : ClayRelief.flat,
          depth: Depth.content,
          color: active ? p.surfaceRaised : p.surface.withValues(alpha: 0.55),
          borderRadius: Radii.rMd,
          border: Border.all(color: active ? p.hairline : Colors.transparent),
          padding: const EdgeInsets.all(Space.xs),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: Radii.rSm,
                child: AspectRatio(
                  aspectRatio: MediaRatio.thumbnail,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _EpisodeImage(e, tone),
                      if (watched)
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: p.voidBg.withValues(alpha: 0.55),
                          ),
                          child: Center(
                            child: Icon(
                              Icons.check_rounded,
                              color: p.textHigh,
                              size: 26,
                            ),
                          ),
                        ),
                      AnimatedOpacity(
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : Motion.fast,
                        opacity: active && !watched ? 1 : 0,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: p.voidBg.withValues(alpha: 0.42),
                          ),
                          child: Center(
                            child: ClaySurface(
                              width: 40,
                              height: 40,
                              depth: Depth.floating,
                              color: p.accentSoft,
                              borderRadius: Radii.rPill,
                              child: Icon(
                                Icons.play_arrow_rounded,
                                size: 24,
                                color: p.onAccent,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: Space.xxs,
                        top: Space.xxs,
                        child: ClayBadge(
                          label:
                              'É${e.episodeNumber.toString().padLeft(2, '0')}',
                          tone: theme.colorScheme.primary,
                          onImage: true,
                        ),
                      ),
                      if (fraction > 0 && !watched)
                        Positioned(
                          left: Space.xxs,
                          right: Space.xxs,
                          bottom: Space.xxs,
                          child: ClayProgressBar(value: fraction, height: 3),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: Space.xs),
              Text(
                e.titleFr ?? e.title ?? 'Épisode ${e.episodeNumber}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: watched ? p.textMid : p.textHigh,
                ),
              ),
              if (e.frenchSummary case final summary?) ...[
                const SizedBox(height: 2),
                Text(
                  summary,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: p.textMid,
                    fontSize: 11,
                  ),
                ),
              ],
              const SizedBox(height: 4),
              // Note et date : à quatre colonnes dans une fenêtre étroite, la
              // cellule descend sous 220 px et ces deux éléments, de largeur
              // fixe, débordaient sur la droite. La note garde sa place, la
              // date cède le terrain — c'est la moins utile des deux quand il
              // n'y en a que pour une.
              if (e.communityRating != null || e.airDate != null)
                Row(
                  children: [
                    if (e.communityRating != null)
                      Flexible(
                        child: ClayBadge(
                          label: '★ ${e.communityRating!.toStringAsFixed(1)}',
                          tone: theme.colorScheme.primary,
                        ),
                      ),
                    if (e.communityRating != null && e.airDate != null)
                      const SizedBox(width: Space.xxs),
                    if (e.airDate != null)
                      Flexible(
                        child: Text(
                          '${e.airDate!.day.toString().padLeft(2, '0')}/'
                          '${e.airDate!.month.toString().padLeft(2, '0')}/'
                          '${e.airDate!.year}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: p.textMid,
                          ),
                        ),
                      ),
                  ],
                ),
              const SizedBox(height: 2),
              Row(
                children: [
                  if (duration != null)
                    Text(
                      '${Duration(seconds: duration).inMinutes} min',
                      style: theme.textTheme.labelSmall,
                    ),
                  if (pr != null && !watched && pr.progressSeconds > 0) ...[
                    const SizedBox(width: Space.xs),
                    Expanded(
                      child: Text(
                        '· arrêté à ${formatDuration(Duration(seconds: pr.progressSeconds))}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: p.textMid,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
