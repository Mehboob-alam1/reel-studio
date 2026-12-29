import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/config.dart';
import 'features/auth/auth_repository.dart';
import 'features/auth/sign_in_page.dart';
import 'features/billing/billing_page.dart';
import 'features/create/create_page.dart';
import 'features/editor/presentation/editor_page.dart';
import 'features/launch/landing_page.dart';
import 'features/launch/legal_page.dart';
import 'features/ops/ops_admin_page.dart';
import 'features/projects/dashboard_page.dart';
import 'features/templates/admin_page.dart';
import 'features/templates/gallery_page.dart';

final apiBaseProvider = Provider<String>((ref) => apiBase);

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository();
});

class GoRouterRefreshStream extends ChangeNotifier {
  GoRouterRefreshStream(Stream<dynamic> stream) {
    notifyListeners();
    _subscription = stream.listen((_) => notifyListeners());
  }

  late final StreamSubscription<dynamic> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final auth = ref.watch(authRepositoryProvider);
  final refresh = GoRouterRefreshStream(auth.authState());
  ref.onDispose(refresh.dispose);
  return GoRouter(
    initialLocation: '/',
    refreshListenable: refresh,
    redirect: (context, state) {
      final signedIn = auth.currentUser != null;
      final location = state.matchedLocation;
      final public = location == '/' ||
          location == '/sign-in' ||
          location == '/privacy' ||
          location == '/terms';
      if (!signedIn && !public) return '/';
      if (signedIn && location == '/sign-in') return '/';
      return null;
    },
    routes: [
      GoRoute(
        path: '/sign-in',
        builder: (context, state) => const SignInPage(),
      ),
      GoRoute(
        path: '/',
        builder: (context, state) => auth.currentUser == null
            ? const LandingPage()
            : const DashboardPage(),
      ),
      GoRoute(
        path: '/privacy',
        builder: (context, state) => const LegalPage(
          title: 'Privacy draft',
          body: privacyDraft,
        ),
      ),
      GoRoute(
        path: '/terms',
        builder: (context, state) => const LegalPage(
          title: 'Terms draft',
          body: termsDraft,
        ),
      ),
      GoRoute(
        path: '/admin',
        builder: (context, state) => const OpsAdminPage(),
      ),
      GoRoute(
        path: '/create',
        builder: (context, state) => CreatePage(
          templateId: state.uri.queryParameters['template'],
        ),
      ),
      GoRoute(
        path: '/templates',
        builder: (context, state) => const GalleryPage(),
      ),
      GoRoute(
        path: '/templates/admin',
        builder: (context, state) => const AdminTemplatesPage(),
      ),
      GoRoute(
        path: '/billing',
        builder: (context, state) => const BillingPage(),
      ),
      GoRoute(
        path: '/editor/:id',
        builder: (context, state) => EditorPage(
          projectId: state.pathParameters['id'],
        ),
      ),
    ],
  );
});

class ReelStudioApp extends ConsumerWidget {
  const ReelStudioApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'Reel Studio',
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF4B34D6),
        brightness: Brightness.dark,
      ),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
