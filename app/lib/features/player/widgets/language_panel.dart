import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/platform/viewport.dart';
import '../../../jellyfin.dart';
import '../../../playback.dart';
import 'player_glass.dart';

class LanguagePanel extends StatelessWidget {
  const LanguagePanel({
    super.key,
    required this.play,
    required this.onTrack,
    required this.onClose,
  });

  final Playback play;
  final void Function(String type, int index) onTrack;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final mobile = isPhoneSize(MediaQuery.sizeOf(context));
    final font = mobile ? 16.0 : 18.0;
    final row = math.max(
      mobile ? 38.0 : 45.0,
      MediaQuery.textScalerOf(context).scale(font) * 1.4,
    );
    final audio = play.tracks('Audio');
    final subtitles = [
      <String, dynamic>{'Index': -1, 'DisplayTitle': 'Sans'},
      ...play.tracks('Subtitle'),
    ];
    final rows = math.max(audio.length, subtitles.length).clamp(3, 5);
    final height = (rows + 1) * row + (mobile ? 18 : 25);

    Widget column(
      String type,
      String title,
      List<Json> tracks,
      int? selected,
    ) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: row,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Semantics(
                header: true,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    title,
                    style: TextStyle(
                      color: PlayerGlass.accent,
                      fontWeight: FontWeight.w700,
                      fontSize: font,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              primary: false,
              itemExtent: row,
              children: [
                for (final track in tracks)
                  if (track['Index'] case final int index)
                    _Choice(
                      label: _label(track),
                      selected: index == selected,
                      fontSize: font,
                      onTap: () => onTrack(type, index),
                    ),
              ],
            ),
          ),
        ],
      ),
    );

    // L'écran place les deux panneaux dans la même zone. Le menu des langues
    // est légèrement plus éloigné du bord que la galerie d'épisodes.
    return Padding(
      padding: EdgeInsets.only(right: mobile ? 14 : 5, bottom: mobile ? 8 : 5),
      child: SizedBox(
        width: mobile ? 390 : 439,
        height: height,
        child: PlayerGlass(
          color: const Color(0xd521141e),
          radius: 21,
          onClose: onClose,
          child: LayoutBuilder(
            builder: (context, box) {
              final gap = box.maxWidth < 360 ? 12.0 : 22.0;
              return Padding(
                padding: EdgeInsets.fromLTRB(gap, mobile ? 8 : 10.5, gap, 4),
                child: Row(
                  children: [
                    column('Audio', 'Audio', audio, play.audio),
                    VerticalDivider(
                      width: gap * 2,
                      thickness: 1,
                      color: PlayerGlass.line,
                      indent: 12,
                      endIndent: 18,
                    ),
                    column(
                      'Subtitle',
                      'Sous-titres',
                      subtitles,
                      play.subtitle ?? -1,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

String _label(Json track) {
  final display = track['DisplayTitle']?.toString().trim();
  if (display != null && display.isNotEmpty) return display;
  final lang = track['Language']?.toString().trim();
  return switch (lang?.toLowerCase()) {
    'fr' || 'fre' || 'fra' => 'Français',
    'ja' || 'jpn' => 'Japonais',
    'en' || 'eng' => 'Anglais',
    'es' || 'spa' => 'Espagnol',
    'de' || 'deu' || 'ger' => 'Allemand',
    'it' || 'ita' => 'Italien',
    'ko' || 'kor' => 'Coréen',
    'zh' || 'zho' || 'chi' => 'Chinois',
    null ||
    '' ||
    'und' => track['Title']?.toString() ?? 'Piste ${track['Index']}',
    _ => lang!,
  };
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.selected,
    required this.fontSize,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final double fontSize;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: fontSize,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? PlayerGlass.high : PlayerGlass.muted,
                ),
              ),
            ),
            if (selected)
              const Icon(
                Icons.check_rounded,
                color: PlayerGlass.accent,
                size: 22,
              ),
          ],
        ),
      ),
    ),
  );
}
