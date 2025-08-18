// lib/services/auth_service.dart
import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;

  // Use the default GoogleSignIn constructor with scopes
  final GoogleSignIn _google = GoogleSignIn(
    scopes: <String>['email', 'profile'],
  );

  // --- Current user + stream ---
  User? get currentUser => _auth.currentUser;
  Stream<User?> get user => _auth.authStateChanges();

  /// --- Google Sign-In ---
  Future<UserCredential?> signInWithGoogle() async {
    try {
      final GoogleSignInAccount? googleUser = await _google.signIn();
      if (googleUser == null) {
        // user cancelled the picker
        throw Exception('canceled');
      }

      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;

      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      return await _auth.signInWithCredential(credential);
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'account-exists-with-different-credential':
          throw Exception('This email is already used by another sign-in method.');
        case 'invalid-credential':
          throw Exception('Your Google credential is invalid or expired. Please try again.');
        case 'operation-not-allowed':
          throw Exception('Google sign-in is disabled for this project.');
        case 'user-disabled':
          throw Exception('This account has been disabled.');
        default:
          rethrow;
      }
    } catch (e) {
      rethrow;
    }
  }

  /// --- Email / Password registration ---
  Future<UserCredential?> registerWithEmail(String email, String password) async {
    try {
      return await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'email-already-in-use':
          throw Exception('That email is already in use.');
        case 'invalid-email':
          throw Exception('Please enter a valid email address.');
        case 'weak-password':
          throw Exception('Please choose a stronger password.');
        default:
          rethrow;
      }
    }
  }

  /// --- Email / Password login ---
  Future<UserCredential?> loginWithEmail(String email, String password) async {
    try {
      return await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'invalid-email':
          throw Exception('Please enter a valid email address.');
        case 'user-disabled':
          throw Exception('This account has been disabled.');
        case 'user-not-found':
        case 'wrong-password':
          throw Exception('Incorrect email or password.');
        default:
          rethrow;
      }
    }
  }

  /// --- Sign out from Firebase and Google ---
  Future<void> signOut() async {
    final futures = <Future<void>>[];
    futures.add(_auth.signOut());

    try {
      // Newer versions don’t use `.isSignedIn()` → just attempt signOut
      await _google.signOut();
    } catch (_) {
      // ignore platform-specific quirks
    }

    await Future.wait(futures);
  }

  /// --- Helpers ---
  Future<String?> getIdToken({bool forceRefresh = false}) async {
    return await _auth.currentUser?.getIdToken(forceRefresh);
  }

  String? get currentUserId => _auth.currentUser?.uid;
}
