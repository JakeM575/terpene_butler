// lib/services/concierge_service.dart
import 'dart:async';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';

class ConciergeService {
  ConciergeService._();
  static final ConciergeService instance = ConciergeService._();

  // If you ever use the local emulator, flip this on and set the host/port.
  // Call this once early (e.g., in main) if needed.
  Future<void> useEmulator({
    String host = 'localhost',
    int port = 5001,
    bool enable = false,
  }) async {
    if (enable) {
      FirebaseFunctions.instance.useFunctionsEmulator(host, port);
    }
  }

  /// Calls your callable CF: `us-central1-conciergeSuggest`
  /// Returns a normalized Map: { ok, effect, recommendations, message }
  Future<Map<String, dynamic>> suggest({
    required String effect,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    try {
      final callable = FirebaseFunctions.instance.httpsCallable(
        'conciergeSuggest',
        options: HttpsCallableOptions(timeout: timeout),
      );

      final result = await callable.call(<String, dynamic>{
        'effect': effect,
      });

      final data = (result.data is Map)
          ? Map<String, dynamic>.from(result.data as Map)
          : <String, dynamic>{};

      // Normalize a couple fields just in case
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
        'recommendations': recs,
        'message': (data['message'] ?? '').toString(),
      };
    } on FirebaseFunctionsException catch (e) {
      debugPrint('⚠️ Concierge suggest FCF error: ${e.code} ${e.message}');
      return {
        'ok': false,
        'effect': effect,
        'recommendations': <Map<String, dynamic>>[],
        'message': e.message ?? 'Cloud Function error (${e.code}).',
      };
    } catch (e) {
      debugPrint('❌ Concierge suggest unknown error: $e');
      return {
        'ok': false,
        'effect': effect,
        'recommendations': <Map<String, dynamic>>[],
        'message': 'Unexpected error: $e',
      };
    }
  }
}
