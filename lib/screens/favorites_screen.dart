// lib/screens/favorites_screen.dart
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;

import '../services/firestore_service.dart';
import 'strain_detail_screen.dart';

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  static const gold = Color(0xFFC5A253);

  List<Map<String, dynamic>> favoriteStrains = [];
  StreamSubscription<List<Map<String, dynamic>>>? _sub;

  @override
  void initState() {
    super.initState();
    _bindFavorites();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  // ---- Stable ID (matches detail screen)
  String _sidFor(Map<String, dynamic> s) {
    final raw = (s['id'] ?? s['name'] ?? '').toString();
    return raw.toLowerCase().replaceAll(RegExp(r'\s+'), '_').replaceAll(RegExp(r'[^a-z0-9_]+'), '');
  }

  // ---- Image helpers (URL | asset | placeholder)
  bool _hasImage(Map<String, dynamic> m) {
    final img = (m['image'] ?? '').toString();
    return (m['hasImage'] == true) || img.startsWith('http') || img.isNotEmpty;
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

  Widget _thumb(Map<String, dynamic> m, {double w = 100, double h = 100}) {
    final name = (m['name'] ?? '').toString();
    final img = (m['image'] ?? '').toString();
    final isUrl = img.startsWith('http');
    final has = _hasImage(m) && img.isNotEmpty;

    if (!has) return _placeholderThumb(name, w: w, h: h);

    final provider = isUrl
        ? NetworkImage(img)
        : AssetImage('assets/images/strains/$img') as ImageProvider;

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

  // ---- Sanitize any Firestore objects (Timestamp) before jsonEncode
  Map<String, dynamic> _sanitizeForJson(Map<String, dynamic> raw) {
    final out = <String, dynamic>{};
    raw.forEach((k, v) {
      if (v is Timestamp) {
        out[k] = v.toDate().toIso8601String();
      } else if (v is DateTime) {
        out[k] = v.toIso8601String();
      } else if (v is Map) {
        out[k] = _sanitizeForJson(Map<String, dynamic>.from(v));
      } else if (v is List) {
        out[k] = v.map((e) {
          if (e is Timestamp) return e.toDate().toIso8601String();
          if (e is Map) return _sanitizeForJson(Map<String, dynamic>.from(e));
          return e;
        }).toList();
      } else {
        out[k] = v;
      }
    });
    return out;
  }

  Future<void> _bindFavorites() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      _sub?.cancel();
      _sub = FirestoreService.instance.favoritesStream(uid: uid).listen(
        (cloud) async {
          setState(() => favoriteStrains = cloud);
          await _saveLocalMirror(cloud);
        },
        onError: (_) async {
          await _loadFavoritesLocal();
        },
      );
    } else {
      await _loadFavoritesLocal();
    }
  }

  Future<void> _loadFavoritesLocal() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('favorites');
    if (raw == null) {
      setState(() => favoriteStrains = []);
      return;
    }
    try {
      final List decoded = json.decode(raw);
      final mapped = decoded.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      setState(() => favoriteStrains = mapped);
    } catch (_) {
      setState(() => favoriteStrains = []);
    }
  }

  Future<void> _saveLocalMirror(List<Map<String, dynamic>> list) async {
    final prefs = await SharedPreferences.getInstance();
    final sanitized = list.map(_sanitizeForJson).toList();
    await prefs.setString('favorites', json.encode(sanitized));
  }

  Future<void> _toggleFavorite(Map<String, dynamic> strain) async {
    HapticFeedback.selectionClick();

    final sid = _sidFor(strain);
    final uid = FirebaseAuth.instance.currentUser?.uid;

    // optimistic UI
    final current = [...favoriteStrains];
    final idx = current.indexWhere((s) => _sidFor(s) == sid);
    final isFav = idx >= 0;

    if (isFav) {
      current.removeAt(idx);
    } else {
      final rich = {
        'id': sid,
        'name': (strain['name'] ?? 'Unnamed Strain').toString(),
        'type': (strain['type'] ?? 'Unknown Type').toString(),
        'image': (strain['image'] ?? '').toString(), // URL, asset, or empty
        'hasImage': strain['hasImage'] ?? false,
        'description': (strain['description'] ?? '').toString(),
        'terpenes': List<String>.from(strain['terpenes'] ?? const <String>[]),
        'flavors': List<String>.from(strain['flavors'] ?? const <String>[]),
      };
      current.removeWhere((s) => _sidFor(s) == sid);
      current.insert(0, rich);
    }

    setState(() => favoriteStrains = current);
    await _saveLocalMirror(current);

    // cloud mirror (best effort)
    if (uid != null) {
      try {
        if (isFav) {
          await FirestoreService.instance.removeFavorite(sid, uid: uid);
        } else {
          final payload =
              current.firstWhere((s) => _sidFor(s) == sid, orElse: () => strain);
          await FirestoreService.instance.addFavorite(payload, uid: uid, strainId: sid);
        }
      } catch (_) {
        // leave optimistic state; stream will reconcile later if needed
      }
    }
  }

  void _shareFavorites() {
    if (favoriteStrains.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No favorites to share')),
      );
      return;
    }
    final lines = favoriteStrains.map((s) {
      final name = (s['name'] ?? 'Unnamed Strain').toString();
      final type = (s['type'] ?? '').toString();
      return '• $name${type.isNotEmpty ? '  ($type)' : ''}';
    }).join('\n');

    final message = '''
My favorites via The Terpene Butler™ 🍃✨

$lines

Find your perfect match:
https://www.terpenebutler.app
''';
    Share.share(message.trim());
  }

  bool _isFavorite(Map<String, dynamic> strain) {
    final sid = _sidFor(strain);
    return favoriteStrains.any((s) => _sidFor(s) == sid);
  }

  Future<void> _refresh() async => _bindFavorites();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text(
          'Your Favorites',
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
            icon: const Icon(Icons.share, color: gold),
            onPressed: _shareFavorites,
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/images/monogram_leaf_only_dark.png'),
            fit: BoxFit.cover,
            opacity: 0.35,
          ),
        ),
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: favoriteStrains.isEmpty
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: const [
                    SizedBox(height: 180),
                    Center(
                      child: Text(
                        'No favorites yet.',
                        style: TextStyle(
                          fontFamily: 'PlayfairDisplay',
                          fontSize: 16,
                          color: Colors.white70,
                        ),
                      ),
                    ),
                  ],
                )
              : ListView.builder(
                  itemCount: favoriteStrains.length,
                  itemBuilder: (context, index) {
                    final strain = favoriteStrains[index];
                    final name = (strain['name'] ?? 'Unnamed Strain').toString();
                    final type = (strain['type'] ?? '').toString();

                    return GestureDetector(
                      onTap: () async {
                        HapticFeedback.selectionClick();
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => StrainDetailScreen(strain: strain),
                          ),
                        );
                        await _bindFavorites(); // resync after return
                      },
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade900,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: gold.withOpacity(0.4)),
                          boxShadow: [
                            BoxShadow(
                              color: gold.withOpacity(0.25),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: const BorderRadius.horizontal(left: Radius.circular(12)),
                              child: _thumb(strain, w: 100, h: 100),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      name,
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
                                      type,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        color: Colors.white70,
                                        fontFamily: 'PlayfairDisplay',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            IconButton(
                              icon: Icon(
                                _isFavorite(strain) ? Icons.favorite : Icons.favorite_border,
                                color: gold,
                              ),
                              onPressed: () => _toggleFavorite(strain),
                            )
                          ],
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
