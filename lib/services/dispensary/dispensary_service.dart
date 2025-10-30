// lib/services/dispensary/dispensary_service.dart
import 'dart:io' show Platform;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';

import '../../models/dispensary.dart';
import 'providers/base_provider.dart';
import 'providers/firestore_provider.dart';
import 'providers/yelp_provider.dart';
import 'providers/jane_provider.dart';
import 'providers/mapkit_provider.dart';

const _kProvFirestore = 'firestore';
const _kProvMapKit    = 'mapkit';
const _kProvYelp      = 'yelp';
const _kProvJane      = 'jane';

class DispensaryService {
  final DispensaryProvider _provider;
  final String _providerName;

  DispensaryService._(this._provider, this._providerName);

  String get providerName => _providerName;

  static Future<DispensaryService> create() async {
    final rc = FirebaseRemoteConfig.instance;

    await rc.setDefaults({
      'dispensary_provider': Platform.isIOS ? _kProvMapKit : _kProvFirestore,
      'yelp_api_key': '',
      'jane_base_url': '',
      'jane_token': '',
    });
    await rc.fetchAndActivate();

    final requested = rc.getString('dispensary_provider').trim().toLowerCase();

    DispensaryService? tryBuild(String which) {
      switch (which) {
        case _kProvMapKit:
          if (Platform.isIOS) return DispensaryService._(MapKitProvider(), _kProvMapKit);
          return null;

        case _kProvYelp:
          final key = rc.getString('yelp_api_key').trim();
          if (key.isNotEmpty) return DispensaryService._(YelpProvider(key), _kProvYelp);
          return null;

        case _kProvJane:
          final base  = rc.getString('jane_base_url').trim();
          final token = rc.getString('jane_token').trim();
          if (base.isNotEmpty && token.isNotEmpty) {
            return DispensaryService._(JaneProvider(baseUrl: base, token: token), _kProvJane);
          }
          return null;

        case _kProvFirestore:
          return DispensaryService._(
            FirestoreProvider(FirebaseFirestore.instance),
            _kProvFirestore,
          );

        default:
          return null;
      }
    }

    // 1) Requested
    final requestedSvc = tryBuild(requested);
    if (requestedSvc != null) return requestedSvc;

    // 2) Platform default
    final platformDefault = Platform.isIOS ? _kProvMapKit : _kProvFirestore;
    final platformSvc = tryBuild(platformDefault);
    if (platformSvc != null) return platformSvc;

    // 3) Universal fallback
    final fallbackSvc = tryBuild(_kProvFirestore);
    if (fallbackSvc != null) return fallbackSvc;

    throw StateError('No available dispensary provider for this platform/config.');
  }

  /// Pass-through with default query.
  Future<List<Dispensary>> searchNearby({
    String query = 'cannabis dispensary',
    required String location,
    int limit = 20,
  }) {
    return _provider.searchNearby(
      query: query,
      location: location,
      limit: limit,
    );
  }
}
