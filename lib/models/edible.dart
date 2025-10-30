import 'package:cloud_firestore/cloud_firestore.dart';

class Edible {
  final String id;
  final String name;
  final String? nameLc;                 // for stable sorting
  final String? brand;
  final String? form;                   // consider enum later
  final List<String> flavor;            // normalized lowercase, unique
  final double? thc;
  final double? cbn;
  final bool enabled;
  final String? heroAiPath;
  final String? heroAiUrl;
  final int artVersion;
  final Timestamp? updatedAt;
  final Timestamp? createdAt;           // freshness fallback
  final DocumentReference<Map<String, dynamic>>? ref;

  const Edible({
    required this.id,
    required this.name,
    this.nameLc,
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
    this.createdAt,
    this.ref,
  });

  /// Normalize a dynamic list to lowercase, unique strings.
  static List<String> _normStrList(dynamic v) {
    final out = <String>[];
    if (v is Iterable) {
      final seen = <String>{};
      for (final e in v) {
        final s = e?.toString().trim().toLowerCase();
        if (s != null && s.isNotEmpty && seen.add(s)) out.add(s);
      }
    }
    return out;
  }

  static double? _numToDouble(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) {
      final p = double.tryParse(v);
      return p;
    }
    return null;
  }

  factory Edible.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return Edible(
      id: doc.id,
      ref: doc.reference,
      name: (d['name'] ?? '').toString(),
      nameLc: (d['name_lc'] as String?)?.trim(),
      brand: d['brand']?.toString(),
      form: d['form']?.toString(),
      flavor: _normStrList(d['flavor']),
      thc: _numToDouble(d['thc']),
      cbn: _numToDouble(d['cbn']),
      enabled: d['enabled'] == true,
      heroAiPath: (d['heroAiPath'] as String?)?.trim(),
      heroAiUrl: (d['heroAiUrl'] as String?)?.trim(),
      artVersion: (d['artVersion'] is int) ? d['artVersion'] as int : 0,
      updatedAt: d['updatedAt'] is Timestamp ? d['updatedAt'] as Timestamp : null,
      createdAt: d['createdAt'] is Timestamp ? d['createdAt'] as Timestamp : null,
    );
  }

  factory Edible.fromMap(String id, Map<String, dynamic> d,
      {DocumentReference<Map<String, dynamic>>? ref}) {
    return Edible(
      id: id,
      ref: ref,
      name: (d['name'] ?? '').toString(),
      nameLc: (d['name_lc'] as String?)?.trim(),
      brand: d['brand']?.toString(),
      form: d['form']?.toString(),
      flavor: _normStrList(d['flavor']),
      thc: _numToDouble(d['thc']),
      cbn: _numToDouble(d['cbn']),
      enabled: d['enabled'] == true,
      heroAiPath: (d['heroAiPath'] as String?)?.trim(),
      heroAiUrl: (d['heroAiUrl'] as String?)?.trim(),
      artVersion: (d['artVersion'] is int) ? d['artVersion'] as int : 0,
      updatedAt: d['updatedAt'] is Timestamp ? d['updatedAt'] as Timestamp : null,
      createdAt: d['createdAt'] is Timestamp ? d['createdAt'] as Timestamp : null,
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        if (nameLc != null) 'name_lc': nameLc,
        'brand': brand,
        'form': form,
        'flavor': flavor,                 // already normalized
        'thc': thc,
        'cbn': cbn,
        'enabled': enabled,
        'heroAiPath': heroAiPath,
        'heroAiUrl': heroAiUrl,
        'artVersion': artVersion,
        'updatedAt': updatedAt,
        'createdAt': createdAt,
      };

  Edible copyWith({
    String? id,
    String? name,
    String? nameLc,
    String? brand,
    String? form,
    List<String>? flavor,
    double? thc,
    double? cbn,
    bool? enabled,
    String? heroAiPath,
    String? heroAiUrl,
    int? artVersion,
    Timestamp? updatedAt,
    Timestamp? createdAt,
    DocumentReference<Map<String, dynamic>>? ref,
  }) {
    return Edible(
      id: id ?? this.id,
      name: name ?? this.name,
      nameLc: nameLc ?? this.nameLc,
      brand: brand ?? this.brand,
      form: form ?? this.form,
      flavor: flavor ?? this.flavor,
      thc: thc ?? this.thc,
      cbn: cbn ?? this.cbn,
      enabled: enabled ?? this.enabled,
      heroAiPath: heroAiPath ?? this.heroAiPath,
      heroAiUrl: heroAiUrl ?? this.heroAiUrl,
      artVersion: artVersion ?? this.artVersion,
      updatedAt: updatedAt ?? this.updatedAt,
      createdAt: createdAt ?? this.createdAt,
      ref: ref ?? this.ref,
    );
  }
}
