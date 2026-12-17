import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/entities/anime.dart';
import '../../domain/repositories/catalog_repository.dart';
import '../../features/browse/browse_screen.dart';
import '../../features/catalog/catalog_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/library/library_screen.dart';
import '../../features/profile/profile_screen.dart';
import '../../features/auth/auth_form.dart';
import '../../features/player/player_screen.dart';
import '../../features/settings/advanced/advanced_settings_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/taste/taste_settings_screen.dart';
import '../../shared/widgets/app_shell.dart';
import '../di/providers.dart';
import '../theme/clay_tokens.dart';

final entryRouteProvider = Provider<String>((_) => '/home');

final routerProvider = Provider<GoRouter>((ref) {
  final connected = ref.watch(authStateProvider);

  final router = GoRouter(
    initialLocation: connected ? ref.watch(entryRouteProvider) : '/login',
    redirect: (_, state) =>
        !connected && state.matchedLocation != '/login' ? '/login' : null,
    routes: [
      GoRoute(
        path: '/login',
        builder: (_, _) => Consumer(
          builder: (_, ref, _) {
            final session = ref.watch(sessionProvider);
            return ListenableBuilder(
              listenable: session,
              builder: (_, _) => AuthForm(session: session),
            );
          },
        ),
      ),

      // Le lecteur est **hors** de la coquille : la barre de navigation n'a
      // rien à faire au-dessus d'une vidéo en plein écran.
      GoRoute(
        path: '/player/:episodeId',
        builder: (context, state) => PlayerScreen(
          key: ValueKey(state.pathParameters['episodeId']),
          episodeId: state.pathParameters['episodeId']!,
          animeId: state.uri.queryParameters['animeId'],
          openSources: state.uri.queryParameters['sources'] == '1',
          restart: state.uri.queryParameters['restart'] == '1',
        ),
      ),

      // Tout le reste partage la barre haute, qui ne se reconstruit donc
      // jamais d'un écran à l'autre.
      ShellRoute(
        builder: (context, state, child) => AppShell(child: child),
        routes: [
          GoRoute(
            path: '/home',
            pageBuilder: (context, state) =>
                _shellPage(context, state, const HomeScreen()),
          ),
          GoRoute(
            path: '/home/category/:key',
            redirect: (_, state) => state.extra is HomeSection ? null : '/home',
            pageBuilder: (context, state) => _shellPage(
              context,
              state,
              CategoryScreen(initial: state.extra! as HomeSection),
            ),
          ),
          GoRoute(
            path: '/browse',
            pageBuilder: (context, state) => _shellPage(
              context,
              state,
              BrowseScreen(filter: state.uri.queryParameters['f']),
            ),
          ),
          GoRoute(
            path: '/catalog/:animeId',
            pageBuilder: (context, state) => _shellPage(
              context,
              state,
              CatalogScreen(
                key: ValueKey(state.uri),
                animeId: state.pathParameters['animeId']!,
                initialCard: state.extra is AnimeCard
                    ? state.extra as AnimeCard
                    : null,
                autoplay: state.uri.queryParameters['autoplay'] == '1',
              ),
            ),
          ),
          GoRoute(
            path: '/profile',
            pageBuilder: (context, state) =>
                _shellPage(context, state, const ProfileScreen()),
          ),
          GoRoute(
            path: '/library',
            pageBuilder: (context, state) =>
                _shellPage(context, state, const LibraryScreen()),
          ),
          GoRoute(
            path: '/settings',
            pageBuilder: (context, state) =>
                _shellPage(context, state, const SettingsScreen()),
          ),
          GoRoute(
            path: '/settings/taste',
            pageBuilder: (context, state) =>
                _shellPage(context, state, const TasteSettingsScreen()),
          ),
          GoRoute(
            path: '/settings/advanced',
            pageBuilder: (context, state) =>
                _shellPage(context, state, const AdvancedSettingsScreen()),
          ),
        ],
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
  });
  return router;
});

/// Sur iOS, la transition de la plateforme gère le retour interactif depuis
/// le bord. Ailleurs, conserver le fondu court dans la coquille fixe.
Page<void> _shellPage(BuildContext context, GoRouterState state, Widget child) {
  if (state.uri.path.startsWith('/settings/')) {
    child = EscapeBack(fallback: '/settings', child: child);
  }
  if (Theme.of(context).platform == TargetPlatform.iOS) {
    return MaterialPage<void>(key: state.pageKey, child: child);
  }
  final duration = Motion.duration(context, Motion.instant);
  return CustomTransitionPage(
    key: state.pageKey,
    transitionDuration: duration,
    reverseTransitionDuration: duration,
    child: child,
    transitionsBuilder: (context, animation, _, child) =>
        Motion.reduced(context)
        ? child
        : FadeTransition(
            opacity: animation.drive(CurveTween(curve: Motion.standard)),
            child: child,
          ),
  );
}
