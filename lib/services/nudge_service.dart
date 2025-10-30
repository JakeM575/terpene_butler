// lib/services/nudge_service.dart
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest_all.dart' as tzdata;

/// Daily Butler “nudge” notifications (cross-platform, v17+ API).
class NudgeService {
  NudgeService();

  static const _androidChannelId   = 'butler_daily_nudge';
  static const _androidChannelName = 'Butler Daily Nudge';
  static const _androidChannelDesc = 'Daily concierge reminder';

  final FlutterLocalNotificationsPlugin _fln =
      FlutterLocalNotificationsPlugin();

  bool _inited = false;

  /// Call once at app startup (before scheduling).
  Future<void> init() async {
    if (_inited) return;
    _inited = true;

    // Timezone database is required for zoned scheduling.
    tzdata.initializeTimeZones();
    // (Optional) If you set the local location elsewhere, keep it; tz.local still works.

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');

    // iOS v17+ Darwin initialization.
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
  }

  /// Ask the user for notification permission (safe to call anytime).
  Future<void> requestPermissions() async {
    await _fln
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();

    await _fln
        .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>()
        ?.requestPermissions(alert: true, badge: true, sound: true);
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

    const android = AndroidNotificationDetails(
      _androidChannelId,
      _androidChannelName,
      channelDescription: _androidChannelDesc,
      importance: Importance.high,
      priority: Priority.high,
    );
    const ios = DarwinNotificationDetails();

    await _fln.zonedSchedule(
      1001,
      'The Terpene Butler',
      'Shall I prepare a recommendation for this hour?',
      _nextDaily(hour, minute),
      const NotificationDetails(android: android, iOS: ios),
      matchDateTimeComponents: DateTimeComponents.time, // repeat daily
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      // 🔑 REQUIRED by v17+: tell iOS how to interpret the timestamp
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  /// Cancel the daily nudge.
  Future<void> cancelDailyNudge() async => _fln.cancel(1001);

  /// Cancel all scheduled/posted notifications.
  Future<void> cancelAll() async => _fln.cancelAll();
}
