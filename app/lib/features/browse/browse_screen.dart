import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/di/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/entities/anime.dart';
import '../../domain/repositories/catalog_repository.dart';
import '../../domain/title_search.dart';
import '../../shared/widgets/app_shell.dart';
import '../../shared/widgets/clay/clay_chip.dart';
import '../../shared/widgets/clay/clay_button.dart';
import '../../shared/widgets/clay/clay_tappable.dart';
import '../../shared/widgets/media/poster_card.dart';
import '../../shared/widgets/media/media_logo.dart';
import '../../shared/widgets/media/smart_image.dart';
import '../../shared/widgets/nyanim_state.dart';
import '../catalog/menus/anime_menu.dart';
import '../home/home_controller.dart';
import '../home/home_screen.dart';
import '../home/widgets/home_rail.dart';
import '../search/browse_index.dart';
import '../search/search_overlay.dart';

export '../search/browse_index.dart' show browseIndexProvider;

part 'cinemascope.dart';

class BrowseScreen extends ConsumerStatefulWidget {
  const BrowseScreen({super.key, this.filter});

  final String? filter;

  @override
  ConsumerState<BrowseScreen> createState() => _BrowseScreenState();
}

enum _Mode {
  libraries('Bibliothèques'),
  genres('Genres'),
  alphabet('A–Z');

  const _Mode(this.label);
  final String label;
}

// Ne retrier les titres qu'au changement d'index, pas à chaque sélection
// de lettre, de genre ou mise à jour du suivi.
final _groupsProvider = Provider.autoDispose.family((ref, _Mode mode) {
  final index = ref.watch(browseIndexProvider.select((v) => v.valueOrNull));
  final all = index?.values.toList() ?? <AnimeCard>[];
  final groups = <String, List<AnimeCard>>{};
  if (mode != _Mode.libraries) {
    final keys = {
      for (final c in all) c.id: TitleSearch.sortKey(c.displayTitle),
    };
    all.sort((a, b) => keys[a.id]!.compareTo(keys[b.id]!));
    final letter = RegExp('[A-Z]');
    final labels = <String, String>{};
    for (final c in all) {
      final key = keys[c.id]!;
      if (mode == _Mode.alphabet) {
        final initial = key.isEmpty ? '#' : key.characters.first.toUpperCase();
        (groups[letter.hasMatch(initial) ? initial : '#'] ??= []).add(c);
      } else {
        final seen = <String>{};
        for (final genre in c.genres.map(genreLabel)) {
          final label = labels.putIfAbsent(genre.toLowerCase(), () => genre);
          if (label.isNotEmpty && seen.add(label)) {
            (groups[label] ??= []).add(c);
          }
        }
      }
    }
  }
  final labels = groups.keys.toList()
    ..sort((a, b) => TitleSearch.sortKey(a).compareTo(TitleSearch.sortKey(b)));
  return (all: all, groups: groups, labels: labels);
});

class _BrowseScreenState extends ConsumerState<BrowseScreen> {
  _Mode mode = _Mode.libraries;
  String? selected, filter;

  @override
  void initState() {
    super.initState();
    selected = widget.filter;
  }

  void switchMode(_Mode next) => setState(() {
    mode = next;
    filter = null;
  });

  Widget controls(BuildContext context, bool phone) {
    final p = context.palette;
    final bar = DecoratedBox(
      decoration: BoxDecoration(
        color: p.surfaceRaised.withValues(alpha: .94),
        borderRadius: Radii.rPill,
        border: Border.all(color: p.hairline),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final tab in _Mode.values)
              Semantics(
                selected: mode == tab,
                child: TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: Size(44, phone ? 38 : 42),
                    padding: EdgeInsets.symmetric(horizontal: phone ? 12 : 20),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    backgroundColor: mode == tab ? p.accentSoft : null,
                    foregroundColor: mode == tab ? p.onAccent : p.textHigh,
                  ),
                  onPressed: () => switchMode(tab),
                  child: Text(
                    tab.label,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: phone ? 14 : 15,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    return Row(
      children: [
        if (!phone) ...[
          Expanded(
            child: Text(
              'Collection',
              style: Theme.of(context).textTheme.displaySmall
                  ?.copyWith(fontWeight: FontWeight.w700),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          flex: phone ? 1 : 2,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: bar,
          ),
        ),
        if (phone) ...[
          const SizedBox(width: 6),
          IconButton.filled(
            tooltip: 'Rechercher',
            style: IconButton.styleFrom(
              backgroundColor: p.surfaceRaised,
              foregroundColor: p.textHigh,
            ),
            onPressed: () => showSearchOverlay(context),
            icon: const Icon(Icons.search_rounded),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final refresh = ref.watch(homeRefreshProvider);
    final index = ref.watch(browseIndexProvider);
    final (:all, :groups, :labels) = ref.watch(_groupsProvider(mode));
    final phone = AppShell.isPhone(context);
    final narrow = MediaQuery.sizeOf(context).width < 700;
    final gutter = phone
        ? 16.0
        : narrow
        ? Space.md
        : Space.gutter;
    final text = Theme.of(context).textTheme;

    final discover = mode == _Mode.libraries && all.isNotEmpty;
    final cards = groups[filter] ?? all;
    final header = Padding(
      padding: EdgeInsets.fromLTRB(
        gutter,
        phone ? 8 : AppShell.topInset,
        gutter,
        16,
      ),
      child: controls(context, phone),
    );
    return CustomScrollView(
      key: ValueKey(mode),
      slivers: [
        if (discover)
          SliverToBoxAdapter(
            child: _CinemaScope(
              header: header,
              gutter: gutter,
              all: all,
              selected: selected,
              select: (id) => setState(() => selected = id),
            ),
          )
        else
          SliverToBoxAdapter(child: header),
        if (all.isNotEmpty && refresh.hasError && !refresh.isLoading)
          SliverToBoxAdapter(
            child: TextButton.icon(
              onPressed: () => ref.invalidate(revisionProvider),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Catalogue incomplet · Réessayer'),
            ),
          ),
        if (!discover && cards.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 24),
              child: Wrap(
                spacing: 6,
                runSpacing: 8,
                children: [
                  for (final label in <String?>[null, ...labels])
                    ClayChip(
                      label: label ?? 'Tout',
                      selected: label == filter,
                      onTap: () => setState(() => filter = label),
                    ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: gutter),
            sliver: _BrowseGrid(cards: cards),
          ),
        ] else if (all.isEmpty && (index.isLoading || refresh.isLoading))
          SliverToBoxAdapter(
            child: Semantics(
              liveRegion: true,
              child: Text(
                'Premier chargement du catalogue…',
                textAlign: TextAlign.center,
                style: text.bodyLarge,
              ),
            ),
          )
        else if (all.isEmpty && (index.hasError || refresh.hasError))
          SliverToBoxAdapter(
            child: NyanimState(
              title: 'Catalogue indisponible',
              message: index.hasError
                  ? 'Impossible de lire le catalogue sur le serveur.'
                  : 'Impossible de charger le catalogue. Vérifiez votre connexion.',
              icon: Icons.cloud_off_rounded,
              action: 'Réessayer',
              onAction: () {
                ref.invalidate(revisionProvider);
              },
            ),
          )
        else if (all.isEmpty)
          SliverToBoxAdapter(
            child: NyanimState(
              title: 'Le catalogue Jellyfin est vide',
              message:
                  'Recherchez une œuvre dans le catalogue complet du serveur.',
              icon: Icons.travel_explore_rounded,
              action: 'Ouvrir la recherche',
              onAction: () => showSearchOverlay(context),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: Space.xxxl)),
      ],
    );
  }
}

class _BrowseGrid extends ConsumerWidget {
  const _BrowseGrid({required this.cards});

  final List<AnimeCard> cards;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(viewingProvider).valueOrNull;
    final scaler = MediaQuery.textScalerOf(context);
    final text = Theme.of(context).textTheme;
    double line(TextStyle style) =>
        (scaler.scale(style.fontSize!) * style.height!).ceilToDouble();
    final caption =
        Space.md + 2 * line(text.titleSmall!) + line(text.bodySmall!);
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.crossAxisExtent;
        final columns = ((width + Space.lg) / (scaler.scale(190) + Space.lg))
            .ceil();
        final tileWidth = (width - (columns - 1) * Space.lg) / columns;
        return SliverGrid.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: Space.lg,
            crossAxisSpacing: Space.lg,
            mainAxisExtent: tileWidth / MediaRatio.poster + caption,
          ),
          itemCount: cards.length,
          itemBuilder: (context, i) => AnimeContextMenu(
            card: cards[i],
            child: PosterCard(
              key: ValueKey(cards[i].id),
              card: cards[i],
              onPlay: () => HomeScreen.play(context, ref, cards[i]),
              progress: progress?[cards[i].id]?.fraction(cards[i]),
              subtitle: progress?[cards[i].id]?.label(cards[i]),
              onTap: () =>
                  context.push('/catalog/${cards[i].id}', extra: cards[i]),
            ),
          ),
        );
      },
    );
  }
}
