import 'package:cloud_firestore/cloud_firestore.dart';

class Edible {
  final String id;
  final String name;
  final String? brand;
  final String? form;
  final List<String> flavor;
  final double? thc;
  final double? cbn;
  final bool enabled;
  final String? heroAiPath;
  final String? heroAiUrl;
  final int artVersion;
  final Timestamp? updatedAt;

  Edible({
    required this.id,
    required this.name,
    this.brand,
    this.form,
    this.flavor = const [],
    this.thc,
    this.cbn,
    this.enabled = true,
    this.heroAiPath,
    this.heroAiUrl,
    this.artVersion = 0,
    this.updatedAt,
  });

  /// ✅ Construct from Firestore document
  factory Edible.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return Edible(
      id: doc.id,
      name: (d['name'] ?? '').toString(),
      brand: d['brand']?.toString(),
      form: d['form']?.toString(),
      flavor: List<String>.from(d['flavor'] ?? []),
      thc: (d['thc'] is num) ? (d['thc'] as num).toDouble() : null,
      cbn: (d['cbn'] is num) ? (d['cbn'] as num).toDouble() : null,
      enabled: d['enabled'] == true,
      heroAiPath: d['heroAiPath']?.toString(),
      heroAiUrl: d['heroAiUrl']?.toString(),
      artVersion: (d['artVersion'] is int) ? d['artVersion'] : 0,
      updatedAt: d['updatedAt'] is Timestamp ? d['updatedAt'] : null,
    );
  }

  /// ✅ Construct from generic Map (local or cache use)
  factory Edible.fromMap(String id, Map<String, dynamic> d) {
    return Edible(
      id: id,
      name: (d['name'] ?? '').toString(),
      brand: d['brand']?.toString(),
      form: d['form']?.toString(),
      flavor: List<String>.from(d['flavor'] ?? []),
      thc: (d['thc'] is num) ? (d['thc'] as num).toDouble() : null,
      cbn: (d['cbn'] is num) ? (d['cbn'] as num).toDouble() : null,
      enabled: d['enabled'] == true,
      heroAiPath: d['heroAiPath']?.toString(),
      heroAiUrl: d['heroAiUrl']?.toString(),
      artVersion: (d['artVersion'] is int) ? d['artVersion'] : 0,
      updatedAt: d['updatedAt'] is Timestamp ? d['updatedAt'] : null,
    );
  }

  /// ✅ For upload or cache serialization
  Map<String, dynamic> toMap() => {
        'name': name,
        'brand': brand,
        'form': form,
        'flavor': flavor,
        'thc': thc,
        'cbn': cbn,
        'enabled': enabled,
        'heroAiPath': heroAiPath,
        'heroAiUrl': heroAiUrl,
        'artVersion': artVersion,
        'updatedAt': updatedAt,
      };
}
