import '../../core/result.dart';
import '../entities/user.dart';

abstract interface class SettingsRepository {
  Future<Result<Preferences, AppFailure>> getPreferences();

  Future<Result<Preferences, AppFailure>> updatePreferences(
    Preferences preferences,
  );

  Future<Result<Preferences, AppFailure>> updatePlaybackPreferences({
    required List<String> preferredLangs,
  });

  Future<Result<Unit, AppFailure>> resetPreferences();
}
