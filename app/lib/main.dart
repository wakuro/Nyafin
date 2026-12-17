import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:media_kit/media_kit.dart';

import 'catalog.dart';
import 'core/theme/app_theme.dart';
import 'session.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  final session = Session()..start();
  runApp(
    ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final seed = palettes[session.palette] ?? palettes.values.first;
        return MaterialApp(
          key: ObjectKey(session.api),
          title: 'Nyaniflix',
          debugShowCheckedModeBanner: false,
          locale: const Locale('fr'),
          supportedLocales: const [Locale('fr')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: AppTheme.light(seed: seed),
          darkTheme: AppTheme.dark(seed: seed),
          themeMode: session.mode,
          home: session.api != null
              ? Catalog(api: session.api!, session: session)
              : session.busy && session.device.isEmpty
              ? const Scaffold(body: Center(child: CircularProgressIndicator()))
              : Login(session, key: ValueKey(session.address)),
        );
      },
    ),
  );
}
