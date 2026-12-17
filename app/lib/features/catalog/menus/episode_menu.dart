import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/providers.dart';
import '../../../domain/entities/continue_watching.dart';
import '../../../domain/entities/episode.dart';
import '../../../shared/widgets/menu/context_menu.dart';
import '../catalog_controller.dart';
import 'anime_menu.dart';

/// Ce que propose un clic droit sur un épisode.
///
/// « Marquer vu jusqu'ici » mérite son existence : cocher vingt épisodes un
/// par un parce qu'on a rattrapé une saison ailleurs est le genre de corvée
/// qu'une application de suivi devrait précisément éviter. C'est la commande
/// la plus utile du lot, et la plus souvent absente.
List<ContextMenuEntry> buildEpisodeMenu(
  BuildContext context,
  WidgetRef ref, {
  required Episode episode,
  required String animeId,
  required List<Episode> siblings,
}) {
  final progression = ref
      .read(animeEpisodeProgressProvider(animeId))
      .valueOrNull;
  final etat = progression?[episode.id];
  final vu = etat?.isCompleted ?? false;
  final entame = (etat?.progressSeconds ?? 0) > 0 && !vu;

  Future<void> ecrire(Iterable<Episode> cibles, {required bool vu}) async {
    try {
      await ref
          .read(catalogRepositoryProvider)
          .mark(cibles.map((e) => e.id), vu);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  // Tout ce qui précède l'épisode dans la saison affichée, lui compris.
  // Un filtre et non un `takeWhile` : celui-ci dépendrait de l'ordre de la
  // liste, et la liste vient d'un écran qui a le droit de la trier autrement.
  final jusquIci = siblings
      .where((e) => e.episodeNumber <= episode.episodeNumber)
      .toList();
  final aCocher = jusquIci
      .where((e) => !(progression?[e.id]?.isCompleted ?? false))
      .length;

  return [
    ContextMenuLabel(_libelle(episode)),
    ContextMenuItem(
      label: entame ? 'Reprendre' : 'Lire',
      icon: Icons.play_arrow_rounded,
      onTap: () => context.push('/player/${episode.id}?animeId=$animeId'),
    ),
    ContextMenuItem(
      label: 'Lire depuis le début',
      icon: Icons.restart_alt_rounded,
      enabled: entame,
      onTap: () =>
          context.push('/player/${episode.id}?animeId=$animeId&restart=1'),
    ),
    ContextMenuItem(
      label: 'Choisir la version…',
      icon: Icons.swap_horiz_rounded,
      trailing: episode.sourceCount > 0 ? '${episode.sourceCount}' : null,
      onTap: () =>
          context.push('/player/${episode.id}?animeId=$animeId&sources=1'),
    ),
    const ContextMenuDivider(),
    ContextMenuItem(
      label: 'Vu',
      icon: Icons.check_circle_outline_rounded,
      checked: vu,
      onTap: () => ecrire([episode], vu: !vu),
    ),
    ContextMenuItem(
      label: 'Marquer vu jusqu\'ici',
      icon: Icons.playlist_add_check_rounded,
      trailing: aCocher == 0 ? null : '$aCocher',
      enabled: aCocher > 0,
      onTap: () => ecrire(jusquIci, vu: true),
    ),
    const ContextMenuDivider(),
    ContextMenuItem(
      label: 'Copier le titre',
      icon: Icons.copy_rounded,
      onTap: () => Clipboard.setData(
        ClipboardData(
          text: episode.titleFr ?? episode.title ?? _libelle(episode),
        ),
      ),
    ),
  ];
}

/// Le clic droit sur une tuile « Continuer à regarder ».
///
/// La tuile montre un **épisode** : son image, son titre, sa progression.
/// Le menu parle donc de lui d'abord. L'œuvre reste à portée, mais dans un
/// sous-menu nommé — c'est ce qui manquait pour qu'on ne confonde plus
/// l'une avec l'autre.
List<ContextMenuEntry> buildContinueWatchingMenu(
  BuildContext context,
  WidgetRef ref, {
  required ContinueWatchingItem item,
  VoidCallback? onMarkWatched,
}) {
  final lecteur = '/player/${item.episodeId}?animeId=${item.animeId}';

  return [
    ContextMenuLabel(
      item.episodeTitle == null
          ? item.label
          : '${item.label} — ${item.episodeTitle}',
    ),
    ContextMenuItem(
      label: 'Reprendre',
      icon: Icons.play_arrow_rounded,
      onTap: () => context.push(lecteur),
    ),
    ContextMenuItem(
      label: 'Lire depuis le début',
      icon: Icons.restart_alt_rounded,
      onTap: () => context.push('$lecteur&restart=1'),
    ),
    ContextMenuItem(
      label: 'Marquer comme vu',
      icon: Icons.check_circle_outline_rounded,
      enabled: onMarkWatched != null,
      onTap: onMarkWatched,
    ),
    const ContextMenuDivider(),
    ContextMenuItem(
      // Le titre de l'œuvre coiffe le sous-menu, pas cette ligne : le
      // panneau a une largeur fixe, et un titre long y déborderait.
      label: 'Œuvre',
      icon: Icons.video_library_outlined,
      children: buildAnimeMenu(context, ref, card: item.toCard()),
    ),
  ];
}

/// Enveloppe une tuile « Continuer à regarder » pour lui donner son menu.
class ContinueWatchingContextMenu extends ConsumerWidget {
  const ContinueWatchingContextMenu({
    super.key,
    required this.item,
    required this.child,
    this.onMarkWatched,
  });

  final ContinueWatchingItem item;
  final VoidCallback? onMarkWatched;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(menuStatesProvider, (_, _) {});
    return ContextMenuRegion(
      entriesBuilder: () => buildContinueWatchingMenu(
        context,
        ref,
        item: item,
        onMarkWatched: onMarkWatched,
      ),
      child: child,
    );
  }
}

/// « É04 — Le titre », ou « É04 » quand le serveur n'a pas de titre.
String _libelle(Episode e) {
  final numero = 'É${e.episodeNumber.toString().padLeft(2, '0')}';
  final titre = e.titleFr ?? e.title;
  return titre == null ? numero : '$numero — $titre';
}

/// Enveloppe une tuile d'épisode pour lui donner son menu.
class EpisodeContextMenu extends ConsumerWidget {
  const EpisodeContextMenu({
    super.key,
    required this.episode,
    required this.animeId,
    required this.siblings,
    required this.child,
  });

  final Episode episode;
  final String animeId;

  /// Les épisodes de la saison affichée, dans l'ordre. Nécessaires à
  /// « marquer vu jusqu'ici » : la commande porte sur ce que l'utilisateur a
  /// sous les yeux, pas sur toute l'œuvre.
  final List<Episode> siblings;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ContextMenuRegion(
      entriesBuilder: () => buildEpisodeMenu(
        context,
        ref,
        episode: episode,
        animeId: animeId,
        siblings: siblings,
      ),
      child: child,
    );
  }
}
