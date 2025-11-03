// lib/services/nudge_service.dart
//
// Daily Butler “nudge” notifications (cross-platform, Android/iOS).
// Compatible with flutter_local_notifications ^19.5.0.
//
// Highlights:
//  - Proper tz initialization + explicit local zone mapping
//  - Android channel creation (high importance)
//  - Runtime permission requests (Android 13+ & iOS)
//  - Uses required `androidScheduleMode` param (v19+)
//  - No deprecated/removed params (e.g., uiLocalNotificationDateInterpretation)

import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_native_timezone/flutter_native_timezone.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest_all.dart' as tzdata;

class NudgeService {
  NudgeService();

  static const _androidChannelId   = 'butler_daily_nudge';
  static const _androidChannelName = 'Butler Daily Nudge';
  static const _androidChannelDesc = 'Daily concierge reminder';
  static const _nudgeId = 1001;

  final FlutterLocalNotificationsPlugin _fln =
      FlutterLocalNotificationsPlugin();

  bool _inited = false;
  Future<void>? _initOnce;

  /// Call once at app startup (before scheduling).
  Future<void> init() async {
    if (_inited) return;
    _initOnce ??= _doInit();
    await _initOnce;
    _inited = true;
  }

  Future<void> _doInit() async {
    // --- 1) Timezone DB + set local zone explicitly ---
    tzdata.initializeTimeZones();
    try {
      final name = await FlutterNativeTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(name));
      if (kDebugMode) debugPrint('🕰️ Nudge tz set to $name');
    } catch (e) {
      if (kDebugMode) debugPrint('🕰️ Nudge tz fallback: $e');
    }

    // --- 2) Platform initialization ---
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');

    const iosInit = DarwinInitializationSettings(
      // Ask later via requestPermissions()
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    const settings = InitializationSettings(
      android: androidInit,
      iOS: iosInit,
    );

    await _fln.initialize(settings);

    // --- 3) Ensure Android channel exists w/ high importance ---
    if (Platform.isAndroid) {
      final impl = _fln.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await impl?.createNotificationChannel(const AndroidNotificationChannel(
        _androidChannelId,
        _androidChannelName,
        description: _androidChannelDesc,
        importance: Importance.high,
        enableVibration: true,
        playSound: true,
      ));
    }
  }

  /// Ask the user for notification permission (safe to call anytime).
  Future<bool> requestPermissions() async {
    bool granted = true;

    final a = await _fln
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();

    final i = await _fln
        .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>()
        ?.requestPermissions(alert: true, badge: true, sound: true);

    if (a == false || i == false) granted = false;
    return granted;
  }

  /// Compute the next local occurrence of [hour]:[minute].
  tz.TZDateTime _nextDaily(int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var t = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (t.isBefore(now)) t = t.add(const Duration(days: 1));
    return t;
  }

  /// Schedule a daily Butler nudge at [hour]:[minute] local time.
  Future<void> scheduleDailyNudge({
    required int hour,
    required int minute,
  }) async {
    await init();

    assert(hour >= 0 && hour <= 23);
    assert(minute >= 0 && minute <= 59);

    // Ask for permission up front; bail early if denied.
    final ok = await requestPermissions();
    if (!ok) {
      if (kDebugMode) debugPrint('🔕 Nudge not scheduled: permissions denied');
      return;
    }

    // Cancel any existing to avoid duplicates / stale schedules.
    await _fln.cancel(_nudgeId);

    // --- Details per platform ---
    const android = AndroidNotificationDetails(
      _androidChannelId,
      _androidChannelName,
      channelDescription: _androidChannelDesc,
      importance: Importance.high,
      priority: Priority.high,
      category: AndroidNotificationCategory.reminder,
    );

    const ios = DarwinNotificationDetails(
      // Time-sensitive boosts delivery priority on iOS 15+
      interruptionLevel: InterruptionLevel.timeSensitive,
      threadIdentifier: 'ttb.daily.nudge',
    );

    // --- v19 API: androidScheduleMode is REQUIRED ---
    await _fln.zonedSchedule(
      _nudgeId,
      'The Terpene Butler',
      'Ready for a fresh recommendation?',
      _nextDaily(hour, minute),
      const NotificationDetails(android: android, iOS: ios),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
      // NOTE: No uiLocalNotificationDateInterpretation here (removed in v19 API)
    );

    if (kDebugMode) {
      debugPrint(
        '✅ Nudge scheduled @ $hour:${minute.toString().padLeft(2, '0')} (local)',
      );
    }
  }

  /// Cancel the daily nudge.
  Future<void> cancelDailyNudge() async => _fln.cancel(_nudgeId);

  /// Cancel all scheduled/posted notifications.
  Future<void> cancelAll() async => _fln.cancelAll();

  /// Debug helper: print pending notifications to console.
  Future<void> debugDumpPending() async {
    final pending = await _fln.pendingNotificationRequests();
    if (kDebugMode) {
      for (final p in pending) {
        debugPrint('⏱️ pending → id=${p.id} title=${p.title} body=${p.body}');
      }
      if (pending.isEmpty) debugPrint('⏱️ pending → none');
    }
  }
}
