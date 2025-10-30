// lib/services/firestore_service.dart
import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FirestoreService {
  FirestoreService._();
  static final FirestoreService instance = FirestoreService._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // ---------- UID helpers ----------
  String _requireUid([String? explicit]) {
    final id = explicit ?? FirebaseAuth.instance.currentUser?.uid;
    if (id == null || id.isEmpty) {
      throw StateError('FirestoreService: no authenticated user.');
    }
    return id;
  }

  // ---------- Collection refs ----------
  DocumentReference<Map<String, dynamic>> _userDoc(String uid) =>
      _db.collection('users').doc(uid);
  CollectionReference<Map<String, dynamic>> _favoritesCol(String uid) =>
      _userDoc(uid).collection('favorites');
  CollectionReference<Map<String, dynamic>> _ratingsCol(String uid) =>
      _userDoc(uid).collection('ratings');
  CollectionReference<Map<String, dynamic>> _recentCol(String uid) =>
      _userDoc(uid).collection('recent');

  // ---------- Debounced root profile writer ----------
  Timer? _userRootTimer;
  Map<String, dynamic> _pendingUserRoot = {};
  void _debounceUserRootSet(
    String uid,
    Map<String, dynamic> patch, {
    Duration delay = const Duration(milliseconds: 300),
  }) {
    _pendingUserRoot.addAll(patch);
    _userRootTimer?.cancel();
    _userRootTimer = Timer(delay, () async {
      final toWrite = {
        ..._pendingUserRoot,
        'updatedAt': FieldValue.serverTimestamp(),
      };
      _pendingUserRoot = {};
      await _userDoc(uid).set(toWrite, SetOptions(merge: true));
    });
  }

  // ---------- Bootstrap / profile ----------
  Future<void> ensureUserDoc({
    String? uid,
    String? email,
    String? displayName,
    Map<String, dynamic>? extra,
  }) async {
    final id = _requireUid(uid);
    final doc = _userDoc(id);
    final snap = await doc.get();
    final now = FieldValue.serverTimestamp();

    if (!snap.exists) {
      await doc.set({
        'email': email,
        'displayName': displayName,
        'createdAt': now,
        'updatedAt': now,
        // Legacy + current fields both present for compatibility
        'selected_effect': null,
        'selected_effects': <String>[],
        'selected_flavors': <String>[],
        'selected_terpenes': <String>[],
        ...?extra,
      }, SetOptions(merge: true));
    } else {
      await doc.set({
        'email': email,
        'displayName': displayName,
        'updatedAt': now,
        ...?extra,
      }, SetOptions(merge: true));
    }
  }

  Future<Map<String, dynamic>?> getUserProfile({String? uid}) async {
    final id = _requireUid(uid);
    final snap = await _userDoc(id).get();
    return snap.data();
  }

  // ---------- Onboarding prefs ----------
  // Legacy single-effect (kept for back-compat)
  Future<void> setSelectedEffect(String effect, {String? uid}) async {
    final id = _requireUid(uid);
    _debounceUserRootSet(id, {'selected_effect': effect});
  }

  // Current multi-select effects
  Future<void> setSelectedEffects(List<String> effects, {String? uid}) async {
    final id = _requireUid(uid);
    _debounceUserRootSet(id, {'selected_effects': List<String>.from(effects)});
  }

  Future<void> setSelectedFlavors(List<String> flavors, {String? uid}) async {
    final id = _requireUid(uid);
    _debounceUserRootSet(id, {'selected_flavors': List<String>.from(flavors)});
  }

  Future<void> setPreferredTerpenes(List<String> terps, {String? uid}) async {
    final id = _requireUid(uid);
    _debounceUserRootSet(id, {'selected_terpenes': List<String>.from(terps)});
  }

  // ---------- Stable Strain ID ----------
  String _stableStrainId(Map<String, dynamic> m, [String? fallback]) {
    if (fallback != null && fallback.isNotEmpty) return fallback;
    final fromField = m['id']?.toString();
    if (fromField != null && fromField.isNotEmpty) return fromField;
    final name = (m['name'] ?? '').toString();
    return name.toLowerCase().replaceAll(RegExp(r'\s+'), '_');
  }

  // ---------- Favorites ----------
  Future<void> addFavorite(
    Map<String, dynamic> strain, {
    String? uid,
    String? strainId,
  }) async {
    final id = _requireUid(uid);
    final sid = _stableStrainId(strain, strainId);

    await _favoritesCol(id).doc(sid).set({
      'id': sid,
      'name': strain['name'],
      'type': strain['type'],
      'image': strain['image'],
      'description': strain['description'],
      'terpenes': (strain['terpenes'] is List)
          ? List<String>.from(strain['terpenes'])
          : null,
      'flavors': (strain['flavors'] is List)
          ? List<String>.from(strain['flavors'])
          : null,
      'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> removeFavorite(String strainId, {String? uid}) async {
    final id = _requireUid(uid);
    await _favoritesCol(id).doc(strainId).delete();
  }

  Future<bool> isFavorite(String strainId, {String? uid}) async {
    final id = _requireUid(uid);
    final snap = await _favoritesCol(id).doc(strainId).get();
    return snap.exists;
  }

  Stream<List<Map<String, dynamic>>> favoritesStream({String? uid}) {
    final id = _requireUid(uid);
    return _favoritesCol(id)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((q) => q.docs.map((d) => d.data()).toList());
  }

  // ---------- Ratings ----------
  Future<void> addOrUpdateRating({
    required String strainId,
    required double rating,
    String? uid,
  }) async {
    final id = _requireUid(uid);
    await _ratingsCol(id).doc(strainId).set({
      'rating': rating,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<double?> getUserRating(String strainId, {String? uid}) async {
    final id = _requireUid(uid);
    final snap = await _ratingsCol(id).doc(strainId).get();
    if (!snap.exists) return null;
    final val = snap.data()?['rating'];
    return (val is num) ? val.toDouble() : null;
  }

  // ---------- Recently viewed ----------
  Future<void> addRecentlyViewed(
    Map<String, dynamic> strain, {
    String? uid,
    int keep = 20,
    String? strainId,
  }) async {
    final id = _requireUid(uid);
    final sid = _stableStrainId(strain, strainId);
    final recent = _recentCol(id);

    await recent.doc(sid).set({
      'id': sid,
      'name': strain['name'],
      'type': strain['type'],
      'image': strain['image'],
      'description': strain['description'],
      'terpenes': (strain['terpenes'] is List)
          ? List<String>.from(strain['terpenes'])
          : null,
      'flavors': (strain['flavors'] is List)
          ? List<String>.from(strain['flavors'])
          : null,
      'viewedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    // Trim tail beyond `keep`
    final snaps = await recent
        .orderBy('viewedAt', descending: true)
        .get(const GetOptions(source: Source.server));
    if (snaps.docs.length > keep) {
      for (final d in snaps.docs.skip(keep)) {
        await d.reference.delete();
      }
    }
  }

  Stream<List<Map<String, dynamic>>> recentlyViewedStream({String? uid}) {
    final id = _requireUid(uid);
    return _recentCol(id)
        .orderBy('viewedAt', descending: true)
        .limit(30)
        .snapshots()
        .map((q) => q.docs.map((d) => d.data()).toList());
  }

  // ---------- Local <-> Cloud Sync ----------
  // Push richer fields so other devices render without local catalog.
  Future<void> pushLocalToCloud({String? uid}) async {
    final id = _requireUid(uid);
    final prefs = await SharedPreferences.getInstance();
    final batch = _db.batch();

    // Profile bits
    final effectLegacy = prefs.getString('selected_effect');
    final effects =
        prefs.getStringList('selected_effects') ?? const <String>[];
    final flavors =
        prefs.getStringList('selected_flavors') ?? const <String>[];
    final terps =
        prefs.getStringList('selected_terpenes') ?? const <String>[];

    batch.set(
      _userDoc(id),
      {
        if (effectLegacy != null) 'selected_effect': effectLegacy,
        // Write multi-select as canonical, keep legacy for back-compat readers
        'selected_effects': effects,
        'selected_flavors': flavors,
        'selected_terpenes': terps,
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );

    // Favorites
    final favRaw = prefs.getString('favorites');
    if (favRaw != null && favRaw.isNotEmpty) {
      try {
        final list = (jsonDecode(favRaw) as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        for (final m in list) {
          final sid = _stableStrainId(m);
          batch.set(_favoritesCol(id).doc(sid), {
            'id': sid,
            'name': m['name'],
            'type': m['type'],
            'image': m['image'],
            'description': m['description'],
            'terpenes': (m['terpenes'] is List)
                ? List<String>.from(m['terpenes'])
                : null,
            'flavors': (m['flavors'] is List)
                ? List<String>.from(m['flavors'])
                : null,
            'createdAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        }
      } catch (_) {/* ignore bad local JSON */}
    }

    // Ratings
    final ratingRaw = prefs.getString('strain_ratings');
    if (ratingRaw != null && ratingRaw.isNotEmpty) {
      try {
        final map = Map<String, dynamic>.from(
            jsonDecode(ratingRaw) as Map<dynamic, dynamic>);
        map.forEach((sid, r) {
          final num? n = r is num ? r : num.tryParse(r.toString());
          if (n != null) {
            batch.set(_ratingsCol(id).doc(sid), {
              'rating': n.toDouble(),
              'updatedAt': FieldValue.serverTimestamp(),
            }, SetOptions(merge: true));
          }
        });
      } catch (_) {/* ignore bad local JSON */}
    }

    // Recently viewed
    final recentRaw = prefs.getString('recently_viewed_strains');
    if (recentRaw != null && recentRaw.isNotEmpty) {
      try {
        final list = (jsonDecode(recentRaw) as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        for (final m in list.take(30)) {
          final sid = _stableStrainId(m);
          batch.set(_recentCol(id).doc(sid), {
            'id': sid,
            'name': m['name'],
            'type': m['type'],
            'image': m['image'],
            'description': m['description'],
            'terpenes': (m['terpenes'] is List)
                ? List<String>.from(m['terpenes'])
                : null,
            'flavors': (m['flavors'] is List)
                ? List<String>.from(m['flavors'])
                : null,
            'viewedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        }
      } catch (_) {/* ignore bad local JSON */}
    }

    await batch.commit();
  }

  // ---------- Sanitation helpers for prefs JSON ----------
  dynamic _sanitize(dynamic v) {
    if (v is Timestamp) return v.toDate().millisecondsSinceEpoch;
    if (v is GeoPoint) return {'lat': v.latitude, 'lng': v.longitude};
    if (v is Map) {
      return Map<String, dynamic>.fromEntries(
        v.entries.map((e) => MapEntry(e.key.toString(), _sanitize(e.value))),
      );
    }
    if (v is List) return v.map(_sanitize).toList(growable: false);
    return v;
  }

  List<Map<String, dynamic>> _sanitizeDocs(
    Iterable<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    return docs
        .map((d) => Map<String, dynamic>.from(_sanitize(d.data())))
        .toList(growable: false);
  }

  // ---------- Cloud -> Local (JSON-safe) ----------
  Future<void> pullCloudToLocal({String? uid}) async {
    final id = _requireUid(uid);
    final prefs = await SharedPreferences.getInstance();

    // Profile
    final profile = await getUserProfile(uid: id);
    if (profile != null) {
      // Legacy single
      final effectLegacy = profile['selected_effect'] as String?;
      // Canonical multi
      final effects =
          (profile['selected_effects'] as List?)?.cast<String>() ?? <String>[];
      final flavors =
          (profile['selected_flavors'] as List?)?.cast<String>() ?? <String>[];
      final terps =
          (profile['selected_terpenes'] as List?)?.cast<String>() ?? <String>[];

      if (effectLegacy != null) {
        await prefs.setString('selected_effect', effectLegacy);
      }
      await prefs.setStringList('selected_effects', effects);
      await prefs.setStringList('selected_flavors', flavors);
      await prefs.setStringList('selected_terpenes', terps);
    }

    // Favorites
    final favSnaps =
        await _favoritesCol(id).orderBy('createdAt', descending: true).get();
    final favList = _sanitizeDocs(favSnaps.docs);
    await prefs.setString('favorites', jsonEncode(favList));

    // Ratings
    final ratingSnaps = await _ratingsCol(id).get();
    final ratingMap = <String, double>{
      for (final d in ratingSnaps.docs)
        d.id: ((d.data()['rating'] as num?) ?? 0).toDouble()
    };
    await prefs.setString('strain_ratings', jsonEncode(ratingMap));

    // Recently viewed
    final recentSnaps = await _recentCol(id)
        .orderBy('viewedAt', descending: true)
        .limit(30)
        .get();
    final recentList = _sanitizeDocs(recentSnaps.docs);
    await prefs.setString('recently_viewed_strains', jsonEncode(recentList));
  }
}
