import 'dart:ui';

import 'package:flutter/material.dart';

import '../../../core/platform/viewport.dart';
import '../../../core/theme/app_theme.dart';
import '../../../jellyfin.dart';
import '../../../playback.dart';
import '../../../shared/widgets/clay/clay_button.dart';
import '../../../shared/widgets/clay/clay_chip.dart';
import '../../../shared/widgets/clay/clay_surface.dart';
import '../../../shared/widgets/clay/clay_tappable.dart';

class SourcePanel extends StatelessWidget {
  const SourcePanel({
    super.key,
    required this.play,
    required this.rows,
    required this.onClose,
    required this.onVersion,
    required this.onTrack,
    required this.onTranscode,
  });
  final Playback? play;
  final List<Json> rows;
  final VoidCallback onClose, onTranscode;
  final ValueChanged<Json> onVersion;
  final void Function(String, int) onTrack;

  @override
  Widget build(BuildContext context) {
    final play = this.play;
    final p = context.palette;
    final theme = Theme.of(context);
    final compact = isPhoneSize(MediaQuery.sizeOf(context));
    return ClipRRect(
      borderRadius: const BorderRadius.only(
        topLeft: Radius.circular(Radii.lg),
        bottomLeft: Radius.circular(Radii.lg),
      ),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 32, sigmaY: 32),
        child: Container(
          width: 420,
          padding: MediaQuery.paddingOf(context),
          color: p.surface.withValues(alpha: 0.92),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: compact
                    ? const EdgeInsets.symmetric(
                        horizontal: Space.sm,
                        vertical: Space.xxs,
                      )
                    : const EdgeInsets.fromLTRB(
                        Space.lg,
                        Space.lg,
                        Space.md,
                        Space.md,
                      ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Versions et langues',
                            maxLines: compact ? 1 : null,
                            overflow: TextOverflow.ellipsis,
                            style: compact
                                ? theme.textTheme.titleMedium
                                : theme.textTheme.headlineSmall,
                          ),
                          if (!compact) ...[
                            const SizedBox(height: 2),
                            Text(
                              '${rows.length} version'
                              '${rows.length > 1 ? 's' : ''} '
                              'disponible${rows.length > 1 ? 's' : ''}',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ],
                      ),
                    ),
                    ClayIconButton(
                      icon: Icons.close_rounded,
                      variant: ClayVariant.ghost,
                      size: compact ? 48 : 38,
                      tooltip: 'Fermer',
                      onPressed: onClose,
                    ),
                  ],
                ),
              ),
              Divider(color: p.hairline, height: 1),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.all(compact ? Space.sm : Space.lg),
                  children: [
                    if (play != null)
                      for (final type in ['Audio', 'Subtitle']) ...[
                        _GroupTitle(
                          title: type == 'Audio' ? 'Audio' : 'Sous-titres',
                          hint: 'Pistes de cette version',
                          icon: type == 'Audio'
                              ? Icons.volume_up_rounded
                              : Icons.subtitles_rounded,
                          tone: p.accentSoft,
                        ),
                        const SizedBox(height: Space.sm),
                        Wrap(
                          spacing: Space.xs,
                          runSpacing: Space.xs,
                          children: [
                            for (final track in [
                              if (type == 'Subtitle')
                                <String, dynamic>{
                                  'Index': -1,
                                  'DisplayTitle': 'Désactivés',
                                },
                              ...play.tracks(type),
                            ])
                              _LanguageChoice(
                                compact: compact,
                                label:
                                    track['DisplayTitle'] ??
                                    track['Language'] ??
                                    'Piste ${track['Index']}',
                                icon: type == 'Audio'
                                    ? Icons.audiotrack
                                    : Icons.subtitles,
                                selected:
                                    track['Index'] ==
                                    (type == 'Audio'
                                        ? play.audio
                                        : play.subtitle ?? -1),
                                onTap: () => onTrack(type, track['Index']),
                              ),
                          ],
                        ),
                        const SizedBox(height: Space.lg),
                      ],
                    _GroupTitle(
                      title: 'Version et qualité',
                      hint: 'Votre choix s’applique à cette vidéo.',
                      icon: Icons.hd_rounded,
                      tone: p.accentSoft,
                    ),
                    const SizedBox(height: Space.sm),
                    if (play != null)
                      ClayChip(
                        label: 'Transcodage HLS',
                        selected: play.method == 'Transcode',
                        onTap: onTranscode,
                      ),
                    const SizedBox(height: Space.sm),
                    for (final source in rows)
                      Padding(
                        padding: const EdgeInsets.only(bottom: Space.xs),
                        child: _SourceRow(
                          source: source,
                          selected:
                              play != null && source['Id'] == play.source['Id'],
                          onTap: () => onVersion(source),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LanguageChoice extends StatelessWidget {
  const _LanguageChoice({
    required this.compact,
    required this.label,
    required this.icon,
    required this.onTap,
    this.selected = false,
  });
  final bool compact;
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: ConstrainedBox(
      constraints: BoxConstraints(minHeight: compact ? 48 : 0),
      child: ClayChip(
        label: label,
        icon: icon,
        selected: selected,
        onTap: onTap,
      ),
    ),
  );
}

class _GroupTitle extends StatelessWidget {
  const _GroupTitle({
    required this.title,
    required this.hint,
    required this.icon,
    required this.tone,
  });

  final String title;
  final String hint;
  final IconData icon;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 17, color: tone),
        const SizedBox(width: Space.xs),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleSmall),
              Text(hint, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ],
    );
  }
}

class _SourceRow extends StatelessWidget {
  const _SourceRow({
    required this.source,
    required this.selected,
    required this.onTap,
  });

  final Json source;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    final s = source;
    final label = s['Name'] ?? 'Version Jellyfin';

    return ClayTappable(
      onTap: onTap,
      builder: (context, hovered, pressed) => ClaySurface(
        relief: selected || pressed ? ClayRelief.inset : ClayRelief.raised,
        depth: Depth.content,
        color: selected
            ? p.brandDeep
            : (hovered ? p.surfaceHigh : p.surfaceRaised),
        borderRadius: Radii.rSm,
        padding: const EdgeInsets.symmetric(
          horizontal: Space.sm,
          vertical: Space.sm,
        ),
        child: Row(
          children: [
            const SizedBox(width: Space.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: Space.xs,
                    runSpacing: Space.xxs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        label,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: selected ? p.accentSoft : p.textHigh,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    [
                      if (s['Container'] != null)
                        s['Container'].toString().toUpperCase(),
                      if (s['Size'] != null) _size(s['Size']),
                    ].join(' · '),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: selected ? p.accentGlow : p.textLow,
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              Icon(Icons.check_rounded, size: 18, color: p.accentSoft)
            else if (hovered)
              Icon(Icons.play_arrow_rounded, size: 18, color: p.textMid),
          ],
        ),
      ),
    );
  }

  static String _size(int bytes) {
    if (bytes >= 1000 * 1000 * 1000) {
      return '${(bytes / 1e9).toStringAsFixed(1)} Go';
    }
    return '${(bytes / 1e6).toStringAsFixed(0)} Mo';
  }
}
