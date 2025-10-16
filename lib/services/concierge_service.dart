// lib/services/concierge_service.dart
import 'dart:async';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';

class ConciergeService {
  ConciergeService._();
  static final ConciergeService instance = ConciergeService._();

  static const _region = 'us-west4'; // live region

  FirebaseFunctions get _functions =>
      FirebaseFunctions.instanceFor(region: _region);

  /// If you ever use the local emulator, flip this on and set the host/port.
  Future<void> useEmulator({
    String host = 'localhost',
    int port = 5001,
    bool enable = false,
  }) async {
    if (enable) _functions.useFunctionsEmulator(host, port);
  }

  /// Calls `conciergeSuggest`.
  /// Returns: { ok, effect, effectKey?, count?, recommendations: [ {name, terpenes?, flavors?, score?} ], message?, code? }
  Future<Map<String, dynamic>> suggest({
    required String effect,
    List<String>? flavors,
    List<String>? terpenes,
    List<String>? avoidSids,
    List<String>? favNames,
    int limit = 5,
    Duration timeout = const Duration(seconds: 40), // ⬅️ bumped
  }) async {
    final trimmed = effect.trim();
    if (trimmed.isEmpty) {
      return {
        'ok': false,
        'effect': '',
        'recommendations': <Map<String, dynamic>>[],
        'message': 'Effect is required',
        'code': 'invalid-argument',
      };
    }

    final payload = <String, dynamic>{
      'effect': trimmed,
      'limit': limit.clamp(1, 10),
      if (flavors != null) 'flavors': flavors,
      if (terpenes != null) 'terpenes': terpenes,
      if (avoidSids != null) 'avoidSids': avoidSids,
      if (favNames != null) 'favNames': favNames,
    };

    Future<Map<String, dynamic>> _callOnce() async {
      final callable = _functions.httpsCallable(
        'conciergeSuggest',
        options: HttpsCallableOptions(timeout: timeout),
      );
      final result = await callable.call(payload);

      final data = (result.data is Map)
          ? Map<String, dynamic>.from(result.data as Map)
          : const <String, dynamic>{};

      final recs = (data['recommendations'] is List)
          ? List<Map<String, dynamic>>.from(
              (data['recommendations'] as List).map((e) {
                if (e is Map) return Map<String, dynamic>.from(e);
                return <String, dynamic>{'name': e?.toString() ?? 'Unknown'};
              }),
            )
          : <Map<String, dynamic>>[];

      return {
        'ok': data['ok'] == true,
        'effect': (data['effect'] ?? '').toString(),
        'effectKey': (data['effectKey'] ?? '').toString(),
        'count': (data['count'] ?? recs.length) as int,
        'recommendations': recs,
        'message': (data['message'] ?? '').toString(),
      };
    }

    try {
      return await _callOnce();
    } on FirebaseFunctionsException catch (e, st) {
      // One quick retry for transient/network-ish errors
      final transient = e.code == 'deadline-exceeded' || e.code == 'unavailable';
      debugPrint('⚠️ conciergeSuggest error: ${e.code} ${e.message}\n$st');
      if (transient) {
        try {
          await Future<void>.delayed(const Duration(seconds: 1));
          return await _callOnce();
        } catch (e2, st2) {
          debugPrint('⚠️ conciergeSuggest retry failed: $e2\n$st2');
        }
      }
      return {
        'ok': false,
        'effect': trimmed,
        'recommendations': <Map<String, dynamic>>[],
        'message': e.message ?? 'Cloud Function error',
        'code': e.code,
      };
    } catch (e, st) {
      debugPrint('❌ conciergeSuggest unknown error: $e\n$st');
      return {
        'ok': false,
        'effect': trimmed,
        'recommendations': <Map<String, dynamic>>[],
        'message': 'Unexpected error: $e',
        'code': 'unknown',
      };
    }
  }
}
