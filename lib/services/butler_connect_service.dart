// lib/services/butler_connect_service.dart
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'analytics.dart';

class ButlerConnectService {
  ButlerConnectService._();
  static final ButlerConnectService i = ButlerConnectService._();

  // 🔑 Single source of truth for your Functions region
  static const _region = 'us-west4';
  FirebaseFunctions get _fx => FirebaseFunctions.instanceFor(region: _region);

  static final _auth = FirebaseAuth.instance;
  static final _db = FirebaseFirestore.instance;

  // --- In-memory alias cache to reduce reads ---
  static final Map<String, String> _aliasCache = {};

  static String? get _maybeUid => _auth.currentUser?.uid;
  static String get _uid {
    final uid = _maybeUid;
    if (uid == null) {
      throw StateError('Not signed in');
    }
    return uid;
  }

  /// Toggle Butler Connect join state.
  /// Writes user flag and (optionally) warms matches via Cloud Function.
  Future<void> setJoin(bool join) async {
    final uid = _uid; // throws if not signed-in
    try {
      await _db.collection('users').doc(uid).set({
        'joinedButlerConnect': join,
        'lastActiveAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (join) {
        await refreshMatches(); // warm compute
      }
    } on FirebaseException catch (e) {
      // Let UI show the snackbar; surface reason in logs
      throw Exception('join toggle failed: ${e.code} ${e.message}');
    }
  }

  /// Explicit recompute hook (safe to call repeatedly).
  Future<void> refreshMatches({int limit = 10}) async {
    try {
      final fn = _fx.httpsCallable('computeMatches');
      await fn.call(<String, dynamic>{'limit': limit});
    } on FirebaseFunctionsException catch (e) {
      throw Exception('computeMatches failed: ${e.code} ${e.message}');
    } catch (e) {
      throw Exception('computeMatches failed: $e');
    }
  }

  /// Sends a “cheer” to the peer. Function is idempotent server-side.
  Future<void> cheer(String peerUid) async {
    try {
      final fn = _fx.httpsCallable('cheer');
      await fn.call(<String, dynamic>{'peerUid': peerUid});
    } on FirebaseFunctionsException catch (e) {
      throw Exception('cheer failed: ${e.code} ${e.message}');
    } catch (e) {
      throw Exception('cheer failed: $e');
    }
  }

  /// Live stream of the top matches for the signed-in user.
  /// Emits analytics for kept=visible peers once per snapshot.
  Stream<List<PeerMatch>> watchMatches() {
    final uid = _maybeUid;
    if (uid == null) {
      // Not signed-in: emit empty stream (avoids crashes in Profile)
      return const Stream<List<PeerMatch>>.empty();
    }

    return _db
        .collection('connectMatches')
        .doc(uid)
        .collection('peers')
        .orderBy('overlapScore', descending: true)
        .limit(5)
        .snapshots()
        .map((q) {
          final peers = q.docs.map((d) => PeerMatch.fromDoc(d)).toList();
          try {
            Analytics.i.connectComputeMatches(
              candidates: peers.length, // best-effort until you track total
              kept: peers.length,
            );
          } catch (_) {/* no-op in debug */}
          return peers;
        });
  }

  /// Returns a friendly alias for a peer, with in-memory caching.
  Future<String> aliasFor(String peerUid) async {
    if (_aliasCache.containsKey(peerUid)) return _aliasCache[peerUid]!;
    try {
      final doc = await _db.collection('publicProfiles').doc(peerUid).get();
      final alias = (doc.data()?['alias'] as String?)?.trim();
      final value = (alias == null || alias.isEmpty) ? 'Guest' : alias;
      _aliasCache[peerUid] = value;
      return value;
    } catch (_) {
      return 'Guest';
    }
  }
}

class PeerMatch {
  PeerMatch({
    required this.peerUid,
    required this.sharedTerpenes,
    required this.sharedEffects,
    required this.sharedFlavors,
    required this.score,
  });

  final String peerUid;
  final List<String> sharedTerpenes;
  final List<String> sharedEffects;
  final List<String> sharedFlavors;
  final int score;

  factory PeerMatch.fromDoc(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? const {};
    return PeerMatch(
      peerUid: doc.id,
      sharedTerpenes: _asStringList(data['sharedTerpenes']),
      sharedEffects: _asStringList(data['sharedEffects']),
      sharedFlavors: _asStringList(data['sharedFlavors']),
      score: (data['overlapScore'] is int)
          ? (data['overlapScore'] as int)
          : ((data['overlapScore'] ?? 0) as num).toInt(),
    );
  }

  static List<String> _asStringList(dynamic v) {
    if (v is List) {
      // make it bulletproof against mixed types
      return v.map((e) => e?.toString() ?? '').where((s) => s.isNotEmpty).toList();
    }
    return const <String>[];
  }
}
