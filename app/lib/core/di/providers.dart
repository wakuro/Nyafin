import 'package:flutter_riverpod/flutter_riverpod.dart';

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
final catalogRepositoryProvider = Provider((ref) {
  var active = true;
  ref.onDispose(() => active = false);
  return JellyfinCatalog(
    ref.watch(apiProvider),
    ref.watch(profileKeyProvider),
    () {
      if (active) ref.invalidate(revisionProvider);
    },
  );
});
final shelfProvider = FutureProvider((ref) {
  ref.watch(revisionProvider);
  return ref.watch(catalogRepositoryProvider).shelf();
});
final settingsRepositoryProvider = Provider(
  (ref) => LocalSettingsRepository(ref.watch(profileKeyProvider)),
);
