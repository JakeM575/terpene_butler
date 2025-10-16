// lib/widgets/profile_notifications_section.dart
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/nudge_service.dart';

class ProfileNotificationsSection extends StatefulWidget {
  const ProfileNotificationsSection({super.key});

  @override
  State<ProfileNotificationsSection> createState() =>
      _ProfileNotificationsSectionState();
}

class _ProfileNotificationsSectionState
    extends State<ProfileNotificationsSection> {
  bool _enabled = false;
  int _hour = 19;   // default 7 PM
  int _minute = 0;  // default :00
  bool _busy = false;

  final _nudge = NudgeService();

  @override
  void initState() {
    super.initState();
    _load();
  }

  int _smartDefaultHour() {
    final nowH = DateTime.now().hour;
    return (nowH >= 17) ? 19 : 20; // after 5pm -> 7pm, else 8pm
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final on = prefs.getBool('butler_nudge_on') ?? false;
    final h = prefs.getInt('butler_nudge_hour') ?? _smartDefaultHour();
    final m = prefs.getInt('butler_nudge_minute') ?? 0;
    if (!mounted) return;
    setState(() {
      _enabled = on;
      _hour = h;
      _minute = m;
    });
  }

  Future<void> _persist({required bool on, required int hour, required int minute}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('butler_nudge_on', on);
    await prefs.setInt('butler_nudge_hour', hour);
    await prefs.setInt('butler_nudge_minute', minute);
  }

  Future<void> _applySchedule() async {
    setState(() => _busy = true);
    try {
      await _nudge.init();
      if (_enabled) {
        await _nudge.requestPermissions();
        await _nudge.scheduleDailyNudge(hour: _hour, minute: _minute);
      } else {
        await _nudge.cancelDailyNudge();
      }
      await _persist(on: _enabled, hour: _hour, minute: _minute);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _labelForTime(int h, int m) {
    final ampm = h >= 12 ? 'PM' : 'AM';
    final hh = (h % 12 == 0) ? 12 : (h % 12);
    final mm = m.toString().padLeft(2, '0');
    return '$hh:$mm $ampm';
  }

  Future<void> _pickTime() async {
    final initial = TimeOfDay(hour: _hour, minute: _minute);
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      builder: (ctx, child) {
        // Butler dark theme
        return Theme(
          data: Theme.of(ctx).copyWith(
            colorScheme: const ColorScheme.dark(
              primary: Color(0xFFC5A253),
              surface: Color(0xFF111111),
              onSurface: Colors.white,
            ),
            timePickerTheme: const TimePickerThemeData(
              hourMinuteColor: Color(0xFF1A1A1A),
              dialHandColor: Color(0xFFC5A253),
              dialBackgroundColor: Color(0xFF0F0F0F),
              dayPeriodBorderSide: BorderSide(color: Color(0xFFC5A253)),
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        _hour = picked.hour;
        _minute = picked.minute;
      });
      if (_enabled) {
        await _applySchedule(); // reschedule immediately
      } else {
        await _persist(on: false, hour: _hour, minute: _minute);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFC5A253);

    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF111111),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: gold.withOpacity(0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Notifications',
            style: TextStyle(
              fontFamily: 'PlayfairDisplay',
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: gold,
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Daily Butler Reminder',
            style: TextStyle(
              fontFamily: 'PlayfairDisplay',
              fontSize: 16,
              color: Colors.white70,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Switch(
                value: _enabled,
                activeThumbColor: Colors.black,
                activeTrackColor: gold,
                onChanged: _busy
                    ? null
                    : (v) async {
                        setState(() => _enabled = v);
                        if (v && _hour == 0 && _minute == 0) {
                          _hour = _smartDefaultHour();
                          _minute = 0;
                        }
                        await _applySchedule();
                      },
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _enabled
                      ? 'Scheduled for ${_labelForTime(_hour, _minute)}'
                      : 'Off',
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
              OutlinedButton(
                onPressed: _busy ? null : _pickTime,
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: gold.withOpacity(0.7)),
                  foregroundColor: gold,
                ),
                child: const Text('Pick Time'),
              ),
            ],
          ),
          if (_busy)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: LinearProgressIndicator(
                color: gold,
                backgroundColor: Colors.transparent,
              ),
            ),
          const SizedBox(height: 8),
          const Text(
            'I’ll suggest a tailored strain at your preferred time.',
            style: TextStyle(color: Colors.white54),
          ),
        ],
      ),
    );
  }
}
