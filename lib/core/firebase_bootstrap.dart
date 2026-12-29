import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_auth_platform_interface/firebase_auth_platform_interface.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

const firebaseProjectId = String.fromEnvironment(
  'FIREBASE_PROJECT_ID',
  defaultValue: 'demo-reel-studio',
);

const useFirebaseEmulator = bool.fromEnvironment(
  'USE_EMULATOR',
  defaultValue: true,
);

const emulatorHostOverride = String.fromEnvironment('EMULATOR_HOST');

const firebaseApiKey = String.fromEnvironment('FIREBASE_API_KEY');
const firebaseAppId = String.fromEnvironment('FIREBASE_APP_ID');
const firebaseMessagingSenderId = String.fromEnvironment(
  'FIREBASE_MESSAGING_SENDER_ID',
);
const firebaseStorageBucket = String.fromEnvironment('FIREBASE_STORAGE_BUCKET');
const firebaseAuthDomain = String.fromEnvironment('FIREBASE_AUTH_DOMAIN');

String emulatorHost() {
  if (emulatorHostOverride.isNotEmpty) return emulatorHostOverride;
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    return '10.0.2.2';
  }
  return '127.0.0.1';
}

FirebaseOptions demoFirebaseOptions() {
  final platform = defaultTargetPlatform == TargetPlatform.android
      ? 'android'
      : (defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'web');
  return FirebaseOptions(
    apiKey: 'ADemoProjectApiKey000000000000000000000',
    appId: '1:1:$platform:1',
    messagingSenderId: '1',
    projectId: firebaseProjectId,
    authDomain: '$firebaseProjectId.firebaseapp.com',
    storageBucket: '$firebaseProjectId.appspot.com',
  );
}

FirebaseOptions productionFirebaseOptions() {
  if (firebaseApiKey.isEmpty ||
      firebaseAppId.isEmpty ||
      firebaseMessagingSenderId.isEmpty) {
    throw StateError(
      'Production Firebase needs FIREBASE_API_KEY, FIREBASE_APP_ID, and '
      'FIREBASE_MESSAGING_SENDER_ID dart-defines, or run with USE_EMULATOR=true.',
    );
  }
  return FirebaseOptions(
    apiKey: firebaseApiKey,
    appId: firebaseAppId,
    messagingSenderId: firebaseMessagingSenderId,
    projectId: firebaseProjectId,
    authDomain: firebaseAuthDomain.isEmpty
        ? '$firebaseProjectId.firebaseapp.com'
        : firebaseAuthDomain,
    storageBucket: firebaseStorageBucket.isEmpty
        ? '$firebaseProjectId.appspot.com'
        : firebaseStorageBucket,
  );
}

bool _emulatorsConnected = false;

Future<void> bootstrapFirebase() async {
  if (useFirebaseEmulator) {
    // Reconnect Auth to the emulator before a persisted user is restored.
    FirebaseAuthPlatform.persistWebEmulatorOrigin = true;
  }
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: useFirebaseEmulator
          ? demoFirebaseOptions()
          : productionFirebaseOptions(),
    );
  }
  if (!useFirebaseEmulator || _emulatorsConnected) return;
  final host = emulatorHost();
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: false,
    sslEnabled: false,
  );
  await FirebaseAuth.instance.useAuthEmulator(host, 9099);
  FirebaseFirestore.instance.useFirestoreEmulator(host, 8081);
  await FirebaseStorage.instance.useStorageEmulator(host, 9199);
  _emulatorsConnected = true;
}
