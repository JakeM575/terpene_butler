// lib/main.dart
import 'dart:async' show unawaited, runZonedGuarded;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Firebase
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_app_check/firebase_app_check.dart';

import 'firebase_options.dart';

// Notifications + Timezones
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:flutter_native_timezone_updated_gradle/flutter_native_timezone.dart';
// Services
import 'services/analytics.dart';
import 'services/auth_service.dart';
import 'services/push_service.dart';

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
import 'screens/terpene_catalog_screen.dart';
import 'screens/terpene_detail_screen.dart';
import 'screens/terpene_profile_screen.dart';
import 'screens/rated_strains_screen.dart';
import 'screens/notes_list_screen.dart';
import 'screens/collector_catalog_screen.dart';
import 'screens/my_collection_screen.dart';

final RouteObserver<PageRoute> routeObserver = RouteObserver<PageRoute>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // ────────────────────────────────────────────────────────────────────────────
  // Firebase core + App Check + Crashlytics setup
  // ────────────────────────────────────────────────────────────────────────────
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }

    // Pin Cloud Functions to us-west4
    FirebaseFunctions.instanceFor(app: Firebase.app(), region: 'us-west4');

    // App Check (App Attest)
  //  await FirebaseAppCheck.instance.activate(
    //  appleProvider: AppleProvider.appAttest,
      // During beta, AppleProvider.deviceCheck is acceptable fallback.
 //   );
  } on FirebaseException catch (e) {
    if (e.code != 'duplicate-app') rethrow;
  }

  // Crashlytics global error hooks
  FlutterError.onError = (details) {
    FirebaseCrashlytics.instance.recordFlutterFatalError(details);
  };
  WidgetsBinding.instance.platformDispatcher.onError = (error, stack) {
    FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    return true;
  };

  // ────────────────────────────────────────────────────────────────────────────
  // Timezone + Notification initialization
  // ────────────────────────────────────────────────────────────────────────────
  await _initTimezoneAndNotifications();

  // ────────────────────────────────────────────────────────────────────────────
  // Launch guarded app
  // ────────────────────────────────────────────────────────────────────────────
  runZonedGuarded(() {
    runApp(const TerpeneButlerApp());
  }, (error, stack) {
    FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
  });

  // ────────────────────────────────────────────────────────────────────────────
  // Non-blocking post-frame bootstrap
  // ────────────────────────────────────────────────────────────────────────────
  WidgetsBinding.instance.addPostFrameCallback((_) {
    _bootstrapInBackground();
  });
}

// ──────────────────────────────────────────────────────────────────────────────
// Bootstrap tasks that can run after first frame
// ──────────────────────────────────────────────────────────────────────────────
Future<void> _bootstrapInBackground() async {
  try {
    final auth = FirebaseAuth.instance;
    if (auth.currentUser == null) {
      unawaited(auth.signInAnonymously());
    }

    // Google Sign-In bootstrap (non-blocking)
    unawaited(AuthService().initGoogleSignIn(
      iosClientId: null,
      serverClientId:
          '612686844585-cpqbmiqb4em1lfmo0hf3hoak9r6vk8qc.apps.googleusercontent.com',
    ));

    // Analytics + app_open
    unawaited(FirebaseAnalytics.instance.setAnalyticsCollectionEnabled(true));
    unawaited(Analytics.i.appOpen(platform: 'ios'));

    // Push notifications (can be slow)
    unawaited(PushService.i.init());
  } catch (e, st) {
    try {
      await FirebaseCrashlytics.instance.recordError(e, st);
    } catch (_) {}
  }
}

// ──────────────────────────────────────────────────────────────────────────────
// Timezone + Local Notification setup
// ──────────────────────────────────────────────────────────────────────────────
Future<void> _initTimezoneAndNotifications() async {
  try {
    // 1️⃣ Initialize tz database
    tz.initializeTimeZones();

    // 2️⃣ Detect device timezone (e.g., America/Los_Angeles)
    final String localTz = await FlutterNativeTimezone.getLocalTimezone();
    tz.setLocalLocation(tz.getLocation(localTz));
    debugPrint('🕰️ Local timezone set to $localTz');

    // 3️⃣ Configure notifications
    final plugin = FlutterLocalNotificationsPlugin();
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosInit = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    const settings = InitializationSettings(android: androidInit, iOS: iosInit);
    await plugin.initialize(settings);

    // 4️⃣ Runtime permission for Android 13+
    await plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();

    debugPrint('🔔 Notifications initialized successfully');
  } catch (e, st) {
    debugPrint('⚠️ Notification/Timezone init failed: $e');
    unawaited(FirebaseCrashlytics.instance.recordError(e, st));
  }
}

// ──────────────────────────────────────────────────────────────────────────────
// Core App Widget
// ──────────────────────────────────────────────────────────────────────────────
class TerpeneButlerApp extends StatelessWidget {
  const TerpeneButlerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'The Terpene Butler\u2122',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        scaffoldBackgroundColor: Colors.black,
        fontFamily: 'PlayfairDisplay',
        textTheme: Theme.of(context).textTheme.apply(
              bodyColor: Colors.white,
              displayColor: Colors.white,
            ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
      ),
      navigatorObservers: [routeObserver],
      routes: {
        '/welcome': (context) => const WelcomeScreen(),
        '/login': (context) => const LoginScreen(),
        '/bottom_nav': (context) => const BottomNavScreen(),
        '/terpene_profile': (context) => const TerpeneProfileScreen(),
        '/onboarding_goal': (context) => const OnboardingGoalScreen(),
        '/onboarding_flavor_intro': (context) =>
            const OnboardingFlavorIntroScreen(),
        '/flavor_selection': (context) => const FlavorSelectionScreen(),
        '/explore_effects': (context) => const ExploreEffectsScreen(),
        '/rated_strains': (context) => const RatedStrainsScreen(),
        '/notes_list': (context) => const NotesListScreen(),
        '/favorites': (context) => const FavoritesScreen(),
        '/profile': (context) => const ProfileScreen(),
        '/recently_viewed': (context) => const RecentlyViewedScreen(),
        '/terpene_catalog': (context) => TerpeneCatalogScreen(),
        '/cards/catalog': (context) => const CollectorCatalogScreen(),
        '/cards/mine': (context) => const MyCollectionScreen(),
      },
      onGenerateRoute: (settings) {
        switch (settings.name) {
          case '/strain_detail':
            final args =
                settings.arguments as Map<String, dynamic>? ?? const {};
            return MaterialPageRoute(
              builder: (_) => StrainDetailScreen(strain: args),
              settings: settings,
            );
          case '/nearby_dispensaries':
            final name = (settings.arguments as String?) ?? '';
            return MaterialPageRoute(
              builder: (_) => NearbyDispensariesScreen(strainName: name),
              settings: settings,
            );
          case '/terpene_detail':
            return MaterialPageRoute(
              builder: (_) => const TerpeneDetailScreen(),
              settings: settings,
            );
          case '/strain_results':
            final args = settings.arguments as Map<String, dynamic>?;
            final selected =
                (args?['selectedTerpenes'] as List?)?.cast<String>() ??
                    const <String>[];
            return MaterialPageRoute(
              builder: (_) => StrainResultsScreen(selectedTerpenes: selected),
              settings: settings,
            );
          case '/concierge_overlay':
            final effect = (settings.arguments as String?) ?? '';
            return MaterialPageRoute(
              builder: (_) => ConciergeAiOverlayScreen(effect: effect),
              settings: settings,
            );
          case '/concierge_recommendation':
            final effect = (settings.arguments as String?) ?? '';
            return MaterialPageRoute(
              builder: (_) => ConciergeRecommendationScreen(effect: effect),
              settings: settings,
            );
        }
        return null;
      },
      home: const _StartupGate(),
    );
  }
}

// ──────────────────────────────────────────────────────────────────────────────
// Smart-skip startup gate
// ──────────────────────────────────────────────────────────────────────────────
class _StartupGate extends StatefulWidget {
  const _StartupGate();
  @override
  State<_StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<_StartupGate> {
  @override
  void initState() {
    super.initState();
    _decide();
  }

  Future<void> _decide() async {
    final prefs = await SharedPreferences.getInstance();
    final effectsList =
        prefs.getStringList('selected_effects') ?? const <String>[];
    final legacyEffect = (prefs.getString('selected_effect') ?? '').trim();
    final terps = prefs.getStringList('selected_terpenes') ?? const <String>[];

    final hasEffects = effectsList.isNotEmpty || legacyEffect.isNotEmpty;
    final hasTerps = terps.isNotEmpty;

    if (hasEffects || hasTerps) {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const BottomNavScreen()),
      );
      return;
    }

    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const WelcomeScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: CircularProgressIndicator(color: Color(0xFFC5A253)),
      ),
    );
  }
}

