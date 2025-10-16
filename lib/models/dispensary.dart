// lib/models/dispensary.dart

class Dispensary {
  final String id;
  final String name;
  final String address;
  final double? lat;
  final double? lng;
  final String? phone;
  /// Store homepage (brand site), if any.
  final String? website;
  /// Direct provider menu URL (e.g., Dutchie/Jane/Leafly/Weedmaps).
  final String? menuUrl;
  /// 'dutchie' | 'jane' | 'leafly' | 'weedmaps' | null
  final String? menuProvider;
  final Map<String, dynamic> meta;

  const Dispensary({
    required this.id,
    required this.name,
    required this.address,
    this.lat,
    this.lng,
    this.phone,
    this.website,
    this.menuUrl,
    this.menuProvider,
    this.meta = const {},
  });

  /// Create from a Firestore/JSON map. Pass the document id separately.
  factory Dispensary.fromMap(Map<String, dynamic> data, String id) {
    return Dispensary(
      id: id,
      name: (data['name'] ?? '').toString(),
      address: (data['address'] ?? '').toString(),
      lat: (data['lat'] is num) ? (data['lat'] as num).toDouble() : null,
      lng: (data['lng'] is num) ? (data['lng'] as num).toDouble() : null,
      phone: _asNullableString(data['phone']),
      website: _asNullableString(data['website']),
      menuUrl: _asNullableString(data['menuUrl']),
      menuProvider: _asNullableString(data['menuProvider']),
      meta: (data['meta'] is Map<String, dynamic>)
          ? (data['meta'] as Map<String, dynamic>)
          : <String, dynamic>{},
    );
  }

  /// Serialize to a Firestore/JSON map.
  Map<String, dynamic> toMap() => {
        'name': name,
        'address': address,
        if (lat != null) 'lat': lat,
        if (lng != null) 'lng': lng,
        if (phone != null && phone!.trim().isNotEmpty) 'phone': phone,
        if (website != null && website!.trim().isNotEmpty) 'website': website,
        if (menuUrl != null && menuUrl!.trim().isNotEmpty) 'menuUrl': menuUrl,
        if (menuProvider != null && menuProvider!.trim().isNotEmpty)
          'menuProvider': menuProvider,
        if (meta.isNotEmpty) 'meta': meta,
      };

  Dispensary copyWith({
    String? id,
    String? name,
    String? address,
    double? lat,
    double? lng,
    String? phone,
    String? website,
    String? menuUrl,
    String? menuProvider,
    Map<String, dynamic>? meta,
  }) {
    return Dispensary(
      id: id ?? this.id,
      name: name ?? this.name,
      address: address ?? this.address,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      phone: phone ?? this.phone,
      website: website ?? this.website,
      menuUrl: menuUrl ?? this.menuUrl,
      menuProvider: menuProvider ?? this.menuProvider,
      meta: meta ?? this.meta,
    );
  }
}

String? _asNullableString(dynamic v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty ? null : s;
}

class MenuItem {
  final String sku;
  final String name;
  final String brand;
  final String category; // flower | pre-roll | vape | edible | ...
  final String type;     // sativa | indica | hybrid | unknown
  final num? price;
  final bool inStock;
  final num? thcPct;
  final List<String> terpenes;

  const MenuItem({
    required this.sku,
    required this.name,
    this.brand = '',
    this.category = 'flower',
    this.type = 'unknown',
    this.price,
    required this.inStock,
    this.thcPct,
    this.terpenes = const [],
  });

  factory MenuItem.fromMap(Map<String, dynamic> m) {
    return MenuItem(
      sku: (m['sku'] ?? '').toString(),
      name: (m['name'] ?? '').toString(),
      brand: (m['brand'] ?? '').toString(),
      category: (m['category'] ?? 'flower').toString(),
      type: (m['type'] ?? 'unknown').toString(),
      price: m['price'] as num?,
      inStock: (m['inStock'] is bool) ? m['inStock'] as bool : true,
      thcPct: m['thcPct'] as num?,
      terpenes: (m['terpenes'] is List)
          ? List<String>.from((m['terpenes'] as List).map((e) => e.toString()))
          : const <String>[],
    );
  }

  Map<String, dynamic> toMap() => {
        'sku': sku,
        'name': name,
        if (brand.isNotEmpty) 'brand': brand,
        'category': category,
        'type': type,
        if (price != null) 'price': price,
        'inStock': inStock,
        if (thcPct != null) 'thcPct': thcPct,
        if (terpenes.isNotEmpty) 'terpenes': terpenes,
      };
}
