import 'package:flutter/material.dart';

import 'jellyfin.dart';
import 'media.dart';
import 'player_screen.dart';
import 'shared/widgets/clay/clay_button.dart';

class Details extends StatefulWidget {
  const Details({super.key, required this.api, required this.id});
  final Jellyfin api;
  final String id;
  @override
  State<Details> createState() => _DetailsState();
}

class _DetailsState extends State<Details> {
  Jellyfin get api => widget.api;
  late Future<Json> data = load();
  List<Json> episodes = [];
  int? season;
  bool saving = false;
  Future<Json> load() async {
    final item = await api.get('Items/${widget.id}');
    if (item['Type'] == 'Series') {
      episodes = items(
        await api.get('Shows/${widget.id}/Episodes', {
          'isMissing': false,
          'fields': 'Overview',
        }),
      );
      season ??= candidate?['ParentIndexNumber'] ?? 0;
    }
    return item;
  }

  Json? get candidate {
    final regular = episodes.where((e) => e['ParentIndexNumber'] != 0);
    return regular.where((e) => position(e) > 0).firstOrNull ??
        regular.where((e) => !watched(e)).firstOrNull ??
        regular.firstOrNull ??
        episodes.firstOrNull;
  }

  void refresh() => setState(() => data = load());
  Future<void> toggle(Json item, bool favorite) async {
    if (saving) return;
    final path =
        '${favorite ? 'UserFavoriteItems' : 'UserPlayedItems'}/${item['Id']}';
    setState(() => saving = true);
    try {
      if (favorite
          ? (item['UserData']?['IsFavorite'] == true)
          : watched(item)) {
        await api.delete(path);
      } else {
        await api.post(path);
      }
      if (mounted) refresh();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(problem(e))));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> play(Json item, {bool restart = false}) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlayerScreen(api: api, item: item, restart: restart),
      ),
    );
    if (mounted) refresh();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context),
        wide = MediaQuery.sizeOf(context).width >= 830;
    return Scaffold(
      appBar: AppBar(title: const Text('Nyaniflix')),
      body: FutureBuilder(
        future: data,
        builder: (context, snapshot) {
          if (snapshot.hasError) return Retry(snapshot.error!, refresh);
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final item = snapshot.data!,
              series = item['Type'] == 'Series',
              favorite = item['UserData']?['IsFavorite'] == true;
          final target = series ? candidate : item;
          final resume = target != null && position(target) > 0;
          final genres = (item['Genres'] as List? ?? []).join('  ·  ');
          final seasons = episodes
              .map((e) => e['ParentIndexNumber'] as int? ?? 0)
              .toSet()
              .toList();
          final list = episodes
              .where((e) => (e['ParentIndexNumber'] ?? 0) == season)
              .toList();
          final pad = wide ? 36.0 : 16.0;
          return ListView.builder(
            padding: EdgeInsets.only(bottom: 32, left: pad, right: pad),
            itemCount: list.length + 1,
            itemBuilder: (context, index) {
              if (index > 0) {
                final e = list[index - 1];
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(vertical: 6),
                  onTap: () => play(e),
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: SizedBox(
                      width: wide ? 100 : 64,
                      height: 54,
                      child: Artwork(api, e, wide: true),
                    ),
                  ),
                  title: Text('${e['IndexNumber'] ?? '–'}. ${e['Name']}'),
                  subtitle: Text(
                    [
                      if (position(e) > 0) 'En cours',
                      length(e),
                      if (wide && e['Overview'] != null) e['Overview'],
                    ].join('  ·  '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: IconButton(
                    tooltip: watched(e) ? 'Marquer non vu' : 'Marquer comme vu',
                    icon: Icon(
                      watched(e) ? Icons.check_circle : Icons.circle_outlined,
                    ),
                    onPressed: () => toggle(e, false),
                  ),
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: SizedBox(
                      width: double.infinity,
                      height: wide ? 310 : 175,
                      child: Artwork(api, item, wide: true),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    title(item),
                    style: wide
                        ? theme.textTheme.displayMedium
                        : theme.textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    [
                      meta(item),
                      if (item['OfficialRating'] != null)
                        item['OfficialRating'],
                      if (item['CommunityRating'] != null)
                        '★ ${item['CommunityRating']}',
                      if (genres.isNotEmpty) genres,
                    ].where((v) => v != '').join('   ·   '),
                  ),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 6,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (target != null)
                        ClayButton(
                          label:
                              '${resume ? 'Reprendre' : 'Lire'}${series ? ' S${target['ParentIndexNumber']} E${target['IndexNumber']}' : ''}',
                          variant: ClayVariant.primary,
                          icon: Icons.play_arrow_rounded,
                          onPressed: () => play(target),
                        ),
                      if (resume)
                        IconButton(
                          tooltip: 'Recommencer',
                          icon: const Icon(Icons.replay),
                          onPressed: () => play(target, restart: true),
                        ),
                      IconButton(
                        tooltip: favorite
                            ? 'Retirer des favoris'
                            : 'Ajouter aux favoris',
                        onPressed: saving ? null : () => toggle(item, true),
                        icon: Icon(
                          favorite ? Icons.favorite : Icons.favorite_border,
                        ),
                      ),
                      IconButton(
                        tooltip: watched(item)
                            ? 'Marquer non vu'
                            : 'Marquer comme vu',
                        onPressed: saving ? null : () => toggle(item, false),
                        icon: Icon(
                          watched(item)
                              ? Icons.check_circle
                              : Icons.check_circle_outline,
                        ),
                      ),
                    ],
                  ),
                  if (item['Overview'] != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      child: Text(
                        item['Overview'],
                        style: theme.textTheme.bodyLarge,
                      ),
                    ),
                  if (item['Type'] == 'Episode' && item['SeriesId'] != null)
                    TextButton.icon(
                      icon: const Icon(Icons.list),
                      label: const Text('Toutes les saisons'),
                      onPressed: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                Details(api: api, id: item['SeriesId']),
                          ),
                        );
                        if (mounted) refresh();
                      },
                    ),
                  if (series && episodes.isEmpty)
                    const Text('Aucun épisode disponible.'),
                  if (seasons.isNotEmpty)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        spacing: 8,
                        children: [
                          for (final n in seasons)
                            ChoiceChip(
                              label: Text(n == 0 ? 'Hors-série' : 'Saison $n'),
                              selected: season == n,
                              onSelected: (_) => setState(() => season = n),
                            ),
                        ],
                      ),
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
