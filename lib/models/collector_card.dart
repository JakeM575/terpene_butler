// lib/models/collector_card.dart
import 'package:cloud_firestore/cloud_firestore.dart';

class CollectorCard {
  final String id;            // doc id, e.g. "linalool"
  final String name;          // display name
  final String terpene;       // e.g. "Linalool"
  final String rarity;        // 'epic' | 'rare' | 'regular'
  final int totalSupply;      // e.g. 250 (supports old 'total_supply')
  final int version;          // cache-buster integer (a.k.a. artVersion)
  final String frontPath;     // 'cards/public/linalool/.../front.png'
  final String backPath;      // 'cards/public/linalool/.../back.png'
  final bool enabled;         // card visible?
  final String dropStatus;    // 'teaser' | 'live' | etc.

  const CollectorCard({
    required this.id,
    required this.name,
    required this.terpene,
    required this.rarity,
    required this.totalSupply,
    required this.version,
    required this.frontPath,
    required this.backPath,
    required this.enabled,
    required this.dropStatus,
  });

  // ────────────────────────────────────────────────────────────────
  // Helpers
  static int _asInt(dynamic v, [int def = 0]) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? def;
    return def;
  }

  static bool _asBool(dynamic v, [bool def = false]) {
    if (v is bool) return v;
    if (v is String) {
      final s = v.toLowerCase().trim();
      if (s == 'true' || s == '1' || s == 'yes') return true;
      if (s == 'false' || s == '0' || s == 'no') return false;
    }
    if (v is num) return v != 0;
    return def;
  }

  static String _asString(dynamic v) => (v ?? '').toString().trim();

  /// Converts a legacy Firebase download URL to a storage path if possible.
  static String _pathFromLegacyUrl(String url) {
    final u = url.trim();
    if (u.isEmpty) return '';
    // Works for both firebasestorage.googleapis.com and *.firebasestorage.app
    final parts = u.split('/o/');
    if (parts.length < 2) return '';
    final encoded = parts[1].split('?').first; // e.g., cards%2Fpublic%2F...%2Ffront.png
    return Uri.decodeComponent(encoded);       // e.g., cards/public/.../front.png
  }

  // ────────────────────────────────────────────────────────────────
  // Factories

  /// Reads both the **new durable** shape and the **legacy** URL shape.
  /// Priority:
  /// 1) frontPath/backPath + version (new)
  /// 2) legacy art.front_url/back_url (version defaults to 1)
  factory CollectorCard.fromFirestore(String id, Map<String, dynamic> d) {
    // Support both totalSupply and total_supply
    final totalSupply = _asInt(d['totalSupply'] ?? d['total_supply'] ?? 0);

    // Durable fields (preferred)
    final frontPath = _asString(d['frontPath']);
    final backPath  = _asString(d['backPath']);
    final version   = _asInt(d['version'] ?? 1, 1);

    // Legacy nested URLs (only used if paths missing)
    final legacyFrontUrl = _asString(d['art']?['front_url']);
    final legacyBackUrl  = _asString(d['art']?['back_url']);

    final resolvedFront = frontPath.isNotEmpty ? frontPath : _pathFromLegacyUrl(legacyFrontUrl);
    final resolvedBack  = backPath.isNotEmpty  ? backPath  : _pathFromLegacyUrl(legacyBackUrl);

    return CollectorCard(
      id: id,
      name: _asString(d['name']).isNotEmpty ? _asString(d['name']) : id,
      terpene: _asString(d['terpene']),
      rarity: _asString(d['rarity']).isNotEmpty ? _asString(d['rarity']) : 'regular',
      totalSupply: totalSupply,
      version: (resolvedFront.isNotEmpty && resolvedBack.isNotEmpty) ? version : 1, // legacy default
      frontPath: resolvedFront,
      backPath: resolvedBack,
      // Default to true if missing — prevents hidden cards due to absent field.
      enabled: d.containsKey('enabled') ? _asBool(d['enabled']) : true,
      dropStatus: _asString(d['drop_status'] ?? d['dropStatus']).isNotEmpty
          ? _asString(d['drop_status'] ?? d['dropStatus'])
          : 'teaser',
    );
  }

  factory CollectorCard.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> snap) {
    return CollectorCard.fromFirestore(snap.id, snap.data() ?? const {});
  }

  Map<String, Object?> toMap() => {
        'name': name,
        'terpene': terpene,
        'rarity': rarity,
        'totalSupply': totalSupply,
        'version': version,
        'frontPath': frontPath,
        'backPath': backPath,
        'enabled': enabled,
        'drop_status': dropStatus,
      };

  // ────────────────────────────────────────────────────────────────
  // Convenience

  bool get hasArt => frontPath.isNotEmpty && backPath.isNotEmpty;

  /// For quick access patterns if you build full URLs elsewhere.
  List<String> get paths => [frontPath, backPath];

  CollectorCard copyWith({
    String? id,
    String? name,
    String? terpene,
    String? rarity,
    int? totalSupply,
    int? version,
    String? frontPath,
    String? backPath,
    bool? enabled,
    String? dropStatus,
  }) {
    return CollectorCard(
      id: id ?? this.id,
      name: name ?? this.name,
      terpene: terpene ?? this.terpene,
      rarity: rarity ?? this.rarity,
      totalSupply: totalSupply ?? this.totalSupply,
      version: version ?? this.version,
      frontPath: frontPath ?? this.frontPath,
      backPath: backPath ?? this.backPath,
      enabled: enabled ?? this.enabled,
      dropStatus: dropStatus ?? this.dropStatus,
    );
  }

  @override
  String toString() =>
      'CollectorCard(id=$id, name=$name, terpene=$terpene, rarity=$rarity, total=$totalSupply, v=$version, enabled=$enabled, drop=$dropStatus)';
}
