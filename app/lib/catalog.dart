import 'dart:async';

import 'package:flutter/material.dart';

import 'details.dart';
import 'jellyfin.dart';
import 'media.dart';
import 'session.dart';

const destinations = [
  ('Accueil', Icons.home_rounded),
  ('Explorer', Icons.grid_view_rounded),
  ('Recherche', Icons.search_rounded),
  ('Favoris', Icons.favorite_rounded),
  ('Réglages', Icons.tune_rounded),
];
const videoTypes = 'Movie,Series,Episode';

class Catalog extends StatefulWidget {
  const Catalog({super.key, required this.api, required this.session});
  final Jellyfin api;
  final Session session;
  @override
  State<Catalog> createState() => _CatalogState();
}

class _CatalogState extends State<Catalog> {
  int tab = 0, revision = 0;
  Json? library;
  Jellyfin get api => widget.api;
  void select(int index, {Json? folder}) => setState(() {
    tab = index;
    library = folder;
  });
  Future<void> open(Json item) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Details(api: api, id: item['Id']),
      ),
    );
    if (mounted) setState(() => revision++);
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 830;
    final heading = tab == 0
        ? 'Nyaniflix'
        : library?['Name'] ?? destinations[tab].$1;
    return Scaffold(
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: tab,
              onDestinationSelected: select,
              labelBehavior:
                  NavigationDestinationLabelBehavior.onlyShowSelected,
              destinations: [
                for (final d in destinations)
                  NavigationDestination(icon: Icon(d.$2), label: d.$1),
              ],
            ),
      body: SafeArea(
        child: Row(
          children: [
            if (wide)
              NavigationRail(
                scrollable: true,
                labelType: NavigationRailLabelType.all,
                selectedIndex: tab,
                onDestinationSelected: select,
                leading: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.asset('assets/mark.png', width: 48),
                  ),
                ),
                destinations: [
                  for (final d in destinations)
                    NavigationRailDestination(
                      icon: Icon(d.$2),
                      label: Text(d.$1),
                    ),
                ],
              ),
            Expanded(
              child: Column(
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(wide ? 32 : 16, 14, 16, 14),
                    child: Row(
                      children: [
                        if (library != null)
                          BackButton(onPressed: () => select(0)),
                        Expanded(
                          child: Text(
                            heading,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                        ),
                        if (tab != 4)
                          IconButton(
                            tooltip: 'Actualiser',
                            icon: const Icon(Icons.refresh),
                            onPressed: () => setState(() => revision++),
                          ),
                        if (tab == 0)
                          IconButton(
                            tooltip: 'Compte',
                            onPressed: () => select(4),
                            icon: const Icon(Icons.account_circle_outlined),
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: PopScope(
                      canPop: tab == 0,
                      onPopInvokedWithResult: (popped, _) {
                        if (!popped) select(0);
                      },
                      child: switch (tab) {
                        0 => Home(
                          key: ValueKey(revision),
                          api: api,
                          open: open,
                          browse: (folder) => select(1, folder: folder),
                        ),
                        4 => Settings(widget.session, api),
                        _ => Browse(
                          key: ValueKey('$tab-${library?['Id']}'),
                          api: api,
                          open: open,
                          tab: tab,
                          library: library,
                          revision: revision,
                        ),
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class Settings extends StatelessWidget {
  const Settings(this.session, this.api, {super.key});
  final Session session;
  final Jellyfin api;
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      ListTile(
        leading: const Icon(Icons.account_circle, size: 36),
        title: Text(api.name),
        subtitle: Text('${api.server}\n${api.base}'),
      ),
      const Divider(height: 38),
      ListTile(
        title: const Text('Thème'),
        trailing: DropdownButton<ThemeMode>(
          value: session.mode,
          items: [
            for (final m in ThemeMode.values)
              DropdownMenuItem(
                value: m,
                child: Text(switch (m) {
                  ThemeMode.dark => 'Sombre',
                  ThemeMode.light => 'Clair',
                  _ => 'Système',
                }),
              ),
          ],
          onChanged: (v) => session.appearance(session.palette, v!),
        ),
      ),
      const ListTile(title: Text('Palette')),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final p in palettes.entries)
            ChoiceChip(
              label: Text(p.key),
              avatar: CircleAvatar(backgroundColor: p.value),
              selected: session.palette == p.key,
              onSelected: (_) => session.appearance(p.key, session.mode),
            ),
        ],
      ),
      const Divider(height: 48),
      ListTile(
        leading: const Icon(Icons.logout),
        title: const Text('Se déconnecter'),
        subtitle: const Text('Changer de compte ou de serveur'),
        onTap: () => session.logout(),
      ),
    ],
  );
}

class Home extends StatefulWidget {
  const Home({
    super.key,
    required this.api,
    required this.open,
    required this.browse,
  });
  final Jellyfin api;
  final ValueChanged<Json> open, browse;
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  late Future<List<List<Json>>> data = load();
  Future<List<List<Json>>> load() {
    final api = widget.api;
    return Future.wait([
      api
          .get('UserViews')
          .then(
            (r) => items(r)
                .where(
                  (v) => [
                    null,
                    '',
                    'mixed',
                    'movies',
                    'tvshows',
                    'anime',
                  ].contains(v['CollectionType']),
                )
                .toList(),
          ),
      api
          .get('UserItems/Resume', {
            'includeItemTypes': 'Movie,Episode',
            'limit': 20,
          })
          .then(items),
      api
          .get('Shows/NextUp', {'limit': 20, 'disableFirstEpisode': true})
          .then(items),
      for (final type in ['Movie', 'Series'])
        api
            .get('Items', {
              'recursive': true,
              'includeItemTypes': type,
              'sortBy': type == 'Series'
                  ? 'DateLastContentAdded'
                  : 'DateCreated',
              'sortOrder': 'Descending',
              'limit': 20,
              'fields': 'Overview',
            })
            .then(items),
    ]);
  }

  Future<void> reload() async {
    setState(() => data = load());
    try {
      await data;
    } catch (_) {
      /* FutureBuilder affiche l’erreur. */
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: data,
    builder: (context, snapshot) {
      if (snapshot.hasError) return Retry(snapshot.error!, reload);
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final lists = snapshot.data!, theme = Theme.of(context);
      final wide = MediaQuery.sizeOf(context).width >= 830;
      final featured = lists.skip(1).expand((l) => l).firstOrNull;
      return RefreshIndicator(
        onRefresh: reload,
        child: ListView(
          padding: EdgeInsets.fromLTRB(wide ? 32 : 16, 4, wide ? 32 : 16, 32),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                for (final folder in lists.first)
                  ActionChip(
                    avatar: Icon(
                      folder['CollectionType'] == 'movies'
                          ? Icons.movie_outlined
                          : Icons.video_library_outlined,
                    ),
                    label: Text(folder['Name']),
                    onPressed: () => widget.browse(folder),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            if (featured == null)
              const Center(
                child: Text(
                  'Aucune vidéo dans les bibliothèques de ce compte.',
                ),
              )
            else
              ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: SizedBox(
                  height: wide ? 340 : 235,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Artwork(widget.api, featured, wide: true),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: wide
                                ? Alignment.centerRight
                                : Alignment.topCenter,
                            end: wide
                                ? Alignment.centerLeft
                                : Alignment.bottomCenter,
                            colors: const [
                              Colors.transparent,
                              Color(0xe5100d1b),
                            ],
                          ),
                        ),
                      ),
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: () => widget.open(featured),
                          child: Padding(
                            padding: EdgeInsets.all(wide ? 36 : 20),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  position(featured) > 0
                                      ? 'REPRENDRE'
                                      : 'À DÉCOUVRIR',
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: Colors.white70,
                                    letterSpacing: 2,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  title(featured),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style:
                                      (wide
                                              ? theme.textTheme.displayMedium
                                              : theme.textTheme.headlineMedium)
                                          ?.copyWith(color: Colors.white),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  meta(featured),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white),
                                ),
                                if (wide && featured['Overview'] != null)
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 510,
                                    ),
                                    child: Text(
                                      featured['Overview'],
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white70,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            for (var i = 1; i < lists.length; i++)
              Rail(
                widget.api,
                [
                  '',
                  'Continuer à regarder',
                  'Épisodes suivants',
                  'Films récemment ajoutés',
                  'Séries et animés récents',
                ][i],
                lists[i],
                widget.open,
              ),
          ],
        ),
      );
    },
  );
}

class Browse extends StatefulWidget {
  const Browse({
    super.key,
    required this.api,
    required this.open,
    required this.tab,
    required this.library,
    required this.revision,
  });
  final Jellyfin api;
  final ValueChanged<Json> open;
  final Json? library;
  final int tab, revision;
  @override
  State<Browse> createState() => _BrowseState();
}

class _BrowseState extends State<Browse> {
  final entries = <Json>[];
  String term = '', kind = 'Tous';
  bool unseen = false, recent = false, busy = false, more = false;
  Object? error;
  Timer? debounce;
  int generation = 0;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(Browse old) {
    super.didUpdateWidget(old);
    if (widget.revision != old.revision) load();
  }

  @override
  void dispose() {
    debounce?.cancel();
    super.dispose();
  }

  Future<void> load({bool append = false}) async {
    final request = ++generation;
    final search = widget.tab == 2;
    setState(() {
      if (!append) entries.clear();
      busy = true;
      more = false;
      error = null;
    });
    if (search && term.isEmpty) {
      busy = false;
      return;
    }
    try {
      final result = await widget.api.get('Items', {
        'recursive': true,
        'includeItemTypes': switch (kind) {
          'Films' => 'Movie',
          'Séries' => 'Series',
          _ => widget.tab == 1 ? 'Movie,Series' : videoTypes,
        },
        if (widget.library != null) 'parentId': widget.library!['Id'],
        if (search) 'searchTerm': term,
        if (widget.tab == 3) 'isFavorite': true,
        if (unseen) 'isPlayed': false,
        'sortBy': recent ? 'DateCreated' : 'SortName',
        'sortOrder': recent ? 'Descending' : 'Ascending',
        'startIndex': entries.length,
        'limit': 60,
        'enableTotalRecordCount': true,
      });
      if (!mounted || request != generation) return;
      final page = items(result);
      entries.addAll(page);
      more =
          page.isNotEmpty && entries.length < (result['TotalRecordCount'] ?? 0);
    } catch (e) {
      if (request == generation) error = e;
    } finally {
      if (mounted && request == generation) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final search = widget.tab == 2;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          if (search)
            TextField(
              autofocus: true,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Film, série, animé, épisode…',
              ),
              onChanged: (s) {
                term = s.trim();
                generation++;
                debounce?.cancel();
                debounce = Timer(const Duration(milliseconds: 330), load);
              },
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              spacing: 8,
              children: [
                for (final type in ['Tous', 'Films', 'Séries'])
                  ChoiceChip(
                    label: Text(type),
                    selected: type == kind,
                    onSelected: (_) {
                      kind = type;
                      load();
                    },
                  ),
                FilterChip(
                  label: const Text('Non vus'),
                  selected: unseen,
                  onSelected: (v) {
                    unseen = v;
                    load();
                  },
                ),
                FilterChip(
                  label: const Text('Récents'),
                  selected: recent,
                  onSelected: (v) {
                    recent = v;
                    load();
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: entries.isEmpty
                ? Center(
                    child: busy
                        ? const CircularProgressIndicator()
                        : error != null
                        ? Retry(error!, load)
                        : Text(
                            search && term.isEmpty
                                ? 'Recherchez dans vos bibliothèques'
                                : widget.tab == 3
                                ? 'Aucun favori à afficher'
                                : 'Aucun résultat',
                          ),
                  )
                : CustomScrollView(
                    slivers: [
                      SliverGrid.builder(
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 205,
                              childAspectRatio: .53,
                              mainAxisSpacing: 16,
                              crossAxisSpacing: 14,
                            ),
                        itemCount: entries.length,
                        itemBuilder: (_, i) =>
                            Poster(widget.api, entries[i], widget.open),
                      ),
                      SliverToBoxAdapter(
                        child: Center(
                          child: busy
                              ? const CircularProgressIndicator()
                              : error != null
                              ? Retry(error!, () => load(append: true))
                              : more
                              ? TextButton(
                                  onPressed: () => load(append: true),
                                  child: const Text('Afficher plus'),
                                )
                              : const SizedBox(height: 24),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
