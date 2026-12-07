import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/app_tokens.dart';
import 'features/activity_detail/presentation/activity_detail_screen.dart';
import 'features/auth/presentation/auth_controller.dart';
import 'features/auth/presentation/login_screen.dart';
import 'features/auth/presentation/register_screen.dart';
import 'features/home/home_screen.dart';
import 'features/onboarding/presentation/intervals_connect_screen.dart';
import 'features/onboarding/presentation/zone_wizard_screen.dart';
import 'features/performance/performance_screen.dart';
import 'features/plan/plan_screen.dart';
import 'features/plan/presentation/block_wizard_screen.dart';
import 'features/plan/presentation/race_history_screen.dart';
import 'features/plan/presentation/session_detail_screen.dart';
import 'features/profile/presentation/gear_management_screen.dart';
import 'features/profile/presentation/zone_settings_screen.dart';
import 'features/profile/profile_screen.dart';
import 'features/shell/app_shell.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();

final _routerProvider = Provider<GoRouter>((ref) {
  final authNotifier = ref.watch(authControllerProvider.notifier);

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/splash',
    refreshListenable: authNotifier.routerRefreshNotifier,
    redirect: (context, state) {
      final authState = ref.read(authControllerProvider);
      final location = state.matchedLocation;

      if (authState.status == AuthStatus.loading) {
        return location == '/splash' ? null : '/splash';
      }

      if (authState.status == AuthStatus.unauthenticated) {
        if (location == '/login' || location == '/register') {
          return null;
        }
        return '/login';
      }

      // Authenticated
      if (authState.needsOnboarding) {
        if (location == '/onboarding/intervals' ||
            location == '/onboarding/zones') {
          return null;
        }
        return '/onboarding/intervals';
      }

      if (location == '/splash' ||
          location == '/login' ||
          location == '/register') {
        return '/home';
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const _SplashScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/register',
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: '/onboarding/intervals',
        builder: (context, state) => const IntervalsConnectScreen(),
      ),
      GoRoute(
        path: '/onboarding/zones',
        builder: (context, state) => const ZoneWizardScreen(),
      ),
      GoRoute(
        path: '/activities/:id',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final id = state.pathParameters['id'] ?? '';
          return ActivityDetailScreen(activityId: id);
        },
      ),
      GoRoute(
        path: '/plan/wizard',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const BlockWizardScreen(),
      ),
      GoRoute(
        path: '/plan/sessions/:id',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final id = state.pathParameters['id'] ?? '';
          return SessionDetailScreen(sessionId: id);
        },
      ),
      GoRoute(
        path: '/plan/races',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const RaceHistoryScreen(),
      ),
      GoRoute(
        path: '/profile/zones',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const ZoneSettingsScreen(),
      ),
      GoRoute(
        path: '/profile/gears',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const GearManagementScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/plan',
                builder: (context, state) => const PlanScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/performance',
                builder: (context, state) => const PerformanceScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.directions_run_rounded, size: 48, color: t.accent),
            const SizedBox(height: 12),
            const Text(
              'Running Track',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: t.accent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class RunningTrackApp extends ConsumerWidget {
  const RunningTrackApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final router = ref.watch(_routerProvider);

    return MaterialApp.router(
      title: 'Running Track',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
