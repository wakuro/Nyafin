import 'jellyfin.dart';
import 'playback.dart';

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
