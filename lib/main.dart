// lib/main.dart
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';

import 'firebase_options.dart';
import 'services/analytics.dart';

// Screens
import 'screens/login_screen.dart';
import 'screens/welcome_screen.dart';
import 'screens/bottom_nav_screen.dart';
import 'screens/onboarding_goal_screen.dart';
import 'screens/onboarding_flavor_intro_screen.dart';
import 'screens/strain_results_screen.dart';
import 'screens/strain_detail_screen.dart';
import 'screens/favorites_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/nearby_dispensaries_screen.dart';
import 'screens/concierge_recommendation_screen.dart';
import 'screens/concierge_ai_overlay_screen.dart';
import 'screens/flavor_selection_screen.dart';
import 'screens/explore_effects_screen.dart';
import 'screens/recently_viewed_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Idempotent Firebase init
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      debugPrint('🔥 Firebase initialized (fresh).');
    } else {
      debugPrint(
          '🔥 Firebase already initialized (${Firebase.apps.first.name}).');
    }
  } on FirebaseException catch (e) {
    if (e.code != 'duplicate-app') rethrow; // ignore legit duplicate
    debugPrint('🔥 Firebase already initialized (caught duplicate-app).');
  }

  // Crashlytics hooks
  FlutterError.onError = (details) {
    FirebaseCrashlytics.instance.recordFlutterFatalError(details);
  };
  WidgetsBinding.instance.platformDispatcher.onError = (error, stack) {
    FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    return true;
  };

  // If you still see weirdness, temporarily comment this next line to rule out any eager work.
  Analytics.i.appOpen(platform: 'flutter');

  runApp(const TerpeneButlerApp());
}

class TerpeneButlerApp extends StatelessWidget {
  const TerpeneButlerApp({super.key});

  Future<Widget> _determineStartScreen() async {
    final user = FirebaseAuth.instance.currentUser;
    final prefs = await SharedPreferences.getInstance();
    final onboardingComplete = prefs.getBool('onboarding_complete') ?? false;

    if (user == null) return const LoginScreen();
    if (!onboardingComplete) return const OnboardingGoalScreen();
    return const BottomNavScreen();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'The Terpene Butler\u2122',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        scaffoldBackgroundColor: Colors.black,
        fontFamily: 'PlayfairDisplay',
        textTheme: GoogleFonts.playfairDisplayTextTheme(
          Theme.of(context).textTheme.apply(
                bodyColor: Colors.white,
                displayColor: Colors.white,
              ),
        ),
      ),
      // ✅ Keep only screens that need NO arguments here
      routes: {
        'welcome': (context) => const WelcomeScreen(),
        'login': (context) => const LoginScreen(),
        'bottom_nav': (context) => const BottomNavScreen(),
        'onboarding_goal': (context) => const OnboardingGoalScreen(),
        'onboarding_flavor_intro': (context) =>
            const OnboardingFlavorIntroScreen(),
        'flavor_selection': (context) => const FlavorSelectionScreen(),
        'explore_effects': (context) => const ExploreEffectsScreen(),
        'favorites': (context) => const FavoritesScreen(),
        'profile': (context) => const ProfileScreen(),
        'recently_viewed': (context) => const RecentlyViewedScreen(),
      },
      // ✅ Any screen that requires `arguments` is handled here
      onGenerateRoute: (settings) {
        switch (settings.name) {
          case 'strain_detail':
            {
              final args = settings.arguments as Map<String, dynamic>?;
              return MaterialPageRoute(
                builder: (_) => StrainDetailScreen(strain: args ?? const {}),
              );
            }
          case 'nearby_dispensaries':
            {
              final name = (settings.arguments as String?) ?? '';
              return MaterialPageRoute(
                builder: (_) => NearbyDispensariesScreen(strainName: name),
              );
            }
          case 'strain_results':
            {
              final args = settings.arguments as Map<String,
                  dynamic>?; // { selectedTerpenes: List<String> }
              final selected =
                  (args?['selectedTerpenes'] as List?)?.cast<String>() ??
                      const <String>[];
              return MaterialPageRoute(
                builder: (_) => StrainResultsScreen(selectedTerpenes: selected),
              );
            }
          case 'concierge_overlay':
            {
              final effect = (settings.arguments as String?) ?? '';
              return MaterialPageRoute(
                builder: (_) => ConciergeAiOverlayScreen(effect: effect),
              );
            }
          case 'concierge_recommendation':
            {
              final effect = (settings.arguments as String?) ?? '';
              return MaterialPageRoute(
                builder: (_) => ConciergeRecommendationScreen(effect: effect),
              );
            }
        }
        return null;
      },
      home: FutureBuilder<Widget>(
        future: _determineStartScreen(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.done) {
            return snap.data ?? const LoginScreen();
          }
          if (snap.hasError) {
            return const Scaffold(
              body: Center(child: Text('🔥 App failed to start.')),
            );
          }
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(color: Color(0xFFC5A253)),
            ),
          );
        },
      ),
    );
  }
}
