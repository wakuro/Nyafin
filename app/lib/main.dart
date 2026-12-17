import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';

import 'core/di/providers.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/appearance_controller.dart';
import 'core/theme/desktop_icon.dart';
import 'shared/widgets/media/artwork_scope.dart';
import 'session.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    final license = await rootBundle.loadString('assets/fonts/Inter-OFL.txt');
    yield LicenseEntryWithLineBreaks(const ['Inter'], license);
  });

  try {
    MediaKit.ensureInitialized();
  } catch (error, stack) {
    // Bibliothèques natives absentes : tout marche sauf la lecture.
    debugPrint('Lecteur vidéo indisponible : $error');
    debugPrintStack(stackTrace: stack);
  }

  runApp(NyafinApp(session: Session()..start()));
}

class NyafinApp extends StatelessWidget {
  const NyafinApp({required this.session, super.key});
  final Session session;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (_, child) => ProviderScope(
      // Une session a son propre routeur, ses caches et ses réglages.
      key: ObjectKey(session.api),
      overrides: [sessionProvider.overrideWithValue(session)],
      child: child!,
    ),
    child: const _App(),
  );
}

class _App extends ConsumerWidget {
  const _App();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final api = ref.watch(accountSessionProvider);

    return ValueListenableBuilder(
      valueListenable: ref.watch(appearanceControllerProvider),
      builder: (context, appearance, _) => MaterialApp.router(
        title: 'Nyafin',
        supportedLocales: const [Locale('fr')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(seed: appearance.palette.seed),
        darkTheme: AppTheme.dark(seed: appearance.palette.seed),
        themeMode: appearance.mode,
        themeAnimationDuration:
            appearance.reduceMotion || MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : kThemeAnimationDuration,
        builder: (context, child) {
          final media = MediaQuery.of(context);
          return MediaQuery(
            data: media.copyWith(
              disableAnimations:
                  media.disableAnimations || appearance.reduceMotion,
            ),
            child: ArtworkScope(
              server: api?.base,
              headers: api?.headers,
              child: DesktopIcon(appearance: appearance, child: child!),
            ),
          );
        },
        routerConfig: router,
      ),
    );
  }
}
