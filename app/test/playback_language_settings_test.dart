import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nyafin/core/di/providers.dart';
import 'package:nyafin/core/theme/app_theme.dart';
import 'package:nyafin/data/repositories/local_settings.dart';
import 'package:nyafin/features/settings/playback_settings_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'Un ancien profil conserve uniquement sa langue à la sauvegarde',
    () async {
      const key = 'playback.a#lea';
      SharedPreferences.setMockInitialValues({
        key: jsonEncode({
          'preferred_langs': ['vf', 'vostfr'],
          'preferred_resolutions': ['720p'],
          'data_saver': true,
        }),
      });
      final profile = LocalSettingsRepository('a#lea');
      final loaded = (await profile.getPreferences()).valueOrNull!;
      expect(loaded.preferredLangs, ['vf']);
      await profile.updatePreferences(loaded);
      final store = await SharedPreferences.getInstance();
      expect(jsonDecode(store.getString(key)!), {
        'preferred_langs': ['vf'],
      });
      await profile.resetPreferences();
      expect((await profile.getPreferences()).valueOrNull!.preferredLangs, [
        'vostfr',
      ]);
    },
  );

  testWidgets('Lecture ne propose que VF et VOSTFR pour le profil actif', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      ProviderScope(
        overrides: [profileKeyProvider.overrideWithValue('a#lea')],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog<bool>(
                  context: context,
                  builder: (_) => const PlaybackSettingsDialog(),
                ),
                child: const Text('Ouvrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Ouvrir'));
    await tester.pumpAndSettle();
    expect(find.text('VOSTFR'), findsOneWidget);
    expect(find.text('VF'), findsOneWidget);
    expect(find.byType(FilterChip), findsNothing);
    expect(find.byType(SwitchListTile), findsNothing);
    await tester.tap(find.text('VF'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(find.byType(PlaybackSettingsDialog), findsNothing);
    for (final profile in ['a#lea', 'a#noe', 'b#lea']) {
      final result = await LocalSettingsRepository(profile).getPreferences();
      expect(result.valueOrNull!.preferredLangs, [
        profile == 'a#lea' ? 'vf' : 'vostfr',
      ]);
    }
  });
}
