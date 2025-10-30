// lib/services/push_service.dart
import 'dart:io' show Platform;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Top-level background handler (must be a global function)
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Keep light: analytics/logging only. Heavy work can be scheduled.
  debugPrint('🔕 [BG] push: ${message.messageId} data=${message.data}');
}

class PushService {
  PushService._();
  static final PushService i = PushService._();

  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    final fm = FirebaseMessaging.instance;

    // 1) iOS permission prompt & foreground presentation (visible banners in-app)
    if (Platform.isIOS) {
      final settings = await fm.requestPermission(alert: true, badge: true, sound: true);
      debugPrint('🔔 notif auth status: ${settings.authorizationStatus}');
      await fm.setForegroundNotificationPresentationOptions(
        alert: true, badge: true, sound: true,
      );
    }

    // 2) Background handler
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

    // 3) Foreground & tap-open handlers
    FirebaseMessaging.onMessage.listen((msg) {
      debugPrint('📩 [FG] push received: ${msg.messageId} '
          'title=${msg.notification?.title} body=${msg.notification?.body} data=${msg.data}');
      // NOTE: With the foreground presentation options above, iOS will show the banner automatically
      // if the payload contains a `notification` block. No local-notifications plugin required.
    });

    FirebaseMessaging.onMessageOpenedApp.listen((msg) {
      debugPrint('🚪 push tapped (opened app): data=${msg.data}');
      // Optional deep links based on msg.data:
      // final route = msg.data['route'];
      // if (route != null) Navigator.of(navigatorKey.currentContext!).pushNamed(route);
    });

    // 4) Token fetch + refresh
    final token = await fm.getToken();
    debugPrint('🔑 FCM token: $token');
    fm.onTokenRefresh.listen((t) => debugPrint('🔁 FCM token refresh: $t'));

    // 5) (Nice-to-have) Save token under the user for server sends later
    await _saveToken(token);
  }

  Future<void> _saveToken(String? token) async {
    if (token == null || token.isEmpty) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final doc = FirebaseFirestore.instance.doc('users/$uid');
    await doc.set({
      'fcmTokens': {
        token: {
          'platform': Platform.isIOS ? 'ios' : (Platform.isAndroid ? 'android' : 'other'),
          'updatedAt': FieldValue.serverTimestamp(),
        }
      }
    }, SetOptions(merge: true));
  }
}
