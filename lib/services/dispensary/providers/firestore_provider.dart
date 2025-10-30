import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../models/dispensary.dart';
import 'base_provider.dart';

class FirestoreProvider implements DispensaryProvider {
  final FirebaseFirestore _db;
  FirestoreProvider(this._db);

  @override
  Future<List<Dispensary>> searchNearby({
    required String query,
    required String location,
    int limit = 20,
  }) async {
    final qs = await _db.collection('dispensaries').limit(limit).get();
    return qs.docs.map((d) {
      final m = d.data();
      return Dispensary(
        id: d.id,
        name: (m['name'] ?? '').toString(),
        address: (m['address'] ?? '').toString(),
        lat: (m['lat'] as num?)?.toDouble(),
        lng: (m['lng'] as num?)?.toDouble(),
        phone: (m['phone'] ?? '').toString(),
        website: (m['website'] ?? '').toString(),
        meta: m,
      );
    }).toList();
  }

  @override
  Future<List<MenuItem>> fetchMenu({required String dispensaryId}) async {
    final qs = await _db
        .collection('dispensaries')
        .doc(dispensaryId)
        .collection('menu')
        .get();

    return qs.docs.map((d) {
      final m = d.data();
      return MenuItem(
        sku: d.id,
        name: (m['name'] ?? '').toString(),
        brand: (m['brand'] ?? '').toString(),
        category: (m['category'] ?? 'flower').toString(),
        type: (m['type'] ?? 'unknown').toString(),
        price: m['price'] as num?,
        inStock: (m['inStock'] == true),
        thcPct: m['thcPct'] as num?,
        terpenes: (m['terpenes'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      );
    }).toList();
  }
}
