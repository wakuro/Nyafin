import 'dart:async';

import 'package:media_kit/media_kit.dart';

import '../../jellyfin.dart';
import '../../playback.dart';

/// mpv peut signaler un refus avant que la durée du fichier soit connue.
/// Ne pas conserver les écouteurs d'un essai lors du passage au flux suivant.
Future<void> openMedia(
  Player player,
  Playback play, {
  bool firstLoad = false,
}) async {
  Future<void> start() async {
    final media = Media(
      play.url.toString(),
      httpHeaders: play.api.headers,
      start: play.start,
    );
    // Sur un lecteur vierge, loadfile évite le fichier temporaire de loadlist.
    // Lors d'un repli, open réinitialise aussi la liste de lecture précédente.
    if (firstLoad) {
      await player.add(media);
      await player.jump(0);
    } else {
      await player.open(media);
    }
  }

  final ready = Completer<void>();
  void fail() {
    if (!ready.isCompleted) {
      ready.completeError(const Failure('Impossible d’ouvrir la vidéo.'));
    }
  }

  final duration = player.stream.duration.listen((value) {
    if (value > Duration.zero && !ready.isCompleted) ready.complete();
  }, onDone: fail);
  final errors = player.stream.error.listen((_) => fail());
  try {
    await Future.wait<void>([
      ready.future,
      start(),
    ], eagerError: true).timeout(const Duration(seconds: 25));
  } finally {
    await duration.cancel();
    await errors.cancel();
  }
}
