import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../domain/entities/anime.dart';
import '../../../shared/widgets/clay/clay_button.dart';

bool changesPlayed(WatchStatus? previous, WatchStatus next) =>
    (previous == WatchStatus.completed) != (next == WatchStatus.completed);

Future<bool> confirmPlayedChange(
  BuildContext context,
  AnimeCard? card,
  bool vu,
) async {
  final film = card?.isMovie == true;
  final title = card == null ? 'ce titre' : '« ${card.displayTitle} »';
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      backgroundColor: context.palette.surfaceHigh,
      shape: const RoundedRectangleBorder(borderRadius: Radii.rLg),
      title: Text(
        film || card == null
            ? 'Marquer ${film ? 'ce film' : 'ce titre'} comme ${vu ? 'vu' : 'non vu'} ?'
            : 'Marquer toute la série comme ${vu ? 'vue' : 'non vue'} ?',
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Text(
          film
              ? 'La position de lecture de $title sera réinitialisée sur Jellyfin.'
              : 'Jellyfin réinitialisera la progression de $title, y compris celle de tous les épisodes de chaque saison.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ),
      actionsPadding: const EdgeInsets.all(Space.md),
      actions: [
        ClayButton(
          label: 'Annuler',
          variant: ClayVariant.ghost,
          onPressed: () => Navigator.pop(context, false),
        ),
        ClayButton(
          label: '${film ? 'Marquer' : 'Tout marquer'} ${vu ? 'vu' : 'non vu'}',
          wrapLabel: true,
          icon: vu ? Icons.done_all_rounded : Icons.remove_done_rounded,
          variant: ClayVariant.primary,
          onPressed: () => Navigator.pop(context, true),
        ),
      ],
    ),
  );
  return confirmed == true;
}
