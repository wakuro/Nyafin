import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';

import 'jellyfin.dart';
import 'playback.dart';
import 'shared/widgets/clay/clay_progress.dart';

List<Json> items(dynamic result) =>
    ((result is List ? result : result['Items']) as List).cast<Json>();
String title(Json item) => item['SeriesName'] ?? item['Name'] ?? 'Sans titre';
String episode(Json item) =>
    'S${item['ParentIndexNumber'] ?? '–'} · E${item['IndexNumber'] ?? '–'}  ${item['Name'] ?? ''}';
String length(Json item) {
  final mins = fromTicks(item['RunTimeTicks']).inMinutes;
  return mins == 0
      ? ''
      : mins < 60
      ? '$mins min'
      : '${mins ~/ 60} h ${(mins % 60).toString().padLeft(2, '0')}';
}

String meta(Json item) => item['Type'] == 'Episode'
    ? episode(item)
    : [
        if (item['ProductionYear'] != null) '${item['ProductionYear']}',
        if (item['Type'] == 'Series')
          'Série'
        else if (length(item).isNotEmpty)
          length(item),
      ].join('  ·  ');
int position(Json item) => item['UserData']?['PlaybackPositionTicks'] ?? 0;
bool watched(Json item) => item['UserData']?['Played'] == true;

class Artwork extends StatelessWidget {
  const Artwork(this.api, this.item, {super.key, this.wide = false});
  final Jellyfin api;
  final Json item;
  final bool wide;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final backdrops = item['BackdropImageTags'] as List?;
    final backdrop = wide && backdrops != null && backdrops.isNotEmpty;
    final series = !wide && item['SeriesPrimaryImageTag'] != null;
    final tag = backdrop
        ? backdrops.first
        : series
        ? item['SeriesPrimaryImageTag']
        : item['ImageTags']?['Primary'];
    final id = series ? item['SeriesId'] : item['Id'];
    final empty = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            theme.colorScheme.primaryContainer,
            theme.colorScheme.surfaceContainerHigh,
          ],
        ),
      ),
      child: Center(
        child: Icon(
          item['Type'] == 'Movie'
              ? Icons.movie_outlined
              : Icons.live_tv_rounded,
          size: wide ? 58 : 36,
          color: theme.colorScheme.primary,
        ),
      ),
    );
    if (tag == null) return empty;
    final width = wide ? 1440 : 420;
    final url = api.base
        .resolve('Items/$id/Images/${backdrop ? 'Backdrop/0' : 'Primary'}')
        .replace(
          queryParameters: {'maxWidth': '$width', 'tag': tag, 'quality': '90'},
        );
    return Image.network(
      '$url',
      headers: api.headers,
      fit: BoxFit.cover,
      cacheWidth: width,
      errorBuilder: (_, _, _) => empty,
    );
  }
}

class Poster extends StatelessWidget {
  const Poster(this.api, this.item, this.open, {super.key});
  final Jellyfin api;
  final Json item;
  final ValueChanged<Json> open;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = item['RunTimeTicks'] ?? 0;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => open(item),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Artwork(api, item),
                  if (watched(item) || item['UserData']?['IsFavorite'] == true)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: CircleAvatar(
                        radius: 13,
                        backgroundColor: Colors.black87,
                        child: Icon(
                          watched(item) ? Icons.check : Icons.favorite,
                          size: 16,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  if (position(item) > 0 && total > 0)
                    Positioned(
                      bottom: 10,
                      left: 10,
                      right: 10,
                      child: ClayProgressBar(
                        value: position(item) / total,
                        trackColor: Colors.black54,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            title(item),
            style: theme.textTheme.titleSmall,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            meta(item),
            style: theme.textTheme.bodySmall,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class Rail extends StatelessWidget {
  const Rail(this.api, this.label, this.entries, this.open, {super.key});
  final Jellyfin api;
  final String label;
  final List<Json> entries;
  final ValueChanged<Json> open;
  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) return const SizedBox.shrink();
    final width = MediaQuery.sizeOf(context).width < 650 ? 132.0 : 170.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 26, bottom: 14),
          child: Text(label, style: Theme.of(context).textTheme.headlineSmall),
        ),
        SizedBox(
          height: width * 1.5 + 55,
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context)
                .copyWith(dragDevices: PointerDeviceKind.values.toSet()),
            child: ListView.separated(
              key: PageStorageKey(label),
              scrollDirection: Axis.horizontal,
              itemCount: entries.length,
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (_, i) =>
                  SizedBox(width: width, child: Poster(api, entries[i], open)),
            ),
          ),
        ),
      ],
    );
  }
}

class Retry extends StatelessWidget {
  const Retry(this.error, this.retry, {super.key});
  final Object error;
  final VoidCallback retry;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off_outlined, size: 38),
          const SizedBox(height: 14),
          Text(problem(error), textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton(onPressed: retry, child: const Text('Réessayer')),
        ],
      ),
    ),
  );
}
