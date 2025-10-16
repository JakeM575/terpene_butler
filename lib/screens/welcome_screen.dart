// lib/screens/welcome_screen.dart

import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

// NOTE: We navigate by named routes only.
// Make sure these are registered in main.dart:
// '/login', '/onboarding_flavor_intro', '/bottom_nav', '/favorites'

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  List<Map<String, dynamic>> recentlyViewed = [];
  bool _navigating = false; // prevents double taps while routing

  @override
  void initState() {
    super.initState();
    _loadRecentlyViewed();
  }

  Future<void> _loadRecentlyViewed() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('recently_viewed_strains');
      if (raw == null) return;

      final decoded = json.decode(raw);
      if (!mounted) return;

      if (decoded is List) {
        setState(() {
          recentlyViewed = decoded
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        });
      }
    } catch (_) {
      // ignore malformed local JSON
    }
  }

  Future<void> _navigateNext() async {
    if (_navigating) return;
    setState(() => _navigating = true);

    try {
      HapticFeedback.lightImpact();

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('has_seen_welcome', true);

      final onboardingComplete = prefs.getBool('onboarding_complete') ?? false;
      final user = FirebaseAuth.instance.currentUser;

      if (!mounted) return;

      // 1) Not logged in -> Login
      if (user == null) {
        await Navigator.pushNamed(context, '/login');
        return;
      }

      // 2) Logged in but onboarding not complete -> AI flavor intro
      //    (Do NOT send to Explore; Explore happens once after Flavor Selection)
      if (!onboardingComplete) {
        await Navigator.pushNamed(context, '/onboarding_flavor_intro');
        return;
      }

      // 3) Fully ready -> Bottom nav home
      Navigator.pushReplacementNamed(context, '/bottom_nav');
    } finally {
      if (mounted) setState(() => _navigating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.favorite_border, color: Color(0xFFC5A253)),
            onPressed: () => Navigator.pushNamed(context, '/favorites'),
            tooltip: 'Favorites',
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/images/monogram_leaf_only_dark.png'),
            fit: BoxFit.cover,
            opacity: 0.35,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 26.0),
              child: Column(
                children: [
                  const Spacer(),
                  Image.asset(
                    'assets/images/terpene_butler_logo.png',
                    height: 260,
                  ),
                  const SizedBox(height: 20),
                  RichText(
                    textAlign: TextAlign.center,
                    text: const TextSpan(
                      children: [
                        TextSpan(
                          text: 'THE TERPENE BUTLER',
                          style: TextStyle(
                            fontFamily: 'PlayfairDisplay',
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFFC5A253),
                            letterSpacing: 1.2,
                          ),
                        ),
                        WidgetSpan(
                          alignment: PlaceholderAlignment.top,
                          child: Padding(
                            padding: EdgeInsets.only(left: 4, top: 2),
                            child: Text(
                              '™',
                              style: TextStyle(
                                fontSize: 12,
                                color: Color(0xFFC5A253),
                                fontFamily: 'PlayfairDisplay',
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Luxury Cannabis, Personally Selected',
                    style: TextStyle(
                      fontFamily: 'PlayfairDisplay-Italic',
                      fontSize: 16,
                      color: Colors.grey,
                      fontStyle: FontStyle.italic,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const Spacer(),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _navigateNext,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFC5A253),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 32,
                          vertical: 14,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(30),
                        ),
                      ),
                      child: const Text(
                        'Experience Cannabis',
                        style: TextStyle(
                          fontFamily: 'PlayfairDisplay',
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 80),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
