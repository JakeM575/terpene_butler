// lib/services/auth_service.dart
import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final GoogleSignIn _signIn = GoogleSignIn.instance; // v7 singleton

  /// Initialize Google Sign-In (v7 requires explicit init before use).
  Future<void> initGoogleSignIn({
    String? iosClientId,
    String? serverClientId,
    String? hostedDomain,
    String? nonce,
  }) async {
    await _signIn.initialize(
      clientId: iosClientId,
      serverClientId: serverClientId,
      hostedDomain: hostedDomain,
      nonce: nonce,
    );
  }

  // --- Current user + stream ---
  User? get currentUser => _auth.currentUser;
  Stream<User?> get user => _auth.authStateChanges();

  /// Google Sign-In (v7 flow)
  Future<UserCredential?> signInWithGoogle() async {
    // Try lightweight (silent) authentication first.
    GoogleSignInAccount? account =
        await _signIn.attemptLightweightAuthentication();

    // If not signed in, do interactive auth if supported.
    if (account == null) {
      if (_signIn.supportsAuthenticate()) {
        account = await _signIn.authenticate();
      } else {
        throw Exception('Interactive Google auth not supported on this platform.');
      }
    }

    final auth = account.authentication; // v7 exposes idToken
    if (auth.idToken == null) {
      throw Exception('Google Sign-In failed: missing idToken');
    }

    final cred = GoogleAuthProvider.credential(idToken: auth.idToken);
    return _auth.signInWithCredential(cred);
  }

  /// Sign out from Firebase and Google
  Future<void> signOut() async {
    await _auth.signOut();
    await _signIn.signOut();
  }

  /// Email / Password auth
  Future<UserCredential?> registerWithEmail(String email, String password) =>
      _auth.createUserWithEmailAndPassword(email: email, password: password);

  Future<UserCredential?> loginWithEmail(String email, String password) =>
      _auth.signInWithEmailAndPassword(email: email, password: password);

  /// Helper: current ID token
  Future<String?> getIdToken({bool forceRefresh = false}) async {
    return await _auth.currentUser?.getIdToken(forceRefresh);
  }
}
