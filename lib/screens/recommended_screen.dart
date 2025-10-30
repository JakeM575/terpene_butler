// lib/screens/recommended_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

import '../services/strain_repository.dart';  // 🔗 live Firestore + local enrichment

class RecommendedScreen extends StatefulWidget {
  const RecommendedScreen({super.key});

  @override
  State<RecommendedScreen> createState() => _RecommendedScreenState();
}

class _RecommendedScreenState extends State<RecommendedScreen> {
  static const gold = Color(0xFFC5A253);

  List<String> selectedFlavors = [];
  List<String> selectedTerpenes = [];
  List<Map<String, dynamic>> recommendedStrains = [];

  // ---------- Tunable weights ----------
  static const double _W_RATING   = 2.0;  // each star adds 2.0
  static const double _W_FAVORITE = 6.0;  // strong boost if already favorited
  static const double _W_RECENT   = 2.5;  // modest bump if recently viewed
  static const double _W_TERPENE  = 1.2;  // per matched terpene
  static const double _W_FLAVOR   = 0.8;  // per matched flavor

  @override
  void initState() {
    super.initState();
    _loadMemoryAndScore();
  }

  // ---------- Helpers ----------
  double _asDouble(dynamic v, [double fallback = 0.0]) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? fallback;
    return fallback;
  }

  String _sidFor(Map<String, dynamic> s) {
    final raw = (s['id'] ?? s['name'] ?? '').toString();
    return raw
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), '_')
        .replaceAll(RegExp(r'[^a-z0-9_]+'), '');
  }

  bool _hasImage(Map<String, dynamic> s) {
    final img = (s['image'] ?? '').toString();
    return (s['hasImage'] == true) || img.startsWith('http') || img.isNotEmpty;
  }

  Widget _placeholderThumb(String name, {double w = 100, double h = 100}) {
    return Container(
      width: w,
      height: h,
      decoration: const BoxDecoration(
        color: Colors.black,
        image: DecorationImage(
          image: AssetImage('assets/images/monogram_leaf_only_dark.png'),
          fit: BoxFit.cover,
          opacity: 0.25,
        ),
      ),
      alignment: Alignment.bottomLeft,
      padding: const EdgeInsets.all(8),
      child: Text(
        name,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: gold,
          fontFamily: 'PlayfairDisplay',
          fontWeight: FontWeight.w700,
          fontSize: 12,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  Widget _thumb(Map<String, dynamic> s, {double w = 100, double h = 100}) {
    final name = (s['name'] ?? '').toString();
    final raw  = (s['image'] ?? '').toString().trim();

    final isUrl       = raw.startsWith('http');
    final isAssetPath = raw.startsWith('assets/'); // already a full asset path
    final assetPath   = isAssetPath ? raw : 'assets/images/strains/$raw';

    final has = _hasImage(s) && raw.isNotEmpty;
    if (!has) return _placeholderThumb(name, w: w, h: h);

    // Use a non-generic ImageProvider so both branches are compatible.
    final ImageProvider provider = isUrl
        ? NetworkImage(raw)
        : AssetImage(assetPath) as ImageProvider;

    return Image(
      image: provider,
      width: w,
      height: h,
      fit: BoxFit.cover,
      errorBuilder: (context, _, __) => _placeholderThumb(name, w: w, h: h),
      loadingBuilder: (context, child, progress) =>
          progress == null ? child : _placeholderThumb(name, w: w, h: h),
    );
  }

  String _commaList(dynamic v) {
    if (v is List) {
      return v.map((e) => e.toString()).where((e) => e.isNotEmpty).join(', ');
    }
    return (v ?? '').toString();
  }

  String buildAutoDescription(Map<String, dynamic> data) {
    final name = (data['name'] ?? 'This strain').toString();
    final type = (data['type'] ?? '').toString().toLowerCase();
    final terps =
        (data['terpenes'] as List?)?.cast<String>() ?? const <String>[];

    final typeLine = type.contains('indica')
        ? 'an indica-leaning cultivar'
        : type.contains('sativa')
            ? 'a sativa-forward cultivar'
            : 'a balanced hybrid';

    final terpLine = terps.isEmpty
        ? 'with a balanced terpene profile.'
        : 'featuring ${terps.take(3).join(', ')}.';

    return '$name is $typeLine $terpLine';
  }

  // ---------- Load (live) + score ----------
  Future<void> _loadMemoryAndScore() async {
    final prefs = await SharedPreferences.getInstance();

    final flavors = prefs.getStringList('selected_flavors') ?? [];
    final terpenes = prefs.getStringList('selected_terpenes') ?? [];

    // Ratings
    final rawRatings = prefs.getString('strain_ratings');
    final Map<String, double> ratings = {};
    if (rawRatings != null && rawRatings.isNotEmpty) {
      try {
        final Map<String, dynamic> m = json.decode(rawRatings);
        m.forEach((k, v) {
          final num? n = v is num ? v : num.tryParse(v.toString());
          if (n != null) ratings[k] = n.toDouble();
        });
      } catch (_) {}
    }

    // Favorites
    final rawFavorites = prefs.getString('favorites');
    final Set<String> favoriteKeys = {};
    if (rawFavorites != null && rawFavorites.isNotEmpty) {
      try {
        final List list = json.decode(rawFavorites);
        for (final e in list) {
          final map = Map<String, dynamic>.from(e as Map);
          final name = (map['name'] ?? '').toString();
          final id = _sidFor(map);
          if (name.isNotEmpty) favoriteKeys.add(name);
          if (id.isNotEmpty) favoriteKeys.add(id);
        }
      } catch (_) {}
    }

    // Recently viewed
    final rawRecent = prefs.getString('recently_viewed_strains');
    final Set<String> recentKeys = {};
    if (rawRecent != null && rawRecent.isNotEmpty) {
      try {
        final List list = json.decode(rawRecent);
        for (final e in list) {
          final map = Map<String, dynamic>.from(e as Map);
          final name = (map['name'] ?? '').toString();
          final id = _sidFor(map);
          if (name.isNotEmpty) recentKeys.add(name);
          if (id.isNotEmpty) recentKeys.add(id);
        }
      } catch (_) {}
    }

    // 🔗 Fetch live strains from Firestore (merged + enriched)
    final live = await StrainRepository.i.fetchMerged(
      terpenes: terpenes, // optional prefilter
      limit: 300,
    );

    // Score over live list
    final ranked = _scoreOver(
      liveList: live,
      flavors: flavors,
      terpenes: terpenes,
      ratings: ratings,
      favoriteKeys: favoriteKeys,
      recentKeys: recentKeys,
    );

    if (!mounted) return;
    setState(() {
      selectedFlavors = flavors;
      selectedTerpenes = terpenes;
      recommendedStrains = ranked;
    });
  }

  List<Map<String, dynamic>> _scoreOver({
    required List<Map<String, dynamic>> liveList,
    required List<String> flavors,
    required List<String> terpenes,
    required Map<String, double> ratings,
    required Set<String> favoriteKeys,
    required Set<String> recentKeys,
  }) {
    final seen = <String>{};
    final results = <Map<String, dynamic>>[];

    for (final raw in liveList) {
      final s = Map<String, dynamic>.from(raw);
      final sid = _sidFor(s);
      if (sid.isEmpty || seen.contains(sid)) continue;
      seen.add(sid);

      final name = (s['name'] ?? '').toString();
      final strainTerpenes = List<String>.from(s['terpenes'] ?? const []);
      final strainFlavors  = List<String>.from(s['flavors']  ?? const []);

      double score = 0;

      for (final t in terpenes) {
        if (strainTerpenes.contains(t)) score += _W_TERPENE;
      }
      for (final f in flavors) {
        if (strainFlavors.contains(f)) score += _W_FLAVOR;
      }

      final r = ratings[sid] ?? ratings[name];
      if (r != null) score += r * _W_RATING;

      if (favoriteKeys.contains(sid) || favoriteKeys.contains(name)) score += _W_FAVORITE;
      if (recentKeys.contains(sid)   || recentKeys.contains(name))   score += _W_RECENT;

      if (score > 0) {
        results.add({
          'id': sid,
          ...s,
          'score': score,
          'name': name.isNotEmpty ? name : 'Unnamed Strain',
          'type': s['type'] ?? 'Unknown Type',
          'image': (s['image'] ?? '').toString(), // URL or asset or empty
          'hasImage': s['hasImage'] == true || ((s['image'] ?? '').toString().isNotEmpty),
          'description': (s['description'] ?? '').toString(),
          'terpenes': strainTerpenes,
          'flavors': strainFlavors,
        });
      }
    }

    // Stable sort: score desc → hasImage desc → popularity desc → name asc
    results.sort((a, b) {
      final sCmp = _asDouble(b['score']).compareTo(_asDouble(a['score']));
      if (sCmp != 0) return sCmp;

      final imgCmp = (b['hasImage'] == true ? 1 : 0) - (a['hasImage'] == true ? 1 : 0);
      if (imgCmp != 0) return imgCmp;

      final popA = (a['popularity'] is num) ? (a['popularity'] as num).toInt() : 0;
      final popB = (b['popularity'] is num) ? (b['popularity'] as num).toInt() : 0;
      final popCmp = popB.compareTo(popA);
      if (popCmp != 0) return popCmp;

      return (a['name'] ?? '').toString().compareTo((b['name'] ?? '').toString());
    });

    return results;
  }

  String _getMatchBreakdown(Map<String, dynamic> strain) {
    final matchTerps = selectedTerpenes
        .where((t) => (strain['terpenes'] as List?)?.contains(t) ?? false)
        .toList();
    final matchFlavs = selectedFlavors
        .where((f) => (strain['flavors'] as List?)?.contains(f) ?? false)
        .toList();
    final matches = [...matchTerps, ...matchFlavs];
    return matches.isNotEmpty ? matches.join(', ') : 'your profile preferences';
  }

  Future<void> _refresh() => _loadMemoryAndScore();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text(
          'Recommended For You',
          style: TextStyle(
            fontFamily: 'PlayfairDisplay',
            fontSize: 20,
            color: gold,
          ),
        ),
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: gold),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.favorite_border, color: gold),
            onPressed: () => Navigator.pushNamed(context, '/favorites'),
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/images/monogram_leaf_only_dark.png'),
            fit: BoxFit.cover,
            opacity: 0.34,
          ),
        ),
        child: recommendedStrains.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'No recommendations yet.\nTry selecting some flavors or terpenes!',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'PlayfairDisplay',
                          fontSize: 16,
                          color: Colors.white70,
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: () => Navigator.pushNamed(context, '/explore_effects'),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: gold),
                          foregroundColor: gold,
                        ),
                        child: const Text('Edit Effects'),
                      ),
                    ],
                  ),
                ),
              )
            : RefreshIndicator(
                color: gold,
                backgroundColor: Colors.black,
                onRefresh: _refresh,
                child: ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  itemCount: recommendedStrains.length,
                  itemBuilder: (context, index) {
                    final strain = recommendedStrains[index];

                    return GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        Navigator.pushNamed(
                          context,
                          '/strain_detail',
                          arguments: strain,
                        );
                      },
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade900,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: gold.withOpacity(0.5)),
                          boxShadow: [
                            BoxShadow(
                              color: gold.withOpacity(0.25),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: _thumb(strain, w: 100, h: 100),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          (strain['name'] ?? 'Unnamed Strain').toString(),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.white,
                                            fontFamily: 'PlayfairDisplay',
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          (strain['type'] ?? '').toString(),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            color: Colors.white70,
                                            fontFamily: 'PlayfairDisplay',
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'Match Score: ${_asDouble(strain['score']).toStringAsFixed(1)}',
                                          style: const TextStyle(
                                            fontSize: 13,
                                            color: gold,
                                            fontFamily: 'PlayfairDisplay',
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'Why this strain? Matched on: ${_getMatchBreakdown(strain)}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: Colors.white60,
                                  fontFamily: 'PlayfairDisplay',
                                ),
                              ),
                              // (optional) show a one-liner if you want copy beneath:
                              // const SizedBox(height: 6),
                              // Text(
                              //   (strain['description'] as String).trim().isNotEmpty
                              //       ? (strain['description'] as String)
                              //       : buildAutoDescription(strain),
                              //   maxLines: 2,
                              //   overflow: TextOverflow.ellipsis,
                              //   style: const TextStyle(
                              //     fontSize: 12,
                              //     color: Colors.white54,
                              //     fontFamily: 'PlayfairDisplay',
                              //   ),
                              // ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
      ),
    );
  }
}
