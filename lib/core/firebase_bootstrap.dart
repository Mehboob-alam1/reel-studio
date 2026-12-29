import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_auth_platform_interface/firebase_auth_platform_interface.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

import '../firebase_options.dart';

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
    return DefaultFirebaseOptions.currentPlatform;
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
        ? '$firebaseProjectId.firebasestorage.app'
        : firebaseStorageBucket,
  );
}

bool _emulatorsConnected = false;

Future<void> _initializeFirebase(FirebaseOptions options) async {
  if (Firebase.apps.isNotEmpty) {
    final current = Firebase.app();
    if (current.options.projectId == options.projectId &&
        current.options.appId == options.appId) {
      return;
    }
    await current.delete();
  }
  try {
    await Firebase.initializeApp(options: options);
  } on FirebaseException catch (error) {
    if (error.code != 'duplicate-app') rethrow;
    // Android auto-inits the default app from google-services.json before Dart runs.
    final current = Firebase.app();
    if (current.options.projectId == options.projectId &&
        current.options.appId == options.appId) {
      return;
    }
    await current.delete();
    await Firebase.initializeApp(options: options);
  }
}

Future<void> bootstrapFirebase() async {
  if (useFirebaseEmulator) {
    // Reconnect Auth to the emulator before a persisted user is restored.
    FirebaseAuthPlatform.persistWebEmulatorOrigin = true;
  }
  await _initializeFirebase(
    useFirebaseEmulator ? demoFirebaseOptions() : productionFirebaseOptions(),
  );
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
