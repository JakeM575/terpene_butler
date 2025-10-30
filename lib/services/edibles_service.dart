import 'package:cloud_firestore/cloud_firestore.dart';

class Edible {
  final String id;
  final String name;                 // required non-empty
  final String? brand;
  final String? form;                // stored lowercase (e.g., "gummy")
  final List<String> flavor;         // lowercase values
  final double? thc;                 // % or mg — you decide; normalized to double
  final double? cbn;
  final bool enabled;
  final String? heroAiPath;
  final String? heroAiUrl;
  final int artVersion;
  final DateTime? updatedAt;         // app-layer DateTime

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

  // ------------ Factory helpers ------------

  /// Safe number coercion (int/double/string -> double?)
  static double? _numToDouble(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    if (v is String) {
      final t = v.trim();
      if (t.isEmpty) return null;
      return double.tryParse(t);
    }
    return null;
    // Option: log unexpected types
  }

  static int _numToInt(dynamic v, {int fallback = 0}) {
    if (v is int) return v;
    if (v is double) return v.toInt();
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? fallback;
    return fallback;
  }

  static DateTime? _tsToDate(dynamic v) {
    if (v is Timestamp) return v.toDate();
    if (v is DateTime) return v;
    return null;
  }

  static List<String> _toLcStringList(dynamic v) {
    if (v is Iterable) {
      return v
          .map((e) => e?.toString() ?? '')
          .where((s) => s.isNotEmpty)
          .map((s) => s.toLowerCase().trim())
          .toList(growable: false);
    }
    return const [];
  }

  static String? _toLcStringOrNull(dynamic v) {
    if (v == null) return null;
    final s = v.toString().trim();
    if (s.isEmpty) return null;
    return s.toLowerCase();
  }

  /// ✅ Construct from Firestore document
  factory Edible.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};

    final name = (d['name'] ?? '').toString().trim();
    return Edible(
      id: doc.id,
      name: name.isEmpty ? 'Untitled' : name, // never blank
      brand: d['brand']?.toString(),
      form: _toLcStringOrNull(d['form']),
      flavor: _toLcStringList(d['flavor']),
      thc: _numToDouble(d['thc']),
      cbn: _numToDouble(d['cbn']),
      enabled: d['enabled'] == true,
      heroAiPath: d['heroAiPath']?.toString(),
      heroAiUrl: d['heroAiUrl']?.toString(),
      artVersion: _numToInt(d['artVersion']),
      updatedAt: _tsToDate(d['updatedAt']),
    );
  }

  /// ✅ Construct from generic Map (local or cache use)
  factory Edible.fromMap(String id, Map<String, dynamic> d) {
    final name = (d['name'] ?? '').toString().trim();
    return Edible(
      id: id,
      name: name.isEmpty ? 'Untitled' : name,
      brand: d['brand']?.toString(),
      form: _toLcStringOrNull(d['form']),
      flavor: _toLcStringList(d['flavor']),
      thc: _numToDouble(d['thc']),
      cbn: _numToDouble(d['cbn']),
      enabled: d['enabled'] == true,
      heroAiPath: d['heroAiPath']?.toString(),
      heroAiUrl: d['heroAiUrl']?.toString(),
      artVersion: _numToInt(d['artVersion']),
      updatedAt: _tsToDate(d['updatedAt']),
    );
  }

  /// ✅ For upload or cache serialization (Firestore-friendly)
  Map<String, dynamic> toMap() => {
        'name': name,
        'brand': brand,
        'form': form,                         // already lowercase
        'flavor': flavor,                     // lowercase list
        'thc': thc,
        'cbn': cbn,
        'enabled': enabled,
        'heroAiPath': heroAiPath,
        'heroAiUrl': heroAiUrl,
        'artVersion': artVersion,
        'updatedAt': updatedAt != null ? Timestamp.fromDate(updatedAt!) : null,
      }..removeWhere((_, v) => v == null);

  // ------------ QoL ------------

  Edible copyWith({
    String? id,
    String? name,
    String? brand,
    String? form,
    List<String>? flavor,
    double? thc,
    double? cbn,
    bool? enabled,
    String? heroAiPath,
    String? heroAiUrl,
    int? artVersion,
    DateTime? updatedAt,
  }) {
    return Edible(
      id: id ?? this.id,
      name: name ?? this.name,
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
    );
  }

  @override
  String toString() =>
      'Edible($id, $name, form=$form, flavor=$flavor, thc=$thc, enabled=$enabled, art=$artVersion)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Edible &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          brand == other.brand &&
          form == other.form &&
          _listEq(flavor, other.flavor) &&
          thc == other.thc &&
          cbn == other.cbn &&
          enabled == other.enabled &&
          heroAiPath == other.heroAiPath &&
          heroAiUrl == other.heroAiUrl &&
          artVersion == other.artVersion &&
          updatedAt == other.updatedAt;

  @override
  int get hashCode =>
      Object.hash(id, name, brand, form, Object.hashAll(flavor), thc, cbn, enabled,
          heroAiPath, heroAiUrl, artVersion, updatedAt);

  static bool _listEq(List a, List b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
