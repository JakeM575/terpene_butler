// lib/screens/rated_strains_screen.dart
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';

import 'strain_detail_screen.dart';
import 'package:terpene_butler/models/strain_data.dart';

class RatedStrainsScreen extends StatefulWidget {
  const RatedStrainsScreen({super.key});
  @override
  State<RatedStrainsScreen> createState() => _RatedStrainsScreenState();
}

class _RatedStrainsScreenState extends State<RatedStrainsScreen> {
  static const gold = Color(0xFFC5A253);

  List<Map<String, dynamic>> _items = [];

  String _sidFor(Map<String, dynamic> s) {
    final raw = (s['id'] ?? s['name'] ?? '').toString();
    return raw.toLowerCase().replaceAll(RegExp(r'\s+'), '_').replaceAll(RegExp(r'[^a-z0-9_]+'), '');
  }

  Map<String, dynamic> _hydrateBySid(String sid) {
    for (final s in strainData) {
      final id = (s['id'] ?? s['name'] ?? '')
          .toString()
          .toLowerCase()
          .replaceAll(RegExp(r'\s+'), '_');
      if (id == sid) return Map<String, dynamic>.from(s);
    }
    // Minimal fallback; leave image empty (placeholder will render)
    return {'id': sid, 'name': sid, 'type': 'Unknown Type', 'image': ''};
  }

  bool _hasImage(Map<String, dynamic> m) {
    final img = (m['image'] ?? '').toString();
    return (m['hasImage'] == true) || img.startsWith('http') || img.isNotEmpty;
  }

  Widget _placeholderThumb(String name, {double w = 52, double h = 52}) {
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
      padding: const EdgeInsets.all(6),
      child: Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: gold,
          fontFamily: 'PlayfairDisplay',
          fontWeight: FontWeight.w700,
          fontSize: 10,
          letterSpacing: 0.2,
        ),
      ),
    );
  }

  Widget _thumb(Map<String, dynamic> m, {double w = 52, double h = 52}) {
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

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('strain_ratings');
    final list = <Map<String, dynamic>>[];
    if (raw != null) {
      try {
        final map = Map<String, dynamic>.from(jsonDecode(raw));
        map.forEach((sid, v) {
          final rating =
              (v is num) ? v.toDouble() : double.tryParse(v.toString()) ?? 0.0;
          final base = _hydrateBySid(sid);
          list.add({...base, 'rating': rating});
        });
      } catch (_) {}
    }
    // sort high → low
    list.sort((a, b) => ((b['rating'] ?? 0.0) as double)
        .compareTo((a['rating'] ?? 0.0) as double));
    setState(() => _items = list);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Rated Strains',
            style: TextStyle(
                color: gold, fontFamily: 'PlayfairDisplay', fontSize: 20)),
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: gold),
        elevation: 0,
      ),
      body: _items.isEmpty
          ? const Center(
              child:
                  Text('No ratings yet.', style: TextStyle(color: Colors.white70)))
          : ListView.builder(
              itemCount: _items.length,
              itemBuilder: (_, i) {
                final s = _items[i];
                final name = (s['name'] ?? '').toString();
                final type = (s['type'] ?? '').toString();
                final rating = ((s['rating'] ?? 0.0) as double).toStringAsFixed(1);

                return ListTile(
                  onTap: () async {
                    HapticFeedback.selectionClick();
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => StrainDetailScreen(strain: s),
                      ),
                    );
                    await _load(); // refresh in case rating changed
                  },
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: _thumb(s, w: 52, h: 52),
                  ),
                  title: Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white)),
                  subtitle: Text(type,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white54)),
                  trailing: Text(
                    rating,
                    style: const TextStyle(
                        color: gold, fontWeight: FontWeight.bold),
                  ),
                );
              },
            ),
    );
  }
}
