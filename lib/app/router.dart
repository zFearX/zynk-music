import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/artist/presentation/artist_profile_screen.dart';
import '../features/auth/controller/auth_controller.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/creator/presentation/creator_studio_screen.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/library/presentation/library_screen.dart';
import '../features/notifications/presentation/notifications_screen.dart';
import '../features/profile/presentation/profile_screen.dart';
import '../features/recap/presentation/recap_screen.dart';
import '../features/search/presentation/search_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/shell/presentation/zynk_shell.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final authState = ref.watch(authControllerProvider);

  return GoRouter(
    initialLocation: '/home',
    redirect: (context, state) {
      if (!authState.isInitialized) return null;
      final isLoggedIn = authState.isAuthenticated;
      final onLogin = state.matchedLocation == '/login';

      if (!isLoggedIn && !onLogin) return '/login';
      if (isLoggedIn && onLogin) return '/home';
      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) {
          return ZynkShell(
            location: state.uri.toString(),
            child: child,
          );
        },
        routes: [
          GoRoute(
            path: '/home',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: HomeScreen(),
            ),
          ),
          GoRoute(
            path: '/search',
            pageBuilder: (context, state) => NoTransitionPage(
              child: SearchScreen(
                initialQuery: state.uri.queryParameters['q'] ?? '',
              ),
            ),
          ),
          GoRoute(
            path: '/library',
            pageBuilder: (context, state) => NoTransitionPage(
              child: LibraryScreen(
                selectedPlaylistId: state.uri.queryParameters['playlist'],
              ),
            ),
          ),
          GoRoute(
            path: '/recap',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: RecapScreen(),
            ),
          ),
          GoRoute(
            path: '/artist/:id',
            pageBuilder: (context, state) => NoTransitionPage(
              child: ArtistProfileScreen(
                artistId: state.pathParameters['id'],
              ),
            ),
          ),
          GoRoute(
            path: '/artist',
            pageBuilder: (context, state) => NoTransitionPage(
              child: ArtistProfileScreen(
                artistName: state.uri.queryParameters['name'],
              ),
            ),
          ),
          GoRoute(
            path: '/creator',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: CreatorStudioScreen(),
            ),
          ),
          GoRoute(
            path: '/profile',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: ProfileScreen(),
            ),
          ),
          GoRoute(
            path: '/user/:id',
            pageBuilder: (context, state) => NoTransitionPage(
              child: ProfileScreen(
                userId: state.pathParameters['id'],
              ),
            ),
          ),
          GoRoute(
            path: '/notifications',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: NotificationsScreen(),
            ),
          ),
          GoRoute(
            path: '/settings',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: SettingsScreen(),
            ),
          ),
        ],
      ),
    ],
  );
});
