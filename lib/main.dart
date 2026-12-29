import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import 'app.dart';
import 'core/firebase_bootstrap.dart';

const sentryDsn = String.fromEnvironment('SENTRY_DSN');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (sentryDsn.isEmpty) {
    await bootstrapFirebase();
    runApp(const ProviderScope(child: ReelStudioApp()));
    return;
  }
  await SentryFlutter.init(
    (options) {
      options.dsn = sentryDsn;
      options.sendDefaultPii = false;
      options.tracesSampleRate = 0;
    },
    appRunner: () async {
      await bootstrapFirebase();
      runApp(const ProviderScope(child: ReelStudioApp()));
    },
  );
}
