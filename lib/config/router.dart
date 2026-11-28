import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../providers/auth_provider.dart';
import '../screens/auth/forgot_password_screen.dart';
import '../screens/blog/blog_screen.dart';
import '../screens/blog/post_detail_screen.dart';
import '../services/app_config_service.dart';
import '../screens/auth/login_screen.dart';
import '../screens/auth/register_screen.dart';
import '../screens/campaigns/campaign_detail_screen.dart';
import '../screens/campaigns/campaigns_screen.dart';
import '../screens/heroes/heroes_screen.dart';
import '../screens/home/home_screen.dart';
import '../screens/map/map_screen.dart';
import '../screens/onboarding/onboarding_screen.dart';
import '../screens/plants/add_plant_screen.dart';
import '../screens/plants/my_plants_screen.dart';
import '../screens/plants/plant_detail_screen.dart';
import '../screens/profile/profile_screen.dart';
import '../screens/splash/splash_screen.dart';
import '../widgets/app_shell.dart';

class _AuthNotifier extends ChangeNotifier {
  bool _loggedIn = false;
  bool get loggedIn => _loggedIn;

  set loggedIn(bool value) {
    if (_loggedIn != value) {
      _loggedIn = value;
      notifyListeners();
    }
  }
}

final _authNotifier = _AuthNotifier();

final routerProvider = Provider<GoRouter>((ref) {
  ref.listen(authProvider, (prev, next) {
    _authNotifier.loggedIn = next.isLoggedIn;
  });

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: _authNotifier,
    redirect: (context, state) {
      final isLoggedIn = _authNotifier.loggedIn;
      final loc = state.matchedLocation;
      final isAuthRoute =
          loc == '/login' || loc == '/register' || loc == '/forgot-password';
      // الإضافة فقط تتطلب تسجيل دخول — باقي الصفحات (ومنها الحملات) متاحة للجميع
      final needsAuth = loc == '/plants/add';

      if (loc == '/') return '/splash';
      if (!isLoggedIn && needsAuth) return '/login';
      if (isLoggedIn && isAuthRoute) return '/home';
      return null;
    },
    routes: [
      GoRoute(
        path: '/',
        redirect: (_, _) => '/splash',
      ),
      GoRoute(
        path: '/splash',
        pageBuilder: (_, _) => _fade(const SplashScreen()),
      ),
      GoRoute(
        path: '/onboarding',
        pageBuilder: (_, _) => _fade(const OnboardingScreen()),
      ),
      GoRoute(
        path: '/login',
        pageBuilder: (_, _) => _fade(const LoginScreen()),
      ),
      GoRoute(
        path: '/register',
        pageBuilder: (_, state) => _fade(RegisterScreen(
          verifyPhone: state.uri.queryParameters['verify'],
        )),
      ),
      GoRoute(
        path: '/forgot-password',
        pageBuilder: (_, _) => _fade(const ForgotPasswordScreen()),
      ),
      GoRoute(
        path: '/plants/add',
        pageBuilder: (_, state) {
          final q = state.uri.queryParameters;
          return _slideUp(
            AddPlantScreen(
              key: ValueKey(
                  '${q['lat'] ?? ''}_${q['lng'] ?? ''}_${q['campaign_id'] ?? ''}'),
              initialLat: double.tryParse(q['lat'] ?? ''),
              initialLng: double.tryParse(q['lng'] ?? ''),
              campaignId: int.tryParse(q['campaign_id'] ?? ''),
              campaignTitle: q['campaign_title'],
            ),
          );
        },
      ),
      StatefulShellRoute.indexedStack(
        builder: (_, state, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          // 0: الرئيسية + الحملات + الأبطال + نباتاتي
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (_, _) => const HomeScreen(),
              ),
              GoRoute(
                path: '/campaigns',
                builder: (_, _) => const CampaignsScreen(),
              ),
              GoRoute(
                path: '/campaigns/:slug',
                pageBuilder: (_, state) => _slide(
                  CampaignDetailScreen(slug: state.pathParameters['slug']!),
                ),
              ),
              GoRoute(
                path: '/heroes',
                builder: (_, _) => const HeroesScreen(),
              ),
              // نباتاتي (من الرئيسية) + تفاصيل النبتة
              GoRoute(
                path: '/my-plants',
                builder: (_, _) => const MyPlantsScreen(),
              ),
              GoRoute(
                path: '/plants/:id',
                pageBuilder: (_, state) => _slide(
                  PlantDetailScreen(
                    id: int.parse(state.pathParameters['id']!),
                  ),
                ),
              ),
            ],
          ),
          // 1: المدونة
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/blog',
                builder: (_, _) => const BlogScreen(),
              ),
              GoRoute(
                path: '/blog/:id',
                pageBuilder: (_, state) => _slide(
                  PostDetailScreen(
                    id: int.parse(state.pathParameters['id']!),
                    initial: state.extra is Post ? state.extra as Post : null,
                  ),
                ),
              ),
            ],
          ),
          // 2: الخريطة
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/map',
                builder: (_, state) {
                  final q = state.uri.queryParameters;
                  return MapScreen(
                    campaignId: int.tryParse(q['campaign_id'] ?? ''),
                    campaignTitle: q['campaign_title'],
                  );
                },
              ),
            ],
          ),
          // 3: حسابي
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                builder: (_, _) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

CustomTransitionPage<void> _fade(Widget child) => CustomTransitionPage(
      child: child,
      transitionDuration: const Duration(milliseconds: 240),
      transitionsBuilder: (_, anim, _, child) =>
          FadeTransition(opacity: anim, child: child),
    );

CustomTransitionPage<void> _slide(Widget child) => CustomTransitionPage(
      child: child,
      transitionDuration: const Duration(milliseconds: 240),
      transitionsBuilder: (_, anim, _, child) {
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
        return SlideTransition(
          position: Tween(begin: const Offset(-0.2, 0), end: Offset.zero)
              .animate(curved),
          child: FadeTransition(opacity: curved, child: child),
        );
      },
    );

CustomTransitionPage<void> _slideUp(Widget child) => CustomTransitionPage(
      child: child,
      transitionDuration: const Duration(milliseconds: 250),
      transitionsBuilder: (_, anim, _, child) {
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
        return SlideTransition(
          position: Tween(begin: const Offset(0, 0.08), end: Offset.zero)
              .animate(curved),
          child: FadeTransition(opacity: curved, child: child),
        );
      },
    );
