// lib/services/collector_card_repository.dart
import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/collector_card.dart';
import '../models/user_card.dart';
import '../models/owned_with_art.dart';

class CollectorCardRepository {
  CollectorCardRepository({FirebaseFirestore? db})
      : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// One-shot catalog fetch (durable: reads 'cards' with frontPath/backPath/artVersion).
  /// NOTE: Combining `where` + `orderBy('name')` may require a composite index in Firestore.
  Future<List<CollectorCard>> fetchCatalog({
    bool onlyEnabled = true,
    bool onlyLive = false,
  }) async {
    try {
      Query<Map<String, dynamic>> q = _db.collection('cards');
      if (onlyEnabled) q = q.where('enabled', isEqualTo: true);
      if (onlyLive) q = q.where('drop_status', isEqualTo: 'live');
      q = q.orderBy('name');

      final qs = await q.get();
      return qs.docs
          .map((d) => CollectorCard.fromFirestore(d.id, d.data()))
          .toList();
    } on FirebaseException catch (e) {
      // Surface a clear message up the stack; caller decides how to show it.
      throw StateError('fetchCatalog failed: ${e.message ?? e.code}');
    }
  }

  /// Stream the current user’s owned cards.
  Stream<List<UserCard>> streamUserCards(String uid) {
    final col = _db.collection('user_cards').doc(uid).collection('cards');
    return col.orderBy('serial').snapshots().map(
          (qs) => qs.docs
              .map((d) => UserCard.fromFirestore(d.id, d.data()))
              .toList(),
        );
  }

  /// Batch fetch catalog docs by id (chunks of 10 due to Firestore whereIn limits).
  Future<Map<String, CollectorCard>> getByIds(List<String> ids) async {
    final Map<String, CollectorCard> out = {};
    if (ids.isEmpty) return out;

    try {
      for (var i = 0; i < ids.length; i += 10) {
        // ✅ Safe integer end bound (no .clamp bug)
        final end = (i + 10 <= ids.length) ? i + 10 : ids.length;
        final chunk = ids.sublist(i, end);

        final qs = await _db
            .collection('cards')
            .where(FieldPath.documentId, whereIn: chunk)
            .get();

        for (final d in qs.docs) {
          out[d.id] = CollectorCard.fromFirestore(d.id, d.data());
        }
      }
      return out;
    } on FirebaseException catch (e) {
      throw StateError('getByIds failed: ${e.message ?? e.code}');
    }
  }

  /// Joined stream: owned user cards + catalog art/metadata → `OwnedWithArt`.
  ///
  /// Efficient behavior:
  /// - Listens to owned-card changes.
  /// - Caches catalog lookups across emissions (delta fetch).
  /// - Skips owned cards whose catalog doc is missing (malformed data won’t crash UI).
  Stream<List<OwnedWithArt>> streamOwnedWithArt(String uid) {
    final Map<String, CollectorCard> catalogCache = {};

    final ownedCol =
        _db.collection('user_cards').doc(uid).collection('cards');

    return ownedCol.orderBy('serial').snapshots().asyncMap((qs) async {
      final ownedCards =
          qs.docs.map((d) => UserCard.fromFirestore(d.id, d.data())).toList();

      if (ownedCards.isEmpty) return <OwnedWithArt>[];

      // Determine which catalog ids we don't have cached yet.
      final needed = ownedCards.map((o) => o.cardId).toSet()
        ..removeWhere((id) => catalogCache.containsKey(id));

      if (needed.isNotEmpty) {
        final fetched = await getByIds(needed.toList());
        catalogCache.addAll(fetched);
      }

      final joined = <OwnedWithArt>[];
      for (final o in ownedCards) {
        final cat = catalogCache[o.cardId];
        if (cat != null) {
          joined.add(OwnedWithArt(owned: o, catalog: cat));
        }
      }
      return joined;
    });
  }

  /// (Optional) One-shot join: handy for detail screens/tests.
  Future<List<OwnedWithArt>> fetchOwnedWithArtOnce(String uid) async {
    try {
      final qs = await _db
          .collection('user_cards')
          .doc(uid)
          .collection('cards')
          .orderBy('serial')
          .get();

      final owned = qs.docs
          .map((d) => UserCard.fromFirestore(d.id, d.data()))
          .toList();

      if (owned.isEmpty) return <OwnedWithArt>[];

      final ids = owned.map((o) => o.cardId).toSet().toList();
      final catalog = await getByIds(ids);

      final out = <OwnedWithArt>[];
      for (final o in owned) {
        final cat = catalog[o.cardId];
        if (cat != null) out.add(OwnedWithArt(owned: o, catalog: cat));
      }
      return out;
    } on FirebaseException catch (e) {
      throw StateError('fetchOwnedWithArtOnce failed: ${e.message ?? e.code}');
    }
  }
}
