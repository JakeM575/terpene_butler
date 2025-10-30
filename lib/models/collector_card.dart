class CollectorCard {
  final String id;            // doc id, e.g. "linalool"
  final String name;          // display name
  final String terpene;       // e.g. "Linalool"
  final String rarity;        // 'epic' | 'rare' | 'regular'
  final int totalSupply;      // e.g. 250 (supports old 'total_supply')
  final int version;          // cache-buster integer
  final String frontPath;     // 'cards/linalool_front.jpg'
  final String backPath;      // 'cards/linalool_back.jpg'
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

  /// Reads both the **new durable** shape and the **legacy** URL shape.
  /// Priority order:
  ///   - frontPath/backPath + version (new)
  ///   - fall back to nested art.front_url/back_url (legacy) with version=1
  factory CollectorCard.fromFirestore(String id, Map<String, dynamic> d) {
    // Robust int parsing (in case data was saved as num or string)
    int asInt(dynamic v, [int def = 0]) {
      if (v is int) return v;
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v) ?? def;
      return def;
    }

    // Support both totalSupply and total_supply
    final totalSupply =
        asInt(d['totalSupply'] ?? d['total_supply'] ?? 0);

    // Durable fields (preferred)
    final frontPath = (d['frontPath'] ?? '') as String;
    final backPath  = (d['backPath']  ?? '') as String;
    final version   = asInt(d['version'] ?? 1, 1);

    // Legacy nested URLs (only used if paths missing)
    final legacyFrontUrl = (d['art']?['front_url'] ?? '') as String;
    final legacyBackUrl  = (d['art']?['back_url']  ?? '') as String;

    return CollectorCard(
      id: id,
      name: (d['name'] ?? id) as String,
      terpene: (d['terpene'] ?? '') as String,
      rarity: (d['rarity'] ?? 'regular') as String,
      totalSupply: totalSupply,
      version: (frontPath.isNotEmpty && backPath.isNotEmpty)
          ? version
          : 1, // legacy docs default to 1
      frontPath: frontPath.isNotEmpty
          ? frontPath
          : _pathFromLegacyUrl(legacyFrontUrl), // attempt recovery
      backPath: backPath.isNotEmpty
          ? backPath
          : _pathFromLegacyUrl(legacyBackUrl),
      enabled: d['enabled'] == true,
      dropStatus: (d['drop_status'] ?? d['dropStatus'] ?? 'teaser') as String,
    );
  }

  /// Converts a legacy download URL to a storage path if possible, else ''.
  static String _pathFromLegacyUrl(String url) {
    if (url.isEmpty) return '';
    final parts = url.split('/o/');
    if (parts.length < 2) return '';
    final encoded = parts[1].split('?').first; // cards%2Flinalool_front.jpg
    return Uri.decodeComponent(encoded);       // cards/linalool_front.jpg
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
}
