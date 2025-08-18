import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:terpene_butler/data/strain_data.dart';
import 'strain_detail_screen.dart';

class RecommendedScreen extends StatefulWidget {
  const RecommendedScreen({super.key});

  @override
  State<RecommendedScreen> createState() => _RecommendedScreenState();
}

class _RecommendedScreenState extends State<RecommendedScreen> {
  List<String> selectedFlavors = [];
  List<String> selectedTerpenes = [];
  List<Map<String, dynamic>> recommendedStrains = [];

  // ---------- Tunable weights ----------
  static const double _W_RATING = 2.0;   // each star adds 2.0
  static const double _W_FAVORITE = 6.0; // strong boost if already favorited
  static const double _W_RECENT = 2.5;   // modest bump if recently viewed
  static const double _W_TERPENE = 1.2;  // per matched terpene
  static const double _W_FLAVOR = 0.8;   // per matched flavor

  @override
  void initState() {
    super.initState();
    _loadMemoryAndScore();
  }

  // Stable ID generator (matches StrainDetailScreen + Firestore)
  String _sidFor(Map<String, dynamic> s) {
    final raw = (s['id'] ?? s['name'] ?? '').toString();
    return raw
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), '_')
        .replaceAll(RegExp(r'[^a-z0-9_]+'), '');
  }

  Future<void> _loadMemoryAndScore() async {
    final prefs = await SharedPreferences.getInstance();

    // User prefs
    final flavors = prefs.getStringList('selected_flavors') ?? [];
    final terpenes = prefs.getStringList('selected_terpenes') ?? [];

    // Ratings (stored under 'strain_ratings'), keys may be id or legacy name
    final rawRatings = prefs.getString('strain_ratings');
    final Map<String, double> ratings = {};
    if (rawRatings != null && rawRatings.isNotEmpty) {
      try {
        final Map<String, dynamic> m = json.decode(rawRatings);
        m.forEach((k, v) {
          final num? n = v is num ? v : num.tryParse(v.toString());
          if (n != null) ratings[k] = n.toDouble();
        });
      } catch (_) {/* ignore */}
    }

    // Favorites (collect both id and name keys)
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
      } catch (_) {/* ignore */}
    }

    // Recently viewed (collect both id and name keys)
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
      } catch (_) {/* ignore */}
    }

    // Rank all strains
    final ranked = _scoreStrains(
      flavors: flavors,
      terpenes: terpenes,
      ratings: ratings,        // keys may be id or legacy name
      favoriteKeys: favoriteKeys,
      recentKeys: recentKeys,
    );

    setState(() {
      selectedFlavors = flavors;
      selectedTerpenes = terpenes;
      recommendedStrains = ranked;
    });
  }

  List<Map<String, dynamic>> _scoreStrains({
    required List<String> flavors,
    required List<String> terpenes,
    required Map<String, double> ratings,
    required Set<String> favoriteKeys,
    required Set<String> recentKeys,
  }) {
    final List<Map<String, dynamic>> results = [];

    for (final raw in strainData) {
      final s = Map<String, dynamic>.from(raw);
      final sid = _sidFor(s);
      final name = (s['name'] ?? '').toString();

      final strainTerpenes = List<String>.from(s['terpenes'] ?? const []);
      final strainFlavors  = List<String>.from(s['flavors']  ?? const []);

      double score = 0;

      // Matches
      for (final t in terpenes) {
        if (strainTerpenes.contains(t)) score += _W_TERPENE;
      }
      for (final f in flavors) {
        if (strainFlavors.contains(f)) score += _W_FLAVOR;
      }

      // Ratings: prefer ID, fallback to name (legacy local data)
      final r = ratings[sid] ?? ratings[name];
      if (r != null) score += r * _W_RATING;

      // Favorite / Recent boosts: match on id OR name
      if (favoriteKeys.contains(sid) || favoriteKeys.contains(name)) score += _W_FAVORITE;
      if (recentKeys.contains(sid)   || recentKeys.contains(name))   score += _W_RECENT;

      if (score > 0) {
        results.add({
          'id': sid, // ✅ ensure id travels to detail screen
          ...s,
          'score': score,
          'name': name.isNotEmpty ? name : 'Unnamed Strain',
          'type': s['type'] ?? 'Unknown Type',
          'image': s['image'] ?? 'og-kush.jpg',
          'description': s['description'] ?? 'No description available.',
          'terpenes': strainTerpenes,
          'flavors': strainFlavors,
        });
      }
    }

    results.sort((a, b) => ((b['score'] ?? 0.0) as double)
        .compareTo((a['score'] ?? 0.0) as double));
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
    // (Favorites/recent/rating are "invisible boosts", so we don't list them here.)
  }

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
            color: Color(0xFFC5A253),
          ),
        ),
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Color(0xFFC5A253)),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.favorite_border, color: Color(0xFFC5A253)),
            onPressed: () {
              Navigator.pushNamed(context, 'favorites');
            },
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
            ? const Center(
                child: Text(
                  'No recommendations yet.\nTry selecting some flavors or terpenes!',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'PlayfairDisplay',
                    fontSize: 16,
                    color: Colors.white70,
                  ),
                ),
              )
            : ListView.builder(
                itemCount: recommendedStrains.length,
                itemBuilder: (context, index) {
                  final strain = recommendedStrains[index];
                  return GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => StrainDetailScreen(strain: strain),
                        ),
                      );
                      // If you switch to named routes later:
                      // Navigator.pushNamed(context, 'strain_detail', arguments: strain);
                    },
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade900,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFC5A253).withOpacity(0.5)),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFC5A253).withOpacity(0.25),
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
                                  child: Image.asset(
                                    'assets/images/strains/${strain['image'] ?? 'og-kush.jpg'}',
                                    width: 100,
                                    height: 100,
                                    fit: BoxFit.cover,
                                    errorBuilder: (context, error, stackTrace) {
                                      return Container(
                                        width: 100,
                                        height: 100,
                                        color: Colors.grey.shade800,
                                        child: const Icon(Icons.image_not_supported, color: Colors.white54),
                                      );
                                    },
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        strain['name'] ?? 'Unnamed Strain',
                                        style: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white,
                                          fontFamily: 'PlayfairDisplay',
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        strain['type'] ?? '',
                                        style: const TextStyle(
                                          fontSize: 14,
                                          color: Colors.white70,
                                          fontFamily: 'PlayfairDisplay',
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Match Score: ${((strain['score'] ?? 0.0) as double).toStringAsFixed(1)}',
                                        style: const TextStyle(
                                          fontSize: 13,
                                          color: Color(0xFFC5A253),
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
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
