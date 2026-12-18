import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/result.dart';
import '../../domain/entities/user.dart';
import '../../domain/repositories/settings_repository.dart';

/// Une langue de lecture par profil sur cet appareil.
class LocalSettingsRepository implements SettingsRepository {
  LocalSettingsRepository(String profileKey) : _key = 'playback.$profileKey';

  final String _key;

  @override
  Future<Result<Preferences, AppFailure>> getPreferences() async {
    try {
      final store = await SharedPreferences.getInstance();
      final raw = store.getString(_key);
      if (raw == null) return const Result.ok(Preferences());
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final langs = (json['preferred_langs'] as List?)?.whereType<String>();
      return Result.ok(_language(langs ?? const []));
    } catch (_) {
      return Result.err(
        AppFailure.unknown(
          'Préférences de lecture indisponibles sur cet appareil.',
        ),
      );
    }
  }

  Preferences _language(Iterable<String> langs) =>
      Preferences(preferredLangs: [Preferences.preferredVersion(langs)]);

  @override
  Future<Result<Preferences, AppFailure>> updatePreferences(
    Preferences preferences,
  ) => updatePlaybackPreferences(preferredLangs: preferences.preferredLangs);

  @override
  Future<Result<Preferences, AppFailure>> updatePlaybackPreferences({
    required List<String> preferredLangs,
  }) async {
    try {
      final store = await SharedPreferences.getInstance();
      final prefs = _language(preferredLangs);
      final saved = await store.setString(
        _key,
        jsonEncode({'preferred_langs': prefs.preferredLangs}),
      );
      if (saved) return Result.ok(prefs);
    } catch (_) {
      // Même message si le stockage est inaccessible ou refuse l'écriture.
    }
    return Result.err(
      AppFailure.unknown(
        'Impossible d’enregistrer les préférences sur cet appareil.',
      ),
    );
  }

  @override
  Future<Result<Unit, AppFailure>> resetPreferences() async {
    final reset = await updatePreferences(const Preferences());
    return reset.map((_) => Unit.value);
  }
}
