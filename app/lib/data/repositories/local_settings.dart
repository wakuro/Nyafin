import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/result.dart';
import '../../domain/entities/user.dart';
import '../../domain/repositories/settings_repository.dart';

/// Un seul document local par profil : une mise à jour partielle ne touche
/// ni les autres réglages de l'appareil ni les autres profils.
class LocalSettingsRepository implements SettingsRepository {
  LocalSettingsRepository(String profileKey) : _key = 'playback.$profileKey';

  final String _key;

  Future<Result<Preferences, AppFailure>> _access({
    Preferences Function(Preferences)? change,
    bool reset = false,
  }) async {
    try {
      final store = await SharedPreferences.getInstance();
      var prefs = const Preferences();
      final raw = store.getString(_key);
      if (!reset && raw != null) {
        final json = jsonDecode(raw) as Map<String, dynamic>;
        prefs = Preferences(
          preferredLangs: [
            Preferences.preferredVersion(
              List<String>.from(json['preferred_langs'] ?? []),
            ),
          ],
          preferredResolutions: List<String>.from(
            json['preferred_resolutions'] ?? prefs.preferredResolutions,
          ),
          dataSaver: json['data_saver'] == true,
        );
      }
      if (change != null) prefs = change(prefs);
      if ((change != null || reset) &&
          !await store.setString(
            _key,
            jsonEncode({
              'preferred_langs': prefs.preferredLangs,
              'preferred_resolutions': prefs.preferredResolutions,
              'data_saver': prefs.dataSaver,
            }),
          )) {
        return Result.err(
          AppFailure.unknown(
            'Impossible d’enregistrer les préférences sur cet appareil.',
          ),
        );
      }
      return Result.ok(prefs);
    } catch (_) {
      return Result.err(
        AppFailure.unknown(
          'Préférences de lecture indisponibles sur cet appareil.',
        ),
      );
    }
  }

  @override
  Future<Result<Preferences, AppFailure>> getPreferences() => _access();

  @override
  Future<Result<Preferences, AppFailure>> updatePreferences(
    Preferences preferences,
  ) => _access(change: (_) => preferences);

  @override
  Future<Result<Preferences, AppFailure>> updatePlaybackPreferences({
    List<String>? preferredLangs,
    List<String>? preferredResolutions,
    bool? dataSaver,
  }) => _access(
    change: (prefs) => Preferences(
      preferredLangs: preferredLangs ?? prefs.preferredLangs,
      preferredResolutions: preferredResolutions ?? prefs.preferredResolutions,
      dataSaver: dataSaver ?? prefs.dataSaver,
    ),
  );

  @override
  Future<Result<Unit, AppFailure>> resetPreferences() async {
    final reset = await _access(reset: true);
    return reset.map((_) => Unit.value);
  }
}
