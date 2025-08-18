// lib/services/analytics.dart
import 'dart:async';
import 'package:firebase_analytics/firebase_analytics.dart';

/// Thin, safe wrapper around FirebaseAnalytics.
/// Call `Analytics.i` anywhere, no manual init needed (Firebase is initialized in main()).
class Analytics {
  Analytics._();
  static FirebaseAnalytics get _fa => FirebaseAnalytics.instance;
  static final Analytics i = Analytics._();

  Future<void> _log(String name, [Map<String, Object?> params = const {}]) async {
    try {
      await _fa.logEvent(
        name: name,
        parameters: params.map(
          (k, v) => MapEntry(k, v ?? ''), // replace null with empty string
        ),
      );
    } catch (_) {
      // swallow analytics errors in prod
    }
  }

  // ---------- App/session ----------
  Future<void> appOpen({String? platform}) =>
      _log('app_open_custom', {'platform': platform});

  // ---------- Concierge ----------
  Future<void> conciergeOpen(String effect) =>
      _log('concierge_open', {'effect': effect});

  Future<void> conciergeRecoShown(String effectKey, int count) =>
      _log('concierge_reco_shown', {'effect_key': effectKey, 'count': count});

  Future<void> conciergeTtsStart() => _log('concierge_tts_start');

  Future<void> conciergeTtsComplete(Duration dur) =>
      _log('concierge_tts_complete', {'ms': dur.inMilliseconds});

  Future<void> conciergeError(String stage, String code) =>
      _log('concierge_error', {'stage': stage, 'code': code});

  // ---------- Dispensaries ----------
  Future<void> dispensarySearch(String zip, {String? strain}) =>
      _log('dispensary_search', {'zip': zip, if (strain != null) 'strain': strain});

  Future<void> directionsTapped(String placeIdOrName) =>
      _log('directions_tapped', {'place': placeIdOrName});
}
