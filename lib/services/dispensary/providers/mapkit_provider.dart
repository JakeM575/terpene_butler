// lib/services/dispensary/providers/mapkit_provider.dart
import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/services.dart';

import '../../../models/dispensary.dart';
import 'base_provider.dart';

class MapKitProvider implements DispensaryProvider {
  static const _channel = MethodChannel('nearby_search');

  @override
  String get providerId => 'mapkit';

  @override
  Future<List<Dispensary>> searchNearby({
    required String query,
    required String location,
    int limit = 20,
  }) async {
    if (!Platform.isIOS) return const <Dispensary>[];
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>(
        'searchNearby',
        {'query': query, 'location': location, 'limit': limit},
      );
      final list = (raw ?? const [])
          .whereType<Map<dynamic, dynamic>>()
          .map((m) => _fromMap(m))
          .toList();
      return list;
    } on PlatformException {
      return const <Dispensary>[];
    }
  }

  @override
  Future<List<MenuItem>> fetchMenu({required String dispensaryId}) async {
    return const <MenuItem>[];
  }

  Dispensary _fromMap(Map<dynamic, dynamic> m) {
    final id = (m['id'] ?? '') as String;
    final name = (m['name'] ?? '') as String;
    final address = (m['address'] ?? '') as String;
    final lat = (m['lat'] is num) ? (m['lat'] as num).toDouble() : null;
    final lon = (m['lon'] is num) ? (m['lon'] as num).toDouble() : null;
    final phone = (m['phone'] ?? '') as String?;
    final website = (m['website'] ?? '') as String?;
    return Dispensary(
      id: id.isEmpty ? 'mapkit_${name}_$address'.hashCode.toString() : id,
      name: name,
      address: address,
      lat: lat,
      lng: lon,
      phone: (phone ?? '').trim().isEmpty ? null : phone,
      website: (website ?? '').trim().isEmpty ? null : website,
    );
  }
}
