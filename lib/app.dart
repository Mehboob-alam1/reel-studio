import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/config.dart';
import 'features/editor/presentation/editor_page.dart';

final apiBaseProvider = Provider<String>((ref) => apiBase);

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const EditorPage(),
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
