import '../../core/result.dart';
import '../entities/user.dart';

abstract interface class SettingsRepository {
  Future<Result<Preferences, AppFailure>> getPreferences();

  Future<Result<Preferences, AppFailure>> updatePreferences(
    Preferences preferences,
  );

  /// Un champ absent conserve sa valeur sur le compte, même si elle a changé
  /// depuis l'ouverture des réglages sur cet appareil.
  Future<Result<Preferences, AppFailure>> updatePlaybackPreferences({
    List<String>? preferredLangs,
    List<String>? preferredResolutions,
    bool? dataSaver,
  });

  Future<Result<Unit, AppFailure>> resetPreferences();
}
