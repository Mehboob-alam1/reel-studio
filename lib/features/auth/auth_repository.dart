import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../core/firebase_bootstrap.dart';

const _googleClientIdDefine = String.fromEnvironment('GOOGLE_CLIENT_ID');
const _googleServerClientIdDefine = String.fromEnvironment(
  'GOOGLE_SERVER_CLIENT_ID',
);

/// Web OAuth client created when Google sign-in was enabled on reel-studio-92d42.
const liveGoogleClientId =
    '845841250391-lv9s6mq244lelku5tflq6bso95ak5hfu.apps.googleusercontent.com';

String get googleClientId {
  if (_googleClientIdDefine.isNotEmpty) return _googleClientIdDefine;
  if (useFirebaseEmulator) return '';
  return liveGoogleClientId;
}

String get googleServerClientId {
  if (_googleServerClientIdDefine.isNotEmpty) return _googleServerClientIdDefine;
  if (useFirebaseEmulator) return '';
  return liveGoogleClientId;
}

class AuthRepository {
  AuthRepository({FirebaseAuth? auth}) : _authOverride = auth;

  final FirebaseAuth? _authOverride;
  bool _googleReady = false;

  bool get isReady => Firebase.apps.isNotEmpty;

  FirebaseAuth get _auth {
    final override = _authOverride;
    if (override != null) return override;
    if (!isReady) {
      throw StateError('Firebase is not initialized.');
    }
    return FirebaseAuth.instance;
  }

  Stream<User?> authState() {
    if (!isReady) return Stream<User?>.value(null);
    return _auth.authStateChanges();
  }

  User? get currentUser => isReady ? _auth.currentUser : null;

  Future<UserCredential> signInWithEmail(String email, String password) {
    return _auth.signInWithEmailAndPassword(email: email, password: password);
  }

  Future<UserCredential> register(String email, String password) {
    return _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
  }

  Future<void> sendPasswordReset(String email) {
    return _auth.sendPasswordResetEmail(email: email);
  }

  Future<void> signOut() async {
    if (!isReady) return;
    await _auth.signOut();
    if (_googleReady) {
      await GoogleSignIn.instance.signOut();
    }
  }

  Future<void> initializeGoogle() async {
    if (_googleReady) return;
    await GoogleSignIn.instance.initialize(
      clientId: googleClientId.isEmpty ? null : googleClientId,
      serverClientId:
          googleServerClientId.isEmpty ? null : googleServerClientId,
    );
    _googleReady = true;
  }

  bool get googleSupportsAuthenticate {
    return _googleReady && GoogleSignIn.instance.supportsAuthenticate();
  }

  Future<UserCredential> signInWithGoogle() async {
    await initializeGoogle();
    if (!GoogleSignIn.instance.supportsAuthenticate()) {
      throw StateError(
        'This platform needs the Google sign-in button instead of a custom button.',
      );
    }
    final account = await GoogleSignIn.instance.authenticate();
    return signInWithGoogleAccount(account);
  }

  Future<UserCredential> signInWithGoogleAccount(
    GoogleSignInAccount account,
  ) async {
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw StateError('Google did not return an ID token.');
    }
    return _auth.signInWithCredential(
      GoogleAuthProvider.credential(idToken: idToken),
    );
  }

  Future<UserCredential> signInWithApple() async {
    final apple = await SignInWithApple.getAppleIDCredential(
      scopes: [
        AppleIDAuthorizationScopes.email,
        AppleIDAuthorizationScopes.fullName,
      ],
    );
    final oauth = OAuthProvider('apple.com').credential(
      idToken: apple.identityToken,
      accessToken: apple.authorizationCode,
    );
    return _auth.signInWithCredential(oauth);
  }

  Future<void> deleteAccount() async {
    final user = _auth.currentUser;
    if (user == null) return;
    await user.delete();
  }
}
