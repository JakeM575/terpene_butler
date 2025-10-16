import 'package:cloud_firestore/cloud_firestore.dart';

class CardCatalogLookup {
  final _db = FirebaseFirestore.instance;

  /// Returns { cardId: {'front':url, 'back':url} }
  Future<Map<String, Map<String, String>>> artFor(List<String> cardIds) async {
    if (cardIds.isEmpty) return {};
    final result = <String, Map<String, String>>{};

    for (var i = 0; i < cardIds.length; i += 10) {
      final batch = cardIds.sublist(i, i + 10 > cardIds.length ? cardIds.length : i + 10);
      final qs = await _db
          .collection('card_catalog')
          .where(FieldPath.documentId, whereIn: batch)
          .get();
      for (final d in qs.docs) {
        final data = d.data();
        final art = (data['art'] ?? {}) as Map<String, dynamic>;
        final front = (art['front_url'] ?? '') as String;
        final back = (art['back_url'] ?? '') as String;
        result[d.id] = {'front': front, 'back': back};
      }
    }
    return result;
  }
}
