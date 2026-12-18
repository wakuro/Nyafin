/// Passages sautables déduits des chapitres transmis par Jellyfin.
library;

import '../../jellyfin.dart';
import '../../playback.dart';

/// Un passage sautable, avec ses bornes.
class SkipSegment {
  const SkipSegment({
    required this.kind,
    required this.start,
    required this.end,
  });

  /// `op` (générique de début) ou `ed` (de fin).
  final String kind;
  final Duration start;
  final Duration end;

  String get label => kind == 'ed' ? 'Passer le générique' : 'Passer l’intro';

  double progress(Duration position) =>
      ((position - start).inMicroseconds / (end - start).inMicroseconds).clamp(
        0.0,
        1.0,
      );

  bool contains(Duration position) => position >= start && position < end;

  /// Un générique de fin qui court jusqu'au bout du fichier n'a pas de
  /// « après » : sauter à sa fin reviendrait à terminer l'épisode. On
  /// s'arrête donc une seconde avant, ce qui laisse la lecture se conclure
  /// normalement et la progression s'enregistrer.
  Duration targetIn(Duration duration) {
    if (duration <= Duration.zero) return end;
    final limite = duration - const Duration(seconds: 1);
    return end >= duration && limite > start ? limite : end;
  }
}

/// Ce que les titres de chapitres emploient pour dire « générique ».
///
/// La casse, la ponctuation et la langue varient d'un groupe à l'autre —
/// « OP », « Opening », « Intro », « Générique de fin », parfois numérotés.
/// On compare donc sur des **mots** réduits, jamais sur des libellés entiers.
const _openingWords = ['op', 'opening', 'intro', 'ouverture'];
const _endingWords = ['ed', 'ending', 'outro', 'credits', 'generiques'];

/// « Générique » seul ne dit pas lequel : c'est le qualificatif qui tranche.
const _endQualifiers = ['fin', 'final', 'end'];
const _startQualifiers = ['debut', 'start', 'ouverture'];

/// Ce qui n'est **pas** un générique malgré un titre proche.
///
/// « Preview », « Next Episode », « Prologue » se glissent volontiers entre
/// les chapitres. Les sauter ferait manquer de vrais passages.
const _neverSkip = ['preview', 'prochain', 'prologue', 'part', 'partie'];

String _fold(String s) {
  const accents = {
    'é': 'e',
    'è': 'e',
    'ê': 'e',
    'à': 'a',
    'â': 'a',
    'î': 'i',
    'ï': 'i',
    'ô': 'o',
    'û': 'u',
    'ù': 'u',
    'ç': 'c',
  };
  final base = s.toLowerCase().split('').map((c) => accents[c] ?? c).join();
  return base
      .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

String? _kindOf(String titre) {
  final mots = _fold(titre).split(' ').where((m) => m.isNotEmpty).toSet();
  if (mots.isEmpty) return null;
  if (mots.any(_neverSkip.contains)) return null;

  // « Générique » seul est ambigu — c'est presque toujours celui de fin,
  // mais « presque » ne suffit pas pour sauter du contenu. On exige donc le
  // qualificatif, quitte à ne rien proposer.
  if (mots.contains('generique')) {
    if (mots.any(_endQualifiers.contains)) return 'ed';
    if (mots.any(_startQualifiers.contains)) return 'op';
    return null;
  }

  if (mots.any(_openingWords.contains)) return 'op';
  if (mots.any(_endingWords.contains)) return 'ed';
  return null;
}

/// Un chapitre tel que mpv le décrit.
class Chapter {
  const Chapter({required this.title, required this.start});

  final String title;
  final Duration start;
}

/// Déduit les segments sautables d'une liste de chapitres.
///
/// La fin d'un chapitre est le début du suivant — mpv ne donne que les
/// débuts. Le dernier se termine à la fin du fichier.
List<SkipSegment> segmentsFromChapters(
  List<Chapter> chapters,
  Duration duration,
) {
  final segments = <SkipSegment>[];
  for (var i = 0; i < chapters.length; i++) {
    final kind = _kindOf(chapters[i].title);
    if (kind == null) continue;
    if (kind == 'op' && i + 1 == chapters.length) continue;
    final fin = i + 1 < chapters.length ? chapters[i + 1].start : duration;
    // Un « chapitre » d'une poignée de secondes est un marqueur, pas un
    // générique : proposer de le sauter ferait clignoter un bouton.
    if (chapters[i].start.isNegative ||
        fin > duration ||
        fin - chapters[i].start < const Duration(seconds: 10)) {
      continue;
    }
    segments.add(SkipSegment(kind: kind, start: chapters[i].start, end: fin));
  }
  return segments;
}

/// Les bornes explicites de Jellyfin priment sur les titres de chapitres.
List<SkipSegment> jellyfinSegments(
  Iterable<Json> rows,
  List<Chapter> chapters,
  Duration duration,
) {
  final explicit = <SkipSegment>[];
  for (final row in rows) {
    final kind = switch (row['Type']) {
      'Intro' => 'op',
      'Outro' => 'ed',
      _ => null,
    };
    if (kind == null || row['StartTicks'] is! int || row['EndTicks'] is! int) {
      continue;
    }
    final start = fromTicks(row['StartTicks']);
    final end = fromTicks(row['EndTicks']);
    if (start.isNegative || end <= start || end > duration) continue;
    explicit.add(SkipSegment(kind: kind, start: start, end: end));
  }
  return [
    ...explicit,
    for (final ch in segmentsFromChapters(chapters, duration))
      if (!explicit.any(
        (s) => s.kind == ch.kind || (s.start < ch.end && s.end > ch.start),
      ))
        ch,
  ]..sort((a, b) => a.start.compareTo(b.start));
}

/// Le segment dans lequel se trouve la lecture, s'il y en a un.
SkipSegment? segmentAt(List<SkipSegment> segments, Duration position) {
  for (final s in segments) {
    if (s.contains(position)) return s;
  }
  return null;
}
