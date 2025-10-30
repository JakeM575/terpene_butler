// lib/services/push_service.dart
import 'dart:io' show Platform;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Optional: if you keep a global navigatorKey, uncomment and wire deep links.
// import '../app/navigator_key.dart';

/// ─────────────────────────────────────────────────────────────────
/// Top-level background handler (MUST be a global function)
/// Make sure this file is imported by your main entrypoint so the
/// symbol is retained by the tree-shaker.
/// ─────────────────────────────────────────────────────────────────
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // The background isolate needs Firebase initialized or nothing runs.
  try {
    // If Firebase is already initialized, this is a cheap no-op.
    await Firebase.initializeApp();
  } catch (_) {
    // Ignore "already initialized" errors.
  }

  debugPrint('🔕 [BG] push: id=${message.messageId} '
      'title=${message.notification?.title} data=${message.data}');
  // Keep it light here; queue heavy work for foreground.
}

class PushService {
  PushService._();
  static final PushService i = PushService._();

  bool _initialized = false;
  Stream<User?>? _authSub;

  Future<void> init() async {
    if (_initialized) return;

    // Ensure Firebase is up in the main isolate.
    try {
      await Firebase.initializeApp();
    } catch (_) {}

    final fm = FirebaseMessaging.instance;

    // Enable auto-init so FCM registers without extra calls.
    await fm.setAutoInitEnabled(true);

    // iOS: request permissions + show banners while app is foregrounded.
    if (Platform.isIOS) {
      final settings = await fm.requestPermission(alert: true, badge: true, sound: true);
      debugPrint('🔔 notif auth status: ${settings.authorizationStatus}');
      await fm.setForegroundNotificationPresentationOptions(
        alert: true, badge: true, sound: true,
      );

      // Useful for debugging APNs issues.
      final apns = await fm.getAPNSToken();
      if (kDebugMode) debugPrint('📮 APNs token: ${apns ?? "(null)"}');
    } else {
      // ANDROID 13+ NOTE:
      // FirebaseMessaging doesn't request the runtime notification permission on Android.
      // If you target 33+, ask via flutter_local_notifications or permission_handler elsewhere.
      if (kDebugMode) {
        debugPrint('📱 Android: ensure you request POST_NOTIFICATIONS on API 33+.');
      }
    }

    // Background handler (must be set once, early).
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

    // Foreground message stream.
    FirebaseMessaging.onMessage.listen((msg) {
      debugPrint('📩 [FG] push: id=${msg.messageId} '
          'title=${msg.notification?.title} body=${msg.notification?.body} data=${msg.data}');
      // If you need a local banner on Android when notification payload is missing,
      // trigger flutter_local_notifications here.
    });

    // When user taps a notification and the app is brought to foreground.
    FirebaseMessaging.onMessageOpenedApp.listen((msg) {
      debugPrint('🚪 push tapped → data=${msg.data}');
      _handleDeepLink(msg.data);
    });

    // When app launches cold from a push tap.
    final initial = await fm.getInitialMessage();
    if (initial != null) {
      debugPrint('🧊 cold-start from push → data=${initial.data}');
      _handleDeepLink(initial.data);
    }

    // Fetch a token now and keep it fresh.
    final token = await fm.getToken();
    debugPrint('🔑 FCM token: $token');
    await _saveToken(token);

    fm.onTokenRefresh.listen((t) async {
      debugPrint('🔁 FCM token refresh: $t');
      await _saveToken(t);
    });

    // Re-save token when auth state changes (ensures token is under the right user doc).
    _authSub ??= FirebaseAuth.instance.authStateChanges()
      ..listen((_) async {
        final t = await fm.getToken();
        await _saveToken(t);
      });

    _initialized = true;
  }

  /// Persist the token under the current user (idempotent merge).
  Future<void> _saveToken(String? token) async {
    if (token == null || token.isEmpty) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      if (kDebugMode) debugPrint('⚠️ token present but no user; will save after login');
      return;
    }
    final doc = FirebaseFirestore.instance.doc('users/$uid');
    await doc.set({
      'fcmTokens': {
        token: {
          'platform': Platform.isIOS ? 'ios' : (Platform.isAndroid ? 'android' : 'other'),
          'updatedAt': FieldValue.serverTimestamp(),
        },
      },
    }, SetOptions(merge: true));
  }

  /// Central place to route deep links from push payloads.
  void _handleDeepLink(Map<String, dynamic> data) {
    final route = data['route']?.toString();
    if (route != null && route.isNotEmpty) {
      // final ctx = navigatorKey.currentContext;
      // if (ctx != null) Navigator.of(ctx).pushNamed(route, arguments: data);
      debugPrint('🧭 deep link route=$route args=$data');
    }
  }
}
