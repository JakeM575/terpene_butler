import 'package:cloud_firestore/cloud_firestore.dart';

class Edible {
  final String id;
  final String name;
  final String form;
  final String? heroAiUrl;
  final String? heroAiPath;
  final List<String> flavor;
  final int artVersion;

  Edible({
    required this.id,
    required this.name,
    required this.form,
    required this.flavor,
    required this.artVersion,
    this.heroAiUrl,
    this.heroAiPath,
  });

  factory Edible.fromDoc(DocumentSnapshot d) {
    final m = d.data() as Map<String, dynamic>;
    return Edible(
      id: d.id,
      name: (m['name'] ?? '').toString(),
      form: (m['form'] ?? '').toString(),
      heroAiUrl: (m['heroAiUrl'] as String?)?.trim(),
      heroAiPath: (m['heroAiPath'] as String?)?.trim(),
      flavor:
          (m['flavor'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      artVersion: (m['artVersion'] ?? 0) as int,
    );
  }
}

Stream<List<Edible>> streamEdiblesGrid({int limit = 60}) {
  return FirebaseFirestore.instance
      .collection('products')
      .where('type', isEqualTo: 'edible')
      .where('enabled', isEqualTo: true)
      .orderBy('createdAt', descending: true)
      .limit(limit)
      .snapshots()
      .map((snap) => snap.docs.map(Edible.fromDoc).toList());
}
