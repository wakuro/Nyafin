import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/jellyfin_catalog.dart';
import '../../data/repositories/local_settings.dart';
import '../../session.dart';

final sessionProvider = Provider<Session>(
  (_) => throw StateError('Session non initialisée'),
);
final accountSessionProvider = Provider(
  (ref) => ref.watch(sessionProvider).api,
);
final authStateProvider = Provider(
  (ref) => ref.watch(accountSessionProvider) != null,
);
final apiProvider = Provider((ref) => ref.watch(accountSessionProvider)!);
final profileKeyProvider = Provider((ref) {
  final api = ref.watch(apiProvider);
  return '${api.base}#${api.userId}';
});
final revisionProvider = Provider((ref) => Object());
Object _revision(Ref ref) {
  ref.watch(revisionProvider);
  return Object();
}

final activityProvider = Provider(_revision);
final detailRevisionProvider = Provider.autoDispose.family(
  (ref, String id) => _revision(ref),
);
final _changeProvider = StateProvider<String?>((ref) => null);
final _firstShelfProvider = StateProvider<Shelf?>((ref) {
  ref.watch(revisionProvider);
  return null;
});
final catalogRepositoryProvider = Provider((ref) {
  var active = true;
  ref.onDispose(() => active = false);
  return JellyfinCatalog(
    ref.watch(apiProvider),
    ref.watch(profileKeyProvider),
    () {
      if (active) ref.invalidate(revisionProvider);
    },
    onChanged: (id, playback) {
      if (!active) return;
      final change = ref.read(_changeProvider.notifier);
      change.state = null;
      change.state = id;
      if (playback) {
        ref.invalidate(detailRevisionProvider(id));
        ref.invalidate(activityProvider);
      }
    },
  );
});
final shelfProvider = FutureProvider<Shelf>((ref) async {
  ref.watch(revisionProvider);
  final repo = ref.watch(catalogRepositoryProvider);
  var active = true;
  ref.onDispose(() => active = false);
  final pending = <String, Object>{};
  ref.listen(_changeProvider, (_, id) async {
    if (id == null) return;
    final token = pending[id] = Object();
    bool current() => active && pending[id] == token;
    try {
      // Une page en vol peut contenir l'ancien suivi. Lui appliquer la
      // réponse ciblée après l'assemblage, jamais l'inverse.
      final item = repo.readProgress(id);
      final (row, prefs, _) = await (
        item,
        SharedPreferences.getInstance(),
        ref.future,
      ).wait;
      if (current()) {
        ref.state = AsyncData(
          repo.updateProgress(ref.state.requireValue, id, row, prefs),
        );
      }
    } catch (_) {
      if (current()) ref.invalidateSelf();
    } finally {
      if (current()) pending.remove(id);
    }
  });
  final result = await repo.shelf(
    cancelled: () => !active,
    preview: (s) {
      if (active && !ref.state.hasValue) {
        ref.read(_firstShelfProvider.notifier).state = s;
      }
    },
  );
  if (active) ref.read(_firstShelfProvider.notifier).state = null;
  return result;
});

// Les vues de découverte peuvent montrer une sélection partielle. Pour la
// bibliothèque personnelle et les écritures, attendre l'état complet du compte.
final visibleShelfProvider = Provider((ref) {
  final shelf = ref.watch(shelfProvider);
  if (!shelf.hasValue) {
    final first = ref.watch(_firstShelfProvider);
    if (first != null) return AsyncData(first);
  }
  return shelf;
});
final settingsRepositoryProvider = Provider(
  (ref) => LocalSettingsRepository(ref.watch(profileKeyProvider)),
);
