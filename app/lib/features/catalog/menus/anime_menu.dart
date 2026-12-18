import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/providers.dart';
import '../../../domain/entities/anime.dart';
import '../../../shared/widgets/menu/context_menu.dart';
import '../../home/home_controller.dart';
import '../catalog_controller.dart';
import 'played_confirmation.dart';

final menuStatesProvider = Provider.autoDispose(
  (ref) => ref.watch(shelfProvider).whenData((s) => s.states),
);

/// Ce que propose un clic droit sur une œuvre.
///
/// L'ordre n'est pas décoratif : ce qu'on fait le plus souvent en haut, ce
/// qui modifie durablement au milieu, ce qui détruit tout en bas et séparé.
/// Un « Restaurer » voisin de « Lire » finit par être cliqué par accident.
///
/// Les états déjà vrais sont **cochés** plutôt que proposés à la bascule :
/// « Favori » coché dit où l'on en est, là où « Retirer des favoris » oblige
/// à lire l'intitulé pour deviner l'état courant.
List<ContextMenuEntry> buildAnimeMenu(
  BuildContext context,
  WidgetRef ref, {
  required AnimeCard card,
  VoidCallback? onOpen,
  String? episodeId,
}) {
  final states = ref.read(menuStatesProvider).valueOrNull;
  final etat = states?[card.id];
  final reprise = ref
      .read(continueWatchingProvider)
      .valueOrNull
      // Sur la fiche, le choix explicite de la saison prime sur l’accueil.
      ?.where(
        (i) =>
            i.animeId == card.id &&
            (episodeId == null || i.episodeId == episodeId),
      )
      .firstOrNull;
  final favori = etat?.isFavorite ?? false;
  final play =
      reprise?.episodeId ?? episodeId ?? (card.isMovie ? card.id : null);
  final messenger = ScaffoldMessenger.maybeOf(context);

  Future<void> modifier(LibraryWrite write) async {
    final failure = (await write).errorOrNull;
    if (context.mounted && failure != null) {
      messenger?.showSnackBar(SnackBar(content: Text(failure.message)));
    }
  }

  Future<void> marquer({required bool vu}) async {
    // Ce menu s'ouvre aussi sur un **appui long**, pour les trackpads sans
    // clic droit, et il est monté sur toutes les affiches de l'application.
    // Sans garde-fou, une pression un peu trop tenue puis un clic suffisait
    // à basculer les 148 épisodes d'une série entière — écriture serveur
    // autoritaire, immédiate, que rien ne signalait et qu'il fallait ensuite
    // défaire à la main. Ce qui se répare épisode par épisode mérite qu'on
    // demande d'abord.
    if (!await confirmPlayedChange(context, card, vu) || !context.mounted) {
      return;
    }
    try {
      await ref.read(catalogRepositoryProvider).mark([card.id], vu);
    } catch (e) {
      if (context.mounted) {
        messenger?.showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> changeStatus(WatchStatus status) async {
    if (etat?.status == status) return;
    if (changesPlayed(etat?.status, status) &&
        !await confirmPlayedChange(
          context,
          card,
          status == WatchStatus.completed,
        )) {
      return;
    }
    if (context.mounted) {
      await modifier(
        ref.read(setWatchStatusProvider)(
          card.id,
          status,
          resetConfirmed: etat?.status == WatchStatus.completed,
        ),
      );
    }
  }

  return [
    ContextMenuLabel(card.displayTitle),
    ContextMenuItem(
      label: reprise == null ? 'Lire' : 'Reprendre',
      icon: Icons.play_arrow_rounded,
      trailing: reprise?.label,
      onTap: () => play == null
          ? context.push('/catalog/${card.id}?autoplay=1', extra: card)
          : context.push('/player/$play?animeId=${card.id}'),
    ),
    if (onOpen != null ||
        GoRouter.maybeOf(context)?.state.uri.path != '/catalog/${card.id}')
      ContextMenuItem(
        label: 'Ouvrir la fiche',
        icon: Icons.info_outline_rounded,
        onTap: onOpen ?? () => context.push('/catalog/${card.id}', extra: card),
      ),
    const ContextMenuDivider(),
    ContextMenuItem(
      label: 'Favori',
      icon: favori ? Icons.favorite_rounded : Icons.favorite_border_rounded,
      checked: favori,
      enabled: states != null,
      onTap: () => modifier(ref.read(toggleFavoriteProvider)(card.id)),
    ),
    ContextMenuItem(
      label: 'Statut de suivi',
      enabled: states != null,
      icon: Icons.bookmark_outline_rounded,
      trailing: _statutLabel[etat?.status],
      children: [
        for (final entree in _statutLabel.entries)
          ContextMenuItem(
            label: entree.value,
            checked: etat?.status == entree.key,
            onTap: () => changeStatus(entree.key),
          ),
      ],
    ),
    const ContextMenuDivider(),
    ContextMenuItem(
      label: card.isMovie ? 'Marquer comme vu' : 'Tout marquer comme vu',
      icon: Icons.done_all_rounded,
      onTap: () => marquer(vu: true),
    ),
    ContextMenuItem(
      label: card.isMovie
          ? 'Marquer comme non vu'
          : 'Tout marquer comme non vu',
      icon: Icons.remove_done_rounded,
      onTap: () => marquer(vu: false),
    ),
    const ContextMenuDivider(),
    ContextMenuItem(
      label: 'Copier le titre',
      icon: Icons.copy_rounded,
      onTap: () => Clipboard.setData(ClipboardData(text: card.displayTitle)),
    ),
  ];
}

const _statutLabel = {
  WatchStatus.watching: 'En cours',
  WatchStatus.planToWatch: 'À voir',
  WatchStatus.completed: 'Terminé',
  WatchStatus.onHold: 'En pause',
  WatchStatus.dropped: 'Abandonné',
};

/// Enveloppe une vignette pour lui donner le menu d'œuvre.
///
/// Un widget dédié plutôt qu'un appel direct à [ContextMenuRegion] : le menu
/// se construit **à l'ouverture**, avec l'état du moment. Un rail d'accueil
/// reste affiché des minutes entières ; un menu figé à la construction
/// afficherait « Favori » décoché sur une œuvre qu'on vient d'aimer.
class AnimeContextMenu extends ConsumerWidget {
  const AnimeContextMenu({
    super.key,
    required this.card,
    required this.child,
    this.onOpen,
    this.episodeId,
  });

  final AnimeCard card;
  final Widget child;
  final VoidCallback? onOpen;
  final String? episodeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(menuStatesProvider, (_, _) {});
    return ContextMenuRegion(
      entriesBuilder: () => buildAnimeMenu(
        context,
        ref,
        card: card,
        onOpen: onOpen,
        episodeId: episodeId,
      ),
      child: child,
    );
  }
}
