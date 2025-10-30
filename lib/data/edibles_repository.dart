import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/edible.dart';

/// How the grid should be sorted.
enum EdibleSort { latest, nameAZ, thcHigh }

class EdiblesRepository {
  EdiblesRepository._();
  static final EdiblesRepository i = EdiblesRepository._();

  final _db = FirebaseFirestore.instance;

  /// Freshest enabled edibles (used by Explore as a default).
  Stream<List<Edible>> streamLatest({int limit = 24}) {
    final q = _db
        .collection('products')
        .where('type', isEqualTo: 'edible')
        .where('enabled', isEqualTo: true)
        .orderBy('updatedAt', descending: true)
        .limit(limit);

    return q.snapshots().map((s) => s.docs.map(Edible.fromDoc).toList());
  }

  /// Recommended rail — match by flavors the user picked; otherwise falls back to latest.
  Stream<List<Edible>> streamRecommended({
    required List<String> userFlavorsLc,
    int limit = 12,
  }) {
    // Firestore `array-contains-any` max 10 terms
    final flavors = userFlavorsLc.take(10).toList();

    Query<Map<String, dynamic>> q = _db
        .collection('products')
        .where('type', isEqualTo: 'edible')
        .where('enabled', isEqualTo: true);

    // NOTE: your product docs store flavors like ["citrus","vanilla"] (lowercase),
    // so we can safely query the `flavor` array field directly.
    if (flavors.isNotEmpty) {
      q = q.where('flavor', arrayContainsAny: flavors);
    }

    q = q.orderBy('updatedAt', descending: true).limit(limit);

    return q.snapshots().map((s) => s.docs.map(Edible.fromDoc).toList());
  }

  /// Unified filter for the grid.
  ///
  /// - `flavorsLc`: match any flavor in the array (max 10 because of Firestore)
  /// - `forms`: match any form value (e.g., ["gummy","chocolate"]) via `whereIn` (max 10)
  /// - `sort`: latest (updatedAt desc), name (A–Z), or THC high → low
  /// - `limit`: page size (you can paginate later with `startAfterDocument`)
  Stream<List<Edible>> streamFiltered({
    List<String> flavorsLc = const [],
    List<String> forms = const [],
    EdibleSort sort = EdibleSort.latest,
    int limit = 24,
  }) {
    Query<Map<String, dynamic>> q = _db
        .collection('products')
        .where('type', isEqualTo: 'edible')
        .where('enabled', isEqualTo: true);

    // Optional flavor filter (array-contains-any)
    if (flavorsLc.isNotEmpty) {
      q = q.where('flavor', arrayContainsAny: flavorsLc.take(10).toList());
    }

    // Optional form filter (whereIn)
    if (forms.isNotEmpty) {
      q = q.where('form', whereIn: forms.take(10).toList());
    }

    // Sort
    switch (sort) {
      case EdibleSort.latest:
        q = q.orderBy('updatedAt', descending: true);
        break;
      case EdibleSort.nameAZ:
        // If you later add a lowercase field 'name_lc', switch to that for nicer ordering.
        q = q.orderBy('name');
        break;
      case EdibleSort.thcHigh:
        // For consistent ordering, add a secondary orderBy if needed (Firestore requires indexes).
        q = q.orderBy('thc', descending: true).orderBy('updatedAt', descending: true);
        break;
    }

    q = q.limit(limit);

    return q.snapshots().map((s) => s.docs.map(Edible.fromDoc).toList());
  }

  /// Direct lookup.
  Future<Edible?> getById(String id) async {
    final doc = await _db.collection('products').doc(id).get();
    if (!doc.exists) return null;
    return Edible.fromDoc(doc);
  }
}
