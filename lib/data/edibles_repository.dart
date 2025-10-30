// lib/data/edibles_repository.dart
// Edibles data access with clean filters, sorting, and optional pagination.
// Relies on products docs shaped like:
// {
//   type: "edible", enabled: true, name: string, name_lc?: string,
//   form: "gummy"|"chocolate"|"tincture"|...,
//   flavor: ["citrus","vanilla", ...], // all lowercase
//   thc?: number, cbn?: number,
//   heroAiPath?: string, heroAiUrl?: string,
//   artVersion?: number,
//   updatedAt?: Timestamp, createdAt?: Timestamp
// }

import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/edible.dart';

/// How the grid should be sorted.
enum EdibleSort { latest, nameAZ, thcHigh }

class EdiblesRepository {
  EdiblesRepository._();
  static final EdiblesRepository i = EdiblesRepository._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Freshest enabled edibles (used by Explore as a default).
  Stream<List<Edible>> streamLatest({int limit = 24}) {
    Query<Map<String, dynamic>> q = _baseQuery()
        .orderBy('updatedAt', descending: true)
        .limit(limit);

    return q.snapshots().map(_toModels);
  }

  /// Recommended rail — match by flavors the user picked; otherwise falls back to latest.
  Stream<List<Edible>> streamRecommended({
    required List<String> userFlavorsLc,
    int limit = 12,
  }) {
    final flavors = userFlavorsLc.take(10).toList(); // Firestore cap = 10

    Query<Map<String, dynamic>> q = _baseQuery();
    if (flavors.isNotEmpty) {
      q = q.where('flavor', arrayContainsAny: flavors);
    }

    q = q.orderBy('updatedAt', descending: true).limit(limit);
    return q.snapshots().map(_toModels);
  }

  /// Unified filter for the grid, with optional pagination.
  ///
  /// - `flavorsLc`: match any flavor in the array (max 10 because of Firestore)
  /// - `forms`: match any form value via `whereIn` (max 10)
  /// - `sort`: latest (updatedAt desc), name (A–Z), or THC high → low
  /// - `limit`: page size
  /// - `startAfter`: pass the last DocumentSnapshot from the previous page to paginate
  Stream<List<Edible>> streamFiltered({
    List<String> flavorsLc = const [],
    List<String> forms = const [],
    EdibleSort sort = EdibleSort.latest,
    int limit = 24,
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
  }) {
    Query<Map<String, dynamic>> q = _applyFilters(
      _baseQuery(),
      flavorsLc: flavorsLc,
      forms: forms,
    );

    q = _applySort(q, sort).limit(limit);
    if (startAfter != null) q = q.startAfterDocument(startAfter);

    return q.snapshots().map(_toModels);
  }

  /// One-shot fetch (useful for explicit paging UIs).
  Future<QuerySnapshot<Map<String, dynamic>>> fetchFilteredPage({
    List<String> flavorsLc = const [],
    List<String> forms = const [],
    EdibleSort sort = EdibleSort.latest,
    int limit = 24,
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
  }) {
    Query<Map<String, dynamic>> q = _applyFilters(
      _baseQuery(),
      flavorsLc: flavorsLc,
      forms: forms,
    );

    q = _applySort(q, sort).limit(limit);
    if (startAfter != null) q = q.startAfterDocument(startAfter);

    return q.get();
  }

  /// Direct lookup by document id.
  Future<Edible?> getById(String id) async {
    final doc = await _db.collection('products').doc(id).get();
    if (!doc.exists) return null;
    return Edible.fromDoc(doc);
  }

  // ────────────────────────────── Internals ──────────────────────────────

  Query<Map<String, dynamic>> _baseQuery() {
    return _db
        .collection('products')
        .where('type', isEqualTo: 'edible')
        .where('enabled', isEqualTo: true);
  }

  Query<Map<String, dynamic>> _applyFilters(
    Query<Map<String, dynamic>> q, {
    required List<String> flavorsLc,
    required List<String> forms,
  }) {
    if (flavorsLc.isNotEmpty) {
      q = q.where('flavor', arrayContainsAny: flavorsLc.take(10).toList());
    }
    if (forms.isNotEmpty) {
      q = q.where('form', whereIn: forms.take(10).toList());
    }
    return q;
  }

  Query<Map<String, dynamic>> _applySort(
    Query<Map<String, dynamic>> q,
    EdibleSort sort,
  ) {
    switch (sort) {
      case EdibleSort.latest:
        // Primary sort by freshest update; relies on a single-field index.
        return q.orderBy('updatedAt', descending: true);

      case EdibleSort.nameAZ:
        // Prefer 'name_lc' if you add it to docs for stable A–Z ordering.
        // Fallback to 'name' if 'name_lc' doesn't exist.
        // NOTE: Choose one consistently and create the needed index if combined with filters.
        return q.orderBy('name');

      case EdibleSort.thcHigh:
        // For consistent ordering across equal THC, add a secondary order by `updatedAt`.
        // Requires a composite index if combined with filters.
        return q.orderBy('thc', descending: true).orderBy('updatedAt', descending: true);
    }
  }

  List<Edible> _toModels(QuerySnapshot<Map<String, dynamic>> snap) {
    return snap.docs.map(Edible.fromDoc).toList();
  }
}
