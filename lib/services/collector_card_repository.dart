// lib/services/collector_card_repository.dart
//
// Production-ready repo for Collector Cards.
// - Index-friendly catalog query (clear error messages)
// - Robust getByIds() with trimming, de-duping, 10-id chunking
// - Joined stream with graceful degradation (never dies on transient errors)
// - Stable ordering using serial + documentId fallbacks

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/collector_card.dart';
import '../models/user_card.dart';
import '../models/owned_with_art.dart';

class CollectorCardRepository {
  CollectorCardRepository({FirebaseFirestore? db})
      : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// One-shot catalog fetch from the durable `cards` collection.
  /// NOTE: If you combine where()+orderBy('name'), Firestore may ask for a composite index.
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
      // Include context to make index/debug issues obvious at a glance.
      throw StateError(
        'fetchCatalog(cards, enabled=$onlyEnabled, live=$onlyLive) failed: ${e.message ?? e.code}',
      );
    }
  }

  /// Stream the current user’s raw owned cards, ordered deterministically.
  Stream<List<UserCard>> streamUserCards(String uid) {
    final col = _db.collection('user_cards').doc(uid).collection('cards');
    return col
        .orderBy('serial')
        .orderBy(FieldPath.documentId) // stabilizes when serial is missing/duplicated
        .snapshots()
        .map((qs) => qs.docs
            .map((d) => UserCard.fromFirestore(d.id, d.data()))
            .toList());
  }

  /// Batch fetch catalog docs by id (10 at a time due to Firestore whereIn limits).
  Future<Map<String, CollectorCard>> getByIds(List<String> ids) async {
    final Map<String, CollectorCard> out = {};
    // Trim, de-dup, and purge empties up-front.
    final clean = <String>{
      for (final s in ids) s.trim(),
    }..removeWhere((s) => s.isEmpty);

    if (clean.isEmpty) return out;

    final list = clean.toList();
    try {
      for (var i = 0; i < list.length; i += 10) {
        final end = (i + 10 <= list.length) ? i + 10 : list.length;
        final chunk = list.sublist(i, end);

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
  /// Resilient behavior:
  /// - Keeps a `lastGood` emission so transient Firestore errors don’t kill the stream.
  /// - Delta fetches catalog docs and caches them across emissions.
  /// - Skips owned cards missing a corresponding catalog doc (malformed data won’t crash UI).
  Stream<List<OwnedWithArt>> streamOwnedWithArt(String uid) {
    final Map<String, CollectorCard> catalogCache = {};
    final ownedCol =
        _db.collection('user_cards').doc(uid).collection('cards');

    List<OwnedWithArt> lastGood = const [];

    return ownedCol
        .orderBy('serial')
        .orderBy(FieldPath.documentId)
        .snapshots()
        .asyncMap((qs) async {
      try {
        final ownedCards =
            qs.docs.map((d) => UserCard.fromFirestore(d.id, d.data())).toList();

        if (ownedCards.isEmpty) {
          lastGood = const [];
          return lastGood;
        }

        // Determine which catalog ids we don't have cached yet.
        final needed = ownedCards.map((o) => o.cardId).toSet()
          ..removeWhere(catalogCache.containsKey);

        if (needed.isNotEmpty) {
          final fetched = await getByIds(needed.toList());
          catalogCache.addAll(fetched);
        }

        final joined = <OwnedWithArt>[];
        for (final o in ownedCards) {
          final cat = catalogCache[o.cardId];
          if (cat != null) joined.add(OwnedWithArt(owned: o, catalog: cat));
        }

        lastGood = joined;
        return joined;
      } catch (_) {
        // Degrade gracefully on transient errors; keep UX stable.
        return lastGood;
      }
    });
  }

  /// One-shot join for detail screens/tests.
  Future<List<OwnedWithArt>> fetchOwnedWithArtOnce(String uid) async {
    try {
      final qs = await _db
          .collection('user_cards')
          .doc(uid)
          .collection('cards')
          .orderBy('serial')
          .orderBy(FieldPath.documentId)
          .get();

      final owned =
          qs.docs.map((d) => UserCard.fromFirestore(d.id, d.data())).toList();

      if (owned.isEmpty) return const <OwnedWithArt>[];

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
