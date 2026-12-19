import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../domain/entities/continue_watching.dart';
import '../../shared/widgets/clay/clay_progress.dart';

extension Reading on ContinueWatchingItem {
  String episodeLabel(WidgetRef ref) {
    return isMovie ? "Film" : "S$seasonNumber E$episodeNumber";
  }

  String get timeLabel {
    final remaining = remainingSeconds;
    if (remaining == null) {
      return 'À ${formatDuration(Duration(seconds: progressSeconds))}';
    }
    final minutes = (remaining / 60).ceil();
    return '$minutes min restante${minutes == 1 ? '' : 's'}';
  }

  void resume(BuildContext context) =>
      context.push('/player/$episodeId?animeId=$animeId');

  Widget progressBar(BuildContext context) => LinearProgressIndicator(
    value: progress,
    stopIndicatorRadius: 0,
    trackGap: 0,
    color: context.palette.galleryAccent,
    backgroundColor: context.palette.textMid.withValues(alpha: .45),
    minHeight: 4,
    borderRadius: Radii.rPill,
    semanticsLabel: animeTitle,
  );
}
