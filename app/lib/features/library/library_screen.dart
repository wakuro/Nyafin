import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/di/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/entities/anime.dart';
import '../../domain/series.dart';
import '../../domain/entities/continue_watching.dart';
import '../../domain/entities/user_anime_state.dart';
import '../../shared/widgets/app_shell.dart';
import '../../shared/widgets/brand_mark.dart';
import '../../shared/widgets/clay/clay_button.dart';
import '../../shared/widgets/clay/clay_field.dart';
import '../../shared/widgets/clay/clay_progress.dart';
import '../../shared/widgets/clay/clay_tappable.dart';
import '../../shared/widgets/media/poster_card.dart';
import '../../shared/widgets/media/smart_image.dart';
import '../../shared/widgets/nyanim_loading.dart';
import '../../shared/widgets/nyanim_state.dart';
import '../../shared/widgets/spatial/ambient_backdrop.dart';
import '../catalog/catalog_controller.dart';
import '../catalog/menus/anime_menu.dart';
import '../catalog/menus/episode_menu.dart';
import '../home/home_controller.dart';
import '../home/widgets/home_rail.dart';
import '../search/browse_index.dart';
import '../search/title_search.dart';
import 'reading.dart';

part 'library_actions.dart';
part 'library_controls.dart';
part 'library_discovery.dart';
part 'library_gallery.dart';
part 'library_phone.dart';

final currentUserProvider = FutureProvider((ref) async {
  final api = ref.watch(apiProvider);
  final me = await api.get('Users/Me');
  return <String, dynamic>{
    'display_name': me['Name'] ?? api.name,
    if (me['PrimaryImageTag'] != null)
      'avatar_url':
          '${api.base}Users/${api.userId}/Images/Primary?tag=${me['PrimaryImageTag']}',
  };
});
String userHandle(Map<String, dynamic>? data) {
  final nom = (data?['display_name'] as String?)?.trim();
  if (nom != null && nom.isNotEmpty) return nom;
  final mail = data?['email'] as String? ?? '';
  final avant = mail.split('@').first;
  return avant.isEmpty ? 'moi' : avant;
}

final libraryProvider = Provider(
  (ref) => ref.watch(shelfProvider).whenData((s) => s.states.values.toList()),
);
final libraryCardsProvider = browseIndexProvider;
final libraryFilterProvider = StateProvider<WatchStatus?>((ref) => null);

/// Collections accessibles depuis la bibliothèque et les raccourcis du profil.
enum LibraryKind { all, series, movies, favorites }

final libraryKindProvider = StateProvider<LibraryKind>(
  (ref) => LibraryKind.all,
);

enum LibrarySort { updated, title, score, episodes }

final librarySortProvider = StateProvider<LibrarySort>(
  (ref) => LibrarySort.updated,
);

final librarySearchProvider = StateProvider<String>((ref) => '');

const _statusLabels = {
  WatchStatus.watching: 'En cours',
  WatchStatus.planToWatch: 'À voir',
  WatchStatus.completed: 'Terminé',
  WatchStatus.onHold: 'En pause',
  WatchStatus.dropped: 'Abandonné',
};

/// Une entrée de bibliothèque et l'œuvre qu'elle désigne.
///
/// L'état vient de la synchronisation, la vignette du cache de catalogue :
/// les deux tables sont écrites par des chemins différents, et une œuvre
/// suivie dont la fiche n'a pas encore été rapatriée existe réellement.
typedef _Entry = ({UserAnimeState state, AnimeCard? card});

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  final _actions = _LibraryActions();
  bool _searching = false;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // Quel que soit le point d’ajout (rail, fiche ou menu contextuel), un
    // ancien raccourci du profil ne doit pas masquer la toute première œuvre.
    ref.listen(libraryProvider, (previous, next) {
      if (previous?.asData?.value.every((s) => s.isDeleted) == true &&
          next.asData?.value.any((s) => !s.isDeleted) == true) {
        _clearFilters(ref);
      }
    });
    final library = ref.watch(libraryProvider);
    if (!library.hasValue) {
      if (library.hasError) {
        return _LibraryWelcome(
          child: NyanimState(
            title: 'Bibliothèque indisponible',
            message: 'Vos titres n’ont pas pu être lus sur Jellyfin.',
            action: 'Réessayer',
            onAction: () => ref.invalidate(revisionProvider),
            icon: Icons.local_library_outlined,
          ),
        );
      }
      return const _LibraryWelcome(
        child: NyanimLoading('Chargement de la bibliothèque'),
      );
    }
    final states = library.requireValue.where((s) => !s.isDeleted).toList();
    if (states.isEmpty) {
      return _LibraryDiscovery(
        onAdd: (id) => _actions.write(ref, id, add: true),
      );
    }
    final cards = ref.watch(libraryCardsProvider);
    final index = cards.valueOrNull ?? const {};
    final phone = AppShell.isPhone(context);
    final gutter = phone
        ? 20.0
        : MediaQuery.sizeOf(context).width < 700
        ? Space.md
        : Space.gutter;
    final status = ref.watch(libraryFilterProvider);
    final nature = ref.watch(libraryKindProvider);
    final tri = ref.watch(librarySortProvider);
    final recherche = ref.watch(librarySearchProvider).trim();
    final tools =
        phone &&
        (_searching ||
            recherche.isNotEmpty ||
            nature == LibraryKind.series ||
            nature == LibraryKind.movies ||
            (nature == LibraryKind.favorites && status != null));
    final statuses = states.map((entry) => entry.status).toSet();
    // Sans filtre explicite, ouvrir une collection non vide, y compris
    // après le premier ajout « À voir » ou un retour depuis une fiche.
    final filtre = phone && !tools && nature == LibraryKind.all
        ? status ?? _statusLabels.keys.firstWhere(statuses.contains)
        : status;

    final actifs = [for (final s in states) (state: s, card: index[s.animeId])];

    // La nature filtre avant tout le reste : les décomptes du menu de
    // statut doivent porter sur l'onglet ouvert, sinon « En cours 12 »
    // annonce des séries qu'on ne verra pas dans l'onglet Films.
    final deLaNature = actifs.where((e) => _matchKind(e, nature)).toList();

    final search = TitleSearch(recherche);
    List<_Entry> grouped(Iterable<_Entry> entries) =>
        distinctSeries(entries, (e) => e.state.animeId);
    final filtered = deLaNature
        .where((e) => filtre == null || e.state.status == filtre)
        .where(
          (e) =>
              recherche.isEmpty || (e.card != null && search.matches(e.card!)),
        )
        .toList();
    filtered.sort((a, b) => b.state.updatedAt.compareTo(a.state.updatedAt));
    final visibles = grouped(filtered)..sort(_comparer(tri));
    final criteria = [
      if (nature != LibraryKind.all) _kindLabels[nature]!,
      if (filtre != null) _statusLabels[filtre]!,
      if (recherche.isNotEmpty) '« $recherche »',
    ];
    final missing = actifs.any((entry) => entry.card == null);
    final loadingCards = cards.isLoading;
    final cardError = cards.hasError;
    final waitingForCards = missing && loadingCards && !cardError;
    void clearFilters() {
      _clearFilters(ref);
      if (phone) setState(() => _searching = false);
    }

    void select(WatchStatus? status, LibraryKind kind, {bool search = false}) {
      if (_scroll.hasClients) _scroll.jumpTo(0);
      ref.read(libraryFilterProvider.notifier).state = status;
      ref.read(libraryKindProvider.notifier).state = kind;
      ref.read(librarySearchProvider.notifier).state = '';
      setState(() => _searching = search);
    }

    final view = CustomScrollView(
      controller: phone ? _scroll : null,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              gutter,
              phone
                  ? Space.xs
                  : gutter == Space.md
                  ? AppShell.barHeight + Space.md
                  : AppShell.topInset,
              gutter,
              phone || gutter == Space.md ? Space.md : Space.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (phone)
                  _PhoneHeader(
                    status: filtre,
                    statuses: statuses,
                    searching: tools,
                    onSearch: () =>
                        select(null, LibraryKind.all, search: !tools),
                    onStatus: (value) => select(
                      value,
                      value == null ? LibraryKind.favorites : LibraryKind.all,
                    ),
                  ),
                if (!phone || tools)
                  _LibraryControls(
                    phone: phone,
                    kindCounts: {
                      for (final kind in LibraryKind.values)
                        kind: grouped(actifs.where((e) => _matchKind(e, kind)))
                            .length,
                    },
                    statusCounts: {
                      null: grouped(deLaNature).length,
                      for (final status in WatchStatus.values)
                        status: grouped(
                          deLaNature.where((e) => e.state.status == status),
                        ).length,
                    },
                    resultCount: visibles.length,
                    onClear: criteria.isNotEmpty && visibles.isNotEmpty
                        ? clearFilters
                        : null,
                    onRandom: visibles.isEmpty
                        ? null
                        : () {
                            final pick =
                                visibles[Random().nextInt(visibles.length)];
                            context.push(
                              '/catalog/${pick.state.animeId}',
                              extra: pick.card,
                            );
                          },
                  ),
                if (missing || cardError) ...[
                  if (waitingForCards) ...[
                    const SizedBox(height: Space.md),
                    const NyanimLoading(
                      'Récupération des titres et affiches…',
                      inline: true,
                    ),
                  ] else ...[
                    const SizedBox(height: Space.md),
                    Text(
                      cardError
                          ? 'La récupération des titres et affiches a échoué.'
                          : 'Certaines fiches ne sont pas encore disponibles.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    TextButton(
                      onPressed: () {
                        if (cards.hasError) {
                          ref.invalidate(libraryCardsProvider);
                        }
                        ref.invalidate(revisionProvider);
                      },
                      child: const Text('Réessayer les titres et affiches'),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
        if (visibles.isEmpty && !waitingForCards)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: gutter),
              child: NyanimState(
                compact: true,
                icon: Icons.filter_alt_off_outlined,
                title: 'Aucun titre ne correspond',
                message: 'Critères actifs : ${criteria.join(' · ')}.',
                action: 'Effacer les filtres',
                onAction: clearFilters,
              ),
            ),
          )
        else if (visibles.isNotEmpty &&
            phone &&
            !tools &&
            filtre == WatchStatus.watching)
          SliverToBoxAdapter(
            child: _Collections(
              entries: visibles,
              onSeeAll: (kind) => select(filtre, kind, search: true),
              onFavorite: (id) => _actions.write(ref, id, add: false),
            ),
          )
        else if (visibles.isNotEmpty)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(gutter, 0, gutter, Space.xxxl),
            sliver: _LibraryGrid(
              entries: visibles,
              onFavorite: (id) => _actions.write(ref, id, add: false),
            ),
          ),
      ],
    );
    return phone ? view : AmbientBackdrop(tone: p.brand, child: view);
  }

  static bool _matchKind(_Entry e, LibraryKind kind) {
    if (kind == LibraryKind.all) return true;
    if (kind == LibraryKind.favorites) return e.state.isFavorite;
    // Une œuvre dont la fiche n'est pas encore en cache n'a pas de nature
    // connue : on la garde dans « tout » plutôt que de la faire disparaître
    // d'un onglet à l'autre sans qu'on sache pourquoi.
    final card = e.card;
    if (card == null) return false;
    return (kind == LibraryKind.movies) == card.isMovie;
  }

  static int Function(_Entry, _Entry) _comparer(LibrarySort tri) =>
      switch (tri) {
        LibrarySort.updated => (a, b) => b.state.updatedAt.compareTo(
          a.state.updatedAt,
        ),
        LibrarySort.title => (a, b) => (a.card?.displayTitle ?? '~').compareTo(
          b.card?.displayTitle ?? '~',
        ),
        LibrarySort.score => (a, b) => (b.state.score ?? -1).compareTo(
          a.state.score ?? -1,
        ),
        LibrarySort.episodes => (a, b) => b.state.episodesWatched.compareTo(
          a.state.episodesWatched,
        ),
      };
}

class _LibraryWelcome extends StatelessWidget {
  const _LibraryWelcome({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AmbientBackdrop(
      tone: context.palette.brand,
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              Space.md,
              AppShell.isPhone(context) ? 0 : AppShell.topInset,
              Space.md,
              Space.lg,
            ),
            sliver: SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: child),
            ),
          ),
        ],
      ),
    );
  }
}
