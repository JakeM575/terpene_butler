// lib/screens/notes_list_screen.dart
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'strain_detail_screen.dart';
import 'package:terpene_butler/models/strain_data.dart';

class NotesListScreen extends StatefulWidget {
  const NotesListScreen({super.key});
  @override
  State<NotesListScreen> createState() => _NotesListScreenState();
}

class _NotesListScreenState extends State<NotesListScreen> {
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
    // Minimal fallback; no asset dependency (placeholder will render)
    return {'id': sid, 'name': sid, 'type': 'Unknown Type', 'image': '', 'hasImage': false};
  }

  // --- Image helpers (URL | asset | placeholder) ---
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

  String _notesKey(String uid) => 'strain_notes_$uid';

  Future<void> _load() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) { setState(() => _items = []); return; }

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_notesKey(uid));
    final list = <Map<String, dynamic>>[];
    if (raw != null && raw.isNotEmpty) {
      try {
        final Map<String, dynamic> map = jsonDecode(raw);
        map.forEach((sid, note) {
          final base = _hydrateBySid(sid);
          list.add({...base, 'note': (note ?? '').toString()});
        });
      } catch (_) {}
    }
    // newest first by name as a stable fallback (no timestamps stored locally)
    list.sort((a, b) => (b['name'] ?? '').toString().compareTo((a['name'] ?? '').toString()));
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
        title: const Text('Private Notes',
            style: TextStyle(color: gold, fontFamily: 'PlayfairDisplay')),
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: gold),
        elevation: 0,
      ),
      body: _items.isEmpty
          ? const Center(child: Text('No notes yet.', style: TextStyle(color: Colors.white70)))
          : ListView.separated(
              itemCount: _items.length,
              separatorBuilder: (_, __) => const Divider(color: Colors.white10, height: 1),
              itemBuilder: (_, i) {
                final s = _items[i];
                final name = (s['name'] ?? '').toString();
                final note = (s['note'] ?? '').toString();

                return ListTile(
                  onTap: () async {
                    HapticFeedback.selectionClick();
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => StrainDetailScreen(strain: s)),
                    );
                    await _load(); // refresh in case note was edited
                  },
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: _thumb(s, w: 52, h: 52),
                  ),
                  title: Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white)),
                  subtitle: Text(
                    note.isEmpty ? '—' : note,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white60),
                  ),
                  trailing: const Icon(Icons.chevron_right, color: gold),
                );
              },
            ),
    );
  }
}
