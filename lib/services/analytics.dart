// lib/services/analytics.dart
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:firebase_analytics/firebase_analytics.dart';

/// Centralized, safe wrapper around FirebaseAnalytics.
/// Call convenience methods like:
///   await Analytics.i.connectJoin();
/// Or generic:
///   await Analytics.i.logEvent('my_event', {'key':'value'});
class Analytics {
  Analytics._();
  static FirebaseAnalytics get _fa => FirebaseAnalytics.instance;
  static final Analytics i = Analytics._();

  // --- Butler Connect --------------------------------------------------------
  Future<void> connectJoin() => _log('connect_join');
  Future<void> connectLeave() => _log('connect_leave');
  
  /// Log when user explores strains from a terpene detail
  Future<void> terpeneExplore(String terpeneName) {
    return _log('terpene_explore', {
      'terpene': terpeneName,
    });
  }

  Future<void> connectImpression({int? peersShown}) =>
      _log('connect_impression', {
        if (peersShown != null) 'peers_shown': peersShown,
      });

  Future<void> connectComputeMatches({int? candidates, int? kept}) =>
      _log('connect_compute_matches', {
        if (candidates != null) 'candidates': candidates,
        if (kept != null) 'kept': kept,
      });

  Future<void> cheersSent(String matchName, {String? peerUid}) =>
      _log('connect_cheers', {
        'match_name': matchName,
        if (peerUid != null) 'peer_uid': peerUid,
      });

  Future<void> connectOptInChanged(bool enabled) =>
      _log('connect_opt_in', {'enabled': enabled});

  Future<void> connectCopyPeer(String peerUid) =>
      _log('connect_copy_peer', {'peer_uid': peerUid});

  // --- Nearby / Dispensaries -------------------------------------------------
  Future<void> findNearbyTapped(String strain) =>
      _log('find_nearby_tapped', {'strain': strain});

  Future<void> mapsNavigate(String label) =>
      _log('maps_navigate', {'label': label});

  Future<void> menuLinkOpened(String provider, String strain) =>
      _log('menu_deeplink_opened', {'provider': provider, 'strain': strain});

  Future<void> purchaseConfirmed(String strain) =>
      _log('purchase_confirmed', {'strain': strain});

  Future<void> dispensarySearch(String zip, {String? strain}) =>
      _log('dispensary_search', {'zip': zip, if (strain != null) 'strain': strain});

  Future<void> directionsTapped(String placeIdOrName) =>
      _log('directions_tapped', {'place': placeIdOrName});

  // --- App / Session ---------------------------------------------------------
  Future<void> appOpen({String? platform}) =>
      _log('app_open_custom', {'platform': platform ?? ''});

  // --- Concierge / Recos -----------------------------------------------------
  Future<void> conciergeOpen(String effect) =>
      _log('concierge_open', {'effect': effect});

  Future<void> conciergeRecoShown(String effectKey, int count) =>
      _log('concierge_reco_shown', {'effect_key': effectKey, 'count': count});

  Future<void> conciergeTtsStart() => _log('concierge_tts_start');

  Future<void> conciergeTtsComplete(Duration dur) =>
      _log('concierge_tts_complete', {'ms': dur.inMilliseconds});

  Future<void> conciergeError(String stage, String code) =>
      _log('concierge_error', {'stage': stage, 'code': code});

  // --- Butler context (memory awareness) ------------------------------------
  Future<void> butlerContext({
    required bool hasFav,
    required int lowRatedCount,
    required String effect,
  }) =>
      _log('butler_context', {
        'has_fav': hasFav,
        'low_rated_count': lowRatedCount,
        'effect': effect,
      });

  // --- Nudges / Daily Pick ---------------------------------------------------
  Future<void> butlerNudgeScheduled({required int hour}) =>
      _log('butler_nudge_scheduled', {'hour': hour});

  Future<void> butlerNudgeDelivered() => _log('butler_nudge_delivered');

  Future<void> butlerDailyPickShown() => _log('butler_daily_pick_shown');

  Future<void> butlerDailyPickOpened() => _log('butler_daily_pick_opened');

  Future<void> butlerOptInChanged(bool enabled) =>
      _log('butler_nudge_opt_in', {'enabled': enabled});

  // --- Optional helpers ------------------------------------------------------
  Future<void> setUserId(String? uid) async {
    try { await _fa.setUserId(id: uid); } catch (_) {}
  }

  Future<void> setUserProperty(String name, String value) async {
    try { await _fa.setUserProperty(name: name, value: value); } catch (_) {}
  }

  // --- Generic event logger (open use anywhere) ------------------------------
  Future<void> logEvent(String name, [Map<String, Object?> params = const {}]) =>
      _log(name, params);

  // --- Core logger -----------------------------------------------------------
  static const int _maxStringLen = 100; // keep GA4 params tidy

  Future<void> _log(String name, [Map<String, Object?> params = const {}]) async {
    try {
      final sanitized = _sanitize(params);

      // Debug-only visibility
      assert(() {
        debugPrint('[ANALYTICS] $name ${sanitized.isEmpty ? "" : sanitized}');
        return true;
      }());

      await _fa.logEvent(name: name, parameters: sanitized);
    } catch (_) {
      // Never let analytics failures affect app flow
    }
  }

  Map<String, Object> _sanitize(Map<String, Object?> raw) {
    final out = <String, Object>{};
    raw.forEach((k, v) {
      if (v == null) return;
      out[k] = _coerce(v);
    });
    return out;
  }

  Object _coerce(Object v) {
    if (v is String) {
      final s = v.trim();
      return (s.length <= _maxStringLen) ? s : s.substring(0, _maxStringLen);
    }
    if (v is num || v is bool) return v;
    if (v is Duration) return v.inMilliseconds;
    if (v is Enum) return v.name;
    if (v is Iterable) {
      final list = v.map((e) => _coerce(e).toString()).toList();
      final joined = list.join(',');
      return (joined.length <= _maxStringLen) ? joined : joined.substring(0, _maxStringLen);
    }
    final s = v.toString();
    return (s.length <= _maxStringLen) ? s : s.substring(0, _maxStringLen);
  }
}
