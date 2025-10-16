// lib/screens/terpene_catalog_screen.dart
//
// The Terpene Butler™ Catalog Screen
// Enhanced for search depth, dynamic family loading, analytics, and performance.
//

import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart'; // Haptics + rootBundle
import 'package:shared_preferences/shared_preferences.dart';
import '../services/analytics.dart';
import 'edibles_grid.dart';

// ─────────────────────────────────────────────────────────────────────────────
// MAIN CLASS
// ─────────────────────────────────────────────────────────────────────────────
class TerpeneCatalogScreen extends StatefulWidget {
  const TerpeneCatalogScreen({super.key});

  @override
  State<TerpeneCatalogScreen> createState() => _TerpeneCatalogScreenState();
}

class _TerpeneCatalogScreenState extends State<TerpeneCatalogScreen> {
  // ─── UI / STATE ─────────────────────────────────────────────────────────────
  final TextEditingController _search = TextEditingController();
  Timer? _debounce;
  bool _loading = true;
  String? _err;
  String _q = '';
  String? _family;

  // ─── DATA ───────────────────────────────────────────────────────────────────
  List<Map<String, dynamic>> _all = [];
  Set<String> _familiesFromData = {};
  static const String _kLastFamilyKey = 'catalog_last_family';

  // ─── STYLE ──────────────────────────────────────────────────────────────────
  static const Color _gold = Color(0xFFC5A253);

  // ─── HELPERS ────────────────────────────────────────────────────────────────
  Color familyColor(String family) {
    switch (family) {
      case 'Citrus':
        return const Color(0xFFFFC107); // amber
      case 'Floral':
        return const Color(0xFFE91E63); // pink
      case 'Earthy':
        return const Color(0xFF8D6E63); // brown
      case 'Pine':
        return const Color(0xFF2E7D32); // green
      case 'Herbal':
        return const Color(0xFF00897B); // teal
      case 'Minty':
        return const Color(0xFF26C6DA); // cyan
      default:
        return Colors.white;
    }
  }

  // ─── INIT ───────────────────────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    _loadLastFamily();
    _load();
    Analytics.i.logEvent('screen_view', {'screen_name': 'terpene_catalog'});
  }

  Future<void> _loadLastFamily() async {
    final prefs = await SharedPreferences.getInstance();
    final last = prefs.getString(_kLastFamilyKey);
    if (!mounted) return;
    setState(() => _family = (last == null || last.isEmpty) ? null : last);
  }

  Future<void> _persistFamily(String? fam) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kLastFamilyKey, fam ?? '');
  }

  // ─── LOAD & PARSE JSON ─────────────────────────────────────────────────────
  Future<void> _load() async {
    try {
      final raw = await rootBundle.loadString('assets/data/terpenes.json');
      final list = await compute(_parseJson, raw);
      final fams = list
          .map((t) => (t['_family_s'] as String))
          .where((f) => f.isNotEmpty)
          .toSet();

      if (!mounted) return;
      setState(() {
        _all = list;
        _familiesFromData = fams;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _err = 'Could not load terpene data.';
      });
    }
  }

  static Future<List<Map<String, dynamic>>> _parseJson(String raw) async {
    final list = List<Map<String, dynamic>>.from(jsonDecode(raw));
    list.sort((a, b) => (a['name'] ?? '')
        .toString()
        .toLowerCase()
        .compareTo((b['name'] ?? '').toString().toLowerCase()));
    return list.map(_normalizeTerpene).toList();
  }

  static Map<String, dynamic> _normalizeTerpene(Map<String, dynamic> t) {
    String s(Object? v) => (v ?? '').toString();
    String lc(Object? v) => s(v).toLowerCase();
    return {
      ...t,
      '_name_lc': lc(t['name']),
      '_family_s': s(t['family']),
      '_flavor_lc': lc(t['flavor']),
      '_common_lc': lc(t['common']),
      '_syn_lc': lc(t['synonyms']),
      '_aroma_lc': lc(t['aroma']),
    };
  }

  // ─── FILTER LOGIC ───────────────────────────────────────────────────────────
  List<Map<String, dynamic>> get _filtered {
    final q = _q.trim().toLowerCase();
    if (q.isEmpty && _family == null) return _all;
    return _all.where((t) {
      final fam = (t['_family_s'] as String);
      final hitF = _family == null || fam == _family;
      if (!hitF) return false;
      if (q.isEmpty) return true;
      return (t['_name_lc'] as String).contains(q) ||
          (t['_syn_lc'] as String).contains(q) ||
          (t['_flavor_lc'] as String).contains(q) ||
          (t['_common_lc'] as String).contains(q) ||
          (t['_aroma_lc'] as String).contains(q);
    }).toList();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  // ─── UI BUILD ───────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          elevation: 0,
          iconTheme: const IconThemeData(color: _gold),
          title: const Text(
            'Terpene Catalog',
            style: TextStyle(
              color: _gold,
              fontFamily: 'PlayfairDisplay',
            ),
          ),
        ),
        body: Container(
          decoration: const BoxDecoration(
            image: DecorationImage(
              image: AssetImage('assets/images/monogram_leaf_only_dark.png'),
              fit: BoxFit.cover,
              opacity: 0.34,
            ),
          ),
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: _gold))
              : _err != null
                  ? Center(
                      child: Text(
                        _err!,
                        style: const TextStyle(color: Colors.white70),
                      ),
                    )
                  : Column(
                      children: [
                        // Search Bar
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                          child: TextField(
                            controller: _search,
                            onChanged: (v) {
                              _debounce?.cancel();
                              _debounce = Timer(
                                  const Duration(milliseconds: 180), () {
                                if (!mounted) return;
                                if (_q != v) {
                                  Analytics.i.logEvent(
                                      'terpene_catalog_search',
                                      {'q_len': v.trim().length});
                                }
                                setState(() => _q = v);
                              });
                            },
                            onSubmitted: (_) =>
                                FocusScope.of(context).unfocus(),
                            style: const TextStyle(color: Colors.white),
                            decoration: InputDecoration(
                              hintText: 'Search terpenes…',
                              hintStyle:
                                  const TextStyle(color: Colors.white54),
                              filled: true,
                              fillColor: const Color(0xFF121212),
                              border: const OutlineInputBorder(
                                borderSide: BorderSide.none,
                                borderRadius:
                                    BorderRadius.all(Radius.circular(10)),
                              ),
                              contentPadding:
                                  const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                              suffixIcon: (_q.isEmpty)
                                  ? null
                                  : IconButton(
                                      icon: const Icon(Icons.close,
                                          color: Colors.white54, size: 20),
                                      onPressed: () {
                                        _search.clear();
                                        setState(() {
                                          _q = '';
                                          _family = null;
                                        });
                                        _persistFamily(null);
                                        HapticFeedback.selectionClick();
                                      },
                                    ),
                            ),
                          ),
                        ),

                        // Family chips (dynamic)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: (_familiesFromData.isEmpty
                                    ? const <String>[]
                                    : _familiesFromData.toList()..sort())
                                .map((f) {
                              final selected = _family == f;
                              final c = familyColor(f);
                              return FilterChip(
                                label: Text(
                                  f,
                                  style: TextStyle(
                                    color: selected ? Colors.black : c,
                                    fontFamily: 'PlayfairDisplay',
                                    fontSize: 13,
                                  ),
                                ),
                                selected: selected,
                                onSelected: (sel) async {
                                  final newVal = sel ? f : null;
                                  setState(() => _family = newVal);
                                  await _persistFamily(newVal);
                                  Analytics.i.logEvent(
                                      'terpene_catalog_filter',
                                      {'family': newVal ?? 'all'});
                                  HapticFeedback.selectionClick();
                                },
                                showCheckmark: false,
                                selectedColor: c,
                                backgroundColor: Colors.transparent,
                                side: BorderSide(color: c.withOpacity(0.6)),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                        const SizedBox(height: 8),
                        
                       // ─── Explore Edibles entry (lux glow) ────────────────────────────────────────
                       Padding(
                         padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                         child: GestureDetector(
                           onTapDown: (_) => HapticFeedback.lightImpact(),
                           onTap: () {
                             HapticFeedback.selectionClick();
                             Analytics.i.logEvent('nav_explore_edibles', {});
                             Navigator.of(context).push(
                               MaterialPageRoute(builder: (_) => const EdiblesGridScreen()),
                             );
                           },
                           child: TweenAnimationBuilder<double>(
                             duration: const Duration(milliseconds: 180),
                             curve: Curves.easeInOut,
                             tween: Tween<double>(begin: 0, end: 1),
                             builder: (context, glow, child) => AnimatedContainer(
                               duration: const Duration(milliseconds: 220),
                               curve: Curves.easeInOut,
                               decoration: BoxDecoration(
                                 color: const Color(0xFF0E0E0E),
                                 borderRadius: BorderRadius.circular(12),
                                 border: Border.all(color: Colors.white12),
                                 boxShadow: [
                                   BoxShadow(
                                     color: const Color(0xFFC5A253).withOpacity(0.15 + glow * 0.15),
                                     blurRadius: 14 + glow * 8,
                                     spreadRadius: glow * 2,
                                  ),
                                ],
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(14.0),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 38,
                                      height: 38,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(8),
                                        gradient: const LinearGradient(
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                          colors: [Color(0xFF252525), Color(0xFF111111)],
                                        ),
                                      ),
                                      alignment: Alignment.center,
                                      child: const Icon(Icons.grid_view, color: Colors.white70, size: 20),
                                    ),
                                   const SizedBox(width: 12),
                                   const Expanded(
                                     child: Column(
                                       crossAxisAlignment: CrossAxisAlignment.start,
                                       children: [
                                         Text(
                                           'Explore Edibles',
                                           style: TextStyle(
                                             color: Color(0xFFC5A253),
                                             fontFamily: 'PlayfairDisplay',
                                             fontWeight: FontWeight.w600,
                                             fontSize: 16,
                                          ),
                                        ),
                                        SizedBox(height: 2),
                                        Text(
                                          'Browse luxury AI-crafted hero art of cannabis edibles',
                                          style: TextStyle(color: Colors.white70, fontSize: 12),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(Icons.chevron_right, color: Color(0xFFC5A253)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                        // List
                        Expanded(
                          child: _filtered.isEmpty
                              ? Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Text(
                                        'No matching terpenes.',
                                        style:
                                            TextStyle(color: Colors.white70),
                                      ),
                                      const SizedBox(height: 10),
                                      OutlinedButton(
                                        onPressed: () {
                                          HapticFeedback.selectionClick();
                                          _search.clear();
                                          setState(() {
                                            _q = '';
                                            _family = null;
                                          });
                                          _persistFamily(null);
                                        },
                                        style: OutlinedButton.styleFrom(
                                          side:
                                              const BorderSide(color: _gold),
                                          foregroundColor: _gold,
                                        ),
                                        child: const Text('Clear filters'),
                                      ),
                                    ],
                                  ),
                                )
                              : ListView.separated(
                                  itemCount: _filtered.length,
                                  separatorBuilder: (_, __) =>
                                      const Divider(
                                          color: Colors.white12, height: 1),
                                  itemBuilder: (_, i) {
                                    final t = _filtered[i];
                                    final fam = (t['_family_s'] ?? '').toString();
                                    final nameColor = familyColor(fam);
                                    final name = (t['name'] ??
                                            'Unknown Terpene')
                                        .toString();
                                    final flavor =
                                        (t['flavor'] ?? '').toString();
                                    final common =
                                        (t['common'] ?? '').toString();

                                    return ListTile(
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                              horizontal: 16, vertical: 10),
                                      title: Text(
                                        name,
                                        style: TextStyle(
                                          color: nameColor,
                                          fontFamily: 'PlayfairDisplay',
                                          fontWeight: FontWeight.w600,
                                          fontSize: 16,
                                        ),
                                      ),
                                      subtitle: Text(
                                        '$fam • $flavor\n$common',
                                        style: const TextStyle(
                                          color: Colors.white70,
                                          height: 1.25,
                                          fontFamily: 'PlayfairDisplay',
                                          fontSize: 13,
                                        ),
                                      ),
                                      trailing: const Icon(
                                        Icons.chevron_right,
                                        color: _gold,
                                        size: 20,
                                      ),
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        FocusScope.of(context).unfocus();
                                        Analytics.i.logEvent(
                                            'terpene_catalog_select',
                                            {'name': name, 'family': fam});
                                        Navigator.pushNamed(
                                          context,
                                          '/terpene_detail',
                                          arguments: {
                                            'name': name,
                                            'family': fam,
                                            'flavor': flavor,
                                            'common': common,
                                            'notes':
                                                (t['notes'] ?? '').toString(),
                                          },
                                        );
                                      },
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
        ),
      ),
    );
  }
}
