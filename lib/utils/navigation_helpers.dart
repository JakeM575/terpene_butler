import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Migrates legacy `selected_effect` (string) into `selected_effects` (list).
Future<void> migrateLegacyEffects(SharedPreferences prefs) async {
  final legacy = prefs.getString('selected_effect');
  if (legacy != null && legacy.isNotEmpty) {
    // Merge into existing multi-select list
    final existing = prefs.getStringList('selected_effects') ?? const [];
    if (!existing.contains(legacy)) {
      final updated = [...existing, legacy];
      await prefs.setStringList('selected_effects', updated);
    }
    await prefs.remove('selected_effect'); // clean up old key
  }
}

/// Handles conditional navigation into the Explore/Effects/Profile flow.
///
/// - If user already has effects → skip Explore → go straight to /terpene_profile
/// - Else → go to /explore_effects
Future<void> goToEffectsOrProfile(BuildContext context) async {
  final prefs = await SharedPreferences.getInstance();

  // Ensure migration is applied before reading
  await migrateLegacyEffects(prefs);

  final saved = prefs.getStringList('selected_effects') ?? const [];

  if (saved.isNotEmpty) {
    Navigator.pushNamed(
      context,
      '/terpene_profile',
      arguments: {
        'selectedEffects': saved,
        'selectedTerpenes': const <String>[],
      },
    );
  } else {
    Navigator.pushNamed(context, '/explore_effects');
  }
}

/// Ensures we don’t navigate twice accidentally (useful in Welcome).
Future<void> safeNavigate(
  BuildContext context,
  String routeName, {
  Object? arguments,
}) async {
  // Pop snackbars/focus before moving
  FocusManager.instance.primaryFocus?.unfocus();

  if (!Navigator.canPop(context)) {
    Navigator.pushNamed(context, routeName, arguments: arguments);
  } else {
    Navigator.pushReplacementNamed(context, routeName, arguments: arguments);
  }
}
