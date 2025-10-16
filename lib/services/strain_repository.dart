// lib/services/strain_repository.dart
import 'package:cloud_firestore/cloud_firestore.dart';

// Enrich results with your curated local data (asset images, copy, lists)
import 'package:terpene_butler/models/strain_data.dart' as local;

class StrainRepository {
  StrainRepository._();
  static final i = StrainRepository._();
  final _db = FirebaseFirestore.instance;

  /// If your curated docs live in a separate collection, set this to that name.
  /// If everything is in one place, keep both to 'strains' (merge will be a no-op).
  static const String seedCol = 'strains';
  static const String curatedCol = 'strains'; // change to 'curated_strains' if you split

  // ------------------------ Public API ------------------------

  /// Fetch strains by optional [terpenes] and/or [effects] and merge seed + curated.
  /// Then enrich each result from local.strainData (images, descriptions, lists).
  Future<List<Map<String, dynamic>>> fetchMerged({
    List<String> terpenes = const [],
    List<String> effects = const [], // currently unused in queries; kept for future
    int limit = 60,
  }) async {
    // --- Seed query ---
    final seed = await _fetch(seedCol, terpenes: terpenes, limit: limit);

    // --- Curated query (same filter) ---
    final curated = await _fetch(curatedCol, terpenes: terpenes, limit: limit);

    // --- Merge (curated overrides seed by id) ---
    final merged = <String, Map<String, dynamic>>{};
    for (final m in seed) {
      merged[_sid(m)] = Map<String, dynamic>.from(m);
    }
    for (final m in curated) {
      final id = _sid(m);
      merged[id] = {
        ...?merged[id],
        ...m,
      };
    }

    // --- Enrich from local curated data & normalize for UI ---
    final out = <Map<String, dynamic>>[];
    for (final m in merged.values) {
      final normalized = _normalize(_enrichFromLocal(m));
      out.add(normalized);
    }

    // Stable order: curated first (hasImage true), then by popularity desc, then name
    out.sort((a, b) {
      final hi = (b['hasImage'] == true ? 1 : 0) - (a['hasImage'] == true ? 1 : 0);
      if (hi != 0) return hi;
      final p = (b['popularity'] as int).compareTo(a['popularity'] as int);
      if (p != 0) return p;
      return (a['name'] as String).compareTo(b['name'] as String);
    });

    // Respect limit if both collections produce large sets
    return out.take(limit).toList(growable: false);
  }

  // ------------------------ Firestore fetch ------------------------

  Future<List<Map<String, dynamic>>> _fetch(
    String collection, {
    required List<String> terpenes,
    required int limit,
  }) async {
    Query<Map<String, dynamic>> q =
        _db.collection(collection).limit(limit);

    // Prefer filtered query when terpenes provided
    if (terpenes.isNotEmpty) {
      q = _db.collection(collection)
          .where('terpenes', arrayContainsAny: terpenes)
          .limit(limit);
    } else {
      // fall back to popularity ordering if present
      q = q.orderBy('popularity', descending: true);
    }

    try {
      final snap = await q.get();
      return snap.docs.map((d) {
        final m = d.data();
        // carry doc id if not present
        return {
          'id': m['id'] ?? d.id,
          ...m,
        };
      }).toList();
    } catch (_) {
      // On rules/index hiccups, return empty rather than throwing the UI
      return const <Map<String, dynamic>>[];
    }
  }

  // ------------------------ Enrichment ------------------------

  static String _sid(Map<String, dynamic> m) {
    final s = (m['id'] ?? m['name'] ?? '').toString();
    return s.toLowerCase().replaceAll(RegExp(r'\s+'), '_');
  }

  static Map<String, dynamic>? _findLocalByIdOrName(Map<String, dynamic> m) {
    final id = _sid(m);
    final name = (m['name'] ?? '').toString().trim().toLowerCase();
    for (final s in local.strainData) {
      final sm = s;
      final sid = _sid(sm);
      final sname = (sm['name'] ?? '').toString().trim().toLowerCase();
      if (sid == id || (name.isNotEmpty && name == sname)) {
        return Map<String, dynamic>.from(sm);
      }
    }
    return null;
  }

  /// Fill missing fields from local curated data (asset images, description, lists).
  static Map<String, dynamic> _enrichFromLocal(Map<String, dynamic> mIn) {
    final m = Map<String, dynamic>.from(mIn);
    final loc = _findLocalByIdOrName(m);

    if (loc == null) return m;

    // Only fill when missing/empty or when description is the placeholder string
    String s(dynamic v) => (v ?? '').toString();

    final desc = s(m['description']).trim();
    final isPlaceholder = desc.isNotEmpty &&
        RegExp(r'^no description available\.?$', caseSensitive: false)
            .hasMatch(desc);

    if (s(m['image']).isEmpty) m['image'] = loc['image'] ?? '';
    if (isPlaceholder || s(m['description']).isEmpty) {
      m['description'] = loc['description'] ?? '';
    }

    if (m['terpenes'] is! List || (m['terpenes'] as List).isEmpty) {
      m['terpenes'] = loc['terpenes'] ?? const <String>[];
    }
    if (m['flavors'] is! List || (m['flavors'] as List).isEmpty) {
      m['flavors'] = loc['flavors'] ?? const <String>[];
    }

    // If Firestore doc was missing a name or type, inherit from local
    if (s(m['name']).isEmpty && s(loc['name']).isNotEmpty) {
      m['name'] = loc['name'];
    }
    if (s(m['type']).isEmpty && s(loc['type']).isNotEmpty) {
      m['type'] = loc['type'];
    }

    return m;
  }

  // ------------------------ Normalization for UI ------------------------

  static Map<String, dynamic> _normalize(Map<String, dynamic> mIn) {
    final m = Map<String, dynamic>.from(mIn);

    String s(dynamic v) => (v ?? '').toString();

    final id = _sid(m);
    final name = s(m['name']).isEmpty ? 'Unnamed Strain' : s(m['name']);
    final type = s(m['type']).isEmpty ? 'hybrid' : s(m['type']);

    // Lists
    final effects  = (m['effects']  is List) ? List<String>.from(m['effects'])  : const <String>[];
    final terps    = (m['terpenes'] is List) ? List<String>.from(m['terpenes']) : const <String>[];
    final flavors  = (m['flavors']  is List) ? List<String>.from(m['flavors'])  : const <String>[];

    // Description: treat placeholder as empty (detail screen can autogenerate)
    final rawDesc = s(m['description']).trim();
    final hasRealDesc = rawDesc.isNotEmpty &&
        !RegExp(r'^no description available\.?$', caseSensitive: false)
            .hasMatch(rawDesc);
    final description = hasRealDesc ? rawDesc : '';

    // Image handling: support URL or bundled asset name; compute hasImage
    final img = s(m['image']);
    final hasImage = (m['hasImage'] == true) || img.startsWith('http') || img.isNotEmpty;

    // Popularity (optional)
    final pop = (m['popularity'] is num) ? (m['popularity'] as num).toInt() : 0;

    return {
      'id': id,
      'name': name,
      'type': type,
      'effects': effects,
      'terpenes': terps,
      'flavors': flavors,
      'description': description,
      'image': img,
      'hasImage': hasImage,
      'popularity': pop,
      // keep any extra fields (e.g., your custom ones)
      ...m,
    };
  }
}
