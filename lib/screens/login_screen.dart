// lib/screens/login_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/push_service.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final AuthService _authService = AuthService();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isLogin = true;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    debugPrint('📲 LoginScreen initState');
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  // ---- Helpers --------------------------------------------------------------

  /// Clears unscoped local cache so a different account doesn't "bleed" through.
  Future<void> _clearLocalCache() async {
    final prefs = await SharedPreferences.getInstance();
    final toRemove = <String>[
      'selected_effect', // legacy single
      'selected_effects', // ✅ add: new multi-select list
      'selected_flavors',
      'selected_terpenes',
      'favorites',
      'strain_ratings',
      'recently_viewed_strains',
      'onboarding_complete',
    ];
    for (final k in toRemove) {
      await prefs.remove(k);
    }
    // Private notes (note_<sid>)
    final keys = prefs.getKeys().where((k) => k.startsWith('note_')).toList();
    for (final k in keys) {
      await prefs.remove(k);
    }
  }

  /// Ensure user doc exists; then push local -> cloud -> pull cloud -> local.
  Future<void> _postAuthSync({
    required String? uid,
    required String? email,
    required String? displayName,
  }) async {
    await FirestoreService.instance.ensureUserDoc(
      uid: uid,
      email: email,
      displayName: displayName,
    );
    await FirestoreService.instance.pushLocalToCloud(uid: uid);
    await FirestoreService.instance.pullCloudToLocal(uid: uid);
  }

  /// Route based on onboarding/welcome flags.
  Future<void> _navigateAfterAuth() async {
    final prefs = await SharedPreferences.getInstance();

    final hasSeenWelcome = prefs.getBool('has_seen_welcome') ?? false;
    final onboardingComplete = prefs.getBool('onboarding_complete') ?? false;

    if (!mounted) return;

    if (!hasSeenWelcome) {
      Navigator.pushReplacementNamed(context, '/welcome');
      return;
    }

    if (!onboardingComplete) {
      // ✅ go to AI flavor intro (not goal screen)
      Navigator.pushReplacementNamed(context, '/onboarding_flavor_intro');
    } else {
      Navigator.pushReplacementNamed(context, '/bottom_nav');
    }
  }

  // ---- Email/Password -------------------------------------------------------

  Future<void> _handleAuth() async {
    HapticFeedback.selectionClick();
    debugPrint('🔐 Auth button: ${_isLogin ? 'Login' : 'Register'}');

    setState(() => _isLoading = true);
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();

    try {
      UserCredential? cred;
      if (_isLogin) {
        cred = await _authService.loginWithEmail(email, password);
      } else {
        cred = await _authService.registerWithEmail(email, password);
      }

      final user = cred?.user; // null-safe
      if (user == null) {
        throw Exception('Authentication failed — no user returned.');
      }

      await PushService.i.init();

      // Account bleed prevention
      final prefs = await SharedPreferences.getInstance();
      final lastUid = prefs.getString('last_uid');
      if (lastUid != null && lastUid != user.uid) {
        await _clearLocalCache();
        await prefs.setBool('onboarding_complete', false);
        await prefs.setBool(
            'has_seen_welcome', false); // ✅ ensure welcome shows for new UID
      }
      await prefs.setString('last_uid', user.uid);

      // Sync profile (timestamp-safe in FirestoreService)
      try {
        await _postAuthSync(
          uid: user.uid,
          email: user.email,
          displayName: user.displayName,
        );
      } catch (e) {
        debugPrint('⚠️ Post-auth sync failed: $e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Connected. Syncing profile…')),
          );
        }
      }

      await _navigateAfterAuth();
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '');
      debugPrint('❌ Auth failed: $msg');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), backgroundColor: Colors.redAccent),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ---- Google Sign-In -------------------------------------------------------

  Future<void> _handleGoogleSignIn() async {
    setState(() => _isLoading = true);
    try {
      final UserCredential? userCredential =
          await _authService.signInWithGoogle();
      final User? user = userCredential?.user;

      if (user == null) {
        throw Exception('Google Sign-In failed — no user returned.');
      }

      await PushService.i.init();

      // Account bleed prevention
      final prefs = await SharedPreferences.getInstance();
      final lastUid = prefs.getString('last_uid');
      if (lastUid == null || lastUid != user.uid) {
        await _clearLocalCache();
        await prefs.setBool('onboarding_complete', false);
        await prefs.setBool(
            'has_seen_welcome', false); // ✅ ensure welcome shows for new UID
      }
      await prefs.setString('last_uid', user.uid);

      // Sync profile
      try {
        await _postAuthSync(
          uid: user.uid,
          email: user.email,
          displayName: user.displayName,
        );
      } catch (e) {
        debugPrint('⚠️ Post-auth sync (Google) failed: $e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Connected. Syncing profile…')),
          );
        }
      }

      await _navigateAfterAuth();
    } catch (e) {
      debugPrint('❌ Google Sign-In error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Google Sign-In failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ---- UI -------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    debugPrint('🧱 LoginScreen build()');
    return Scaffold(
      backgroundColor: Colors.black,
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: SingleChildScrollView(
            child: Column(
              children: [
                RichText(
                  textAlign: TextAlign.center,
                  text: const TextSpan(
                    style: TextStyle(
                      fontFamily: 'PlayfairDisplay',
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFC5A253),
                    ),
                    children: [
                      TextSpan(text: 'The Terpene Butler'),
                      WidgetSpan(
                        alignment: PlaceholderAlignment.top,
                        child: Padding(
                          padding: EdgeInsets.only(left: 2),
                          child: Text('™', textScaleFactor: 0.6),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 32),

                // Email
                TextField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Email',
                    labelStyle: TextStyle(color: Colors.white70),
                    enabledBorder: UnderlineInputBorder(
                      borderSide: BorderSide(color: Colors.white38),
                    ),
                    focusedBorder: UnderlineInputBorder(
                      borderSide: BorderSide(color: Color(0xFFC5A253)),
                    ),
                  ),
                  style: const TextStyle(color: Colors.white),
                ),

                const SizedBox(height: 16),

                // Password
                TextField(
                  controller: _passwordController,
                  obscureText: true,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Password',
                    labelStyle: TextStyle(color: Colors.white70),
                    enabledBorder: UnderlineInputBorder(
                      borderSide: BorderSide(color: Colors.white38),
                    ),
                    focusedBorder: UnderlineInputBorder(
                      borderSide: BorderSide(color: Color(0xFFC5A253)),
                    ),
                  ),
                  style: const TextStyle(color: Colors.white),
                ),

                const SizedBox(height: 28),

                // Login/Register button
                ElevatedButton(
                  onPressed: _isLoading ? null : _handleAuth,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFC5A253),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 32,
                      vertical: 14,
                    ),
                  ),
                  child: Text(
                    _isLogin ? 'Log In' : 'Register',
                    style: const TextStyle(color: Colors.black),
                  ),
                ),

                const SizedBox(height: 12),

                // Toggle mode
                TextButton(
                  onPressed: _isLoading
                      ? null
                      : () {
                          HapticFeedback.selectionClick();
                          setState(() => _isLogin = !_isLogin);
                        },
                  child: Text(
                    _isLogin
                        ? "Don't have an account? Register"
                        : "Already have an account? Log in",
                    style: const TextStyle(color: Colors.white54),
                  ),
                ),

                const SizedBox(height: 20),
                const Text("or", style: TextStyle(color: Colors.white54)),
                const SizedBox(height: 10),

                // Google Sign-In
                ElevatedButton.icon(
                  onPressed: _isLoading ? null : _handleGoogleSignIn,
                  icon: const Icon(Icons.login),
                  label: const Text('Sign in with Google'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 14,
                    ),
                  ),
                ),

                if (_isLoading)
                  const Padding(
                    padding: EdgeInsets.only(top: 20),
                    child: CircularProgressIndicator(
                      color: Color(0xFFC5A253),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
