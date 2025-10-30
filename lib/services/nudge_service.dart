// lib/services/nudge_service.dart
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_native_timezone/flutter_native_timezone.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest_all.dart' as tzdata;

/// Daily Butler “nudge” notifications (cross-platform, v17+ API).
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
    // 1) Timezone DB + set local zone explicitly (prevents UTC drift)
    tzdata.initializeTimeZones();
    try {
      final name = await FlutterNativeTimezone.getLocalTimezone();
      // Some iOS names (e.g., "America/Los_Angeles") map cleanly; older devices might return GMT offsets.
      tz.setLocalLocation(tz.getLocation(name));
      if (kDebugMode) debugPrint('🕰️ Nudge tz set to $name');
    } catch (e) {
      // Fallback—tz.local still points to default; better than crashing.
      if (kDebugMode) debugPrint('🕰️ Nudge tz fallback: $e');
    }

    // 2) Platform init
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');

    const iosInit = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    const settings = InitializationSettings(
      android: androidInit,
      iOS: iosInit,
    );

    await _fln.initialize(settings);

    // 3) Ensure Android channel exists with high importance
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

    // Ask for permission up front; bails early if denied.
    final ok = await requestPermissions();
    if (!ok && kDebugMode) {
      debugPrint('🔕 Nudge not scheduled: permissions denied');
      return;
    }

    // Cancel any existing to avoid duplicates / stale schedules.
    await _fln.cancel(_nudgeId);

    const android = AndroidNotificationDetails(
      _androidChannelId,
      _androidChannelName,
      channelDescription: _androidChannelDesc,
      importance: Importance.high,
      priority: Priority.high,
      category: AndroidNotificationCategory.reminder,
    );

    const ios = DarwinNotificationDetails(
      interruptionLevel: InterruptionLevel.timeSensitive, // nudges fire more reliably
      threadIdentifier: 'ttb.daily.nudge',
    );

    await _fln.zonedSchedule(
      _nudgeId,
      'The Terpene Butler',
      'Ready for a fresh recommendation?',
      _nextDaily(hour, minute),
      const NotificationDetails(android: android, iOS: ios),
      matchDateTimeComponents: DateTimeComponents.time, // repeat daily
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );

    if (kDebugMode) debugPrint('✅ Nudge scheduled @ $hour:${minute.toString().padLeft(2, '0')} local');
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
