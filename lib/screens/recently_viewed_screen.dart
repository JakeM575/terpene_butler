// lib/screens/recently_viewed_screen.dart
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/firestore_service.dart';
import 'login_screen.dart';
import 'package:terpene_butler/models/strain_data.dart';

class RecentlyViewedScreen extends StatefulWidget {
  const RecentlyViewedScreen({super.key});

  @override
  State<RecentlyViewedScreen> createState() => _RecentlyViewedScreenState();
}

class _RecentlyViewedScreenState extends State<RecentlyViewedScreen> {
  static const _gold = Color(0xFFC5A253);

  final _items = <Map<String, dynamic>>[];
  StreamSubscription<List<Map<String, dynamic>>>? _sub;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _bind();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  // ---------- Helpers ----------
  String _sidFor(Map<String, dynamic> s) {
    final raw = (s['id'] ?? s['name'] ?? '').toString();
    return raw
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), '_')
        .replaceAll(RegExp(r'[^a-z0-9_]+'), '');
  }

  Map<String, dynamic> _hydrateByNameOrSid(Map<String, dynamic> raw) {
    // If the raw item already looks complete, return it
    if ((raw['name'] ?? '').toString().trim().isNotEmpty &&
        (raw['image'] ?? '').toString().trim().isNotEmpty) {
      return Map<String, dynamic>.from(raw);
    }

    final sid = _sidFor(raw);
    final nameLower = (raw['name'] ?? '').toString().trim().toLowerCase();

    for (final s in strainData) {
      final sidMatch = _sidFor(Map<String, dynamic>.from(s)) == sid;
      final nameMatch =
          (s['name'] ?? '').toString().trim().toLowerCase() == nameLower &&
          nameLower.isNotEmpty;
      if (sidMatch || nameMatch) {
        final base = Map<String, dynamic>.from(s);
        // overlay anything present in raw
        base.addAll(Map<String, dynamic>.from(raw));
        return base;
      }
    }

    // Minimal fallback
    return {
      'id': sid,
      'name': (raw['name'] ?? 'Unnamed Strain').toString(),
      'type': (raw['type'] ?? 'Unknown Type').toString(),
      'image': (raw['image'] ?? 'og-kush.jpg').toString(),
      'description':
          (raw['description'] ?? 'Recently viewed strain.').toString(),
      'terpenes': List<String>.from(raw['terpenes'] ?? const <String>[]),
      'flavors': List<String>.from(raw['flavors'] ?? const <String>[]),
      'effects': List<String>.from(raw['effects'] ?? const <String>[]),
    };
  }

  Map<String, dynamic> _extractStrain(Map<String, dynamic> entry) {
    // Handle shapes: { strain: {...} } OR {... full strain ...}
    final s = entry['strain'];
    if (s is Map) return Map<String, dynamic>.from(s);
    return Map<String, dynamic>.from(entry);
  }

  String _commaList(dynamic v) {
    if (v == null) return '';
    if (v is List) {
      return v.map((e) => e.toString()).where((e) => e.isNotEmpty).join(', ');
    }
    return v.toString();
  }

  // ---------- Data binding ----------
  Future<void> _bind() async {
    setState(() {
      _loading = true;
      _error = null;
      _items.clear();
    });

    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      // Not logged in → load local mirror
      await _loadLocal();
      _loading = false;
      if (mounted) setState(() {});
      return;
    }

    _sub?.cancel();
    _sub = FirestoreService.instance.recentlyViewedStream(uid: uid).listen(
      (cloud) async {
        final list = cloud
            .map(_extractStrain)
            .map(_hydrateByNameOrSid)
            .toList();
        if (!mounted) return;
        setState(() {
          _items
            ..clear()
            ..addAll(list);
          _loading = false;
          _error = null;
        });
        // Keep a local mirror in case user goes offline later
        await _saveLocalMirror(list);
      },
      onError: (_) async {
        await _loadLocal();
        if (!mounted) return;
        setState(() {
          _loading = false;
          _error = 'offline';
        });
      },
    );
  }

  Future<void> _loadLocal() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('recently_viewed_strains');
    final list = <Map<String, dynamic>>[];
    if (raw != null) {
      try {
        final decoded = json.decode(raw);
        final mapped = List<Map<String, dynamic>>.from(
          (decoded as List).map((e) => Map<String, dynamic>.from(e)),
        );
        for (final m in mapped) {
          list.add(_hydrateByNameOrSid(m));
        }
      } catch (_) {}
    }
    _items
      ..clear()
      ..addAll(list);
  }

  Future<void> _saveLocalMirror(List<Map<String, dynamic>> list) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('recently_viewed_strains', json.encode(list));
  }

  Future<void> _refresh() async => _bind();

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        iconTheme: const IconThemeData(color: _gold),
        title: const Text(
          'Recently Viewed',
          style: TextStyle(
            fontFamily: 'PlayfairDisplay',
            fontSize: 20,
            color: _gold,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.5,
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
        child: uid == null
            ? const _LoggedOutView()
            : RefreshIndicator(
                onRefresh: _refresh,
                child: _loading
                    ? const Center(
                        child: CircularProgressIndicator(color: _gold),
                      )
                    : _items.isEmpty
                        ? const _EmptyView()
                        : ListView.separated(
                            padding:
                                const EdgeInsets.fromLTRB(16, 16, 16, 32),
                            itemCount: _items.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 12),
                            itemBuilder: (context, i) {
                              final strain = _items[i];

                              final name = (strain['name'] ??
                                      strain['title'] ??
                                      'Unknown')
                                  .toString();
                              final image = (strain['image'] ??
                                      strain['imageUrl'] ??
                                      '')
                                  .toString();
                              final terps =
                                  _commaList(strain['terpenes']);
                              final flavors =
                                  _commaList(strain['flavors']);
                              final effect = (strain['effect'] ??
                                      strain['primaryEffect'] ??
                                      '')
                                  .toString();

                              return _StrainCard(
                                name: name,
                                imagePathOrUrl: image,
                                terpenes: terps,
                                flavors: flavors,
                                effect: effect,
                                onTap: () async {
                                  HapticFeedback.selectionClick();
                                  // Prefer named route (matches main.dart)
                                  await Navigator.pushNamed(
                                    context,
                                    '/strain_detail', // ✅ correct route
                                    arguments: strain,
                                  );
                                  // Rebind to refresh the list (if user made changes)
                                  await _bind();
                                },
                              );
                            },
                          ),
              ),
      ),
    );
  }
}

class _StrainCard extends StatelessWidget {
  final String name;
  final String imagePathOrUrl;
  final String terpenes;
  final String flavors;
  final String effect;
  final VoidCallback onTap;

  const _StrainCard({
    required this.name,
    required this.imagePathOrUrl,
    required this.terpenes,
    required this.flavors,
    required this.effect,
    required this.onTap,
  });

  static const _gold = Color(0xFFC5A253);

  ImageProvider? _imageProvider() {
    if (imagePathOrUrl.trim().isEmpty) return null;

    final v = imagePathOrUrl.trim();
    if (v.startsWith('http')) return NetworkImage(v);
    if (v.startsWith('assets/')) return AssetImage(v);
    return AssetImage('assets/images/strains/$v');
  }

  Widget _placeholder() => const Center(
        child: Icon(Icons.local_florist, color: _gold, size: 28),
      );

  Widget _thumbnail() {
    final provider = _imageProvider();
    if (provider == null) return _placeholder();

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Image(
        image: provider,
        width: 88,
        height: 88,
        fit: BoxFit.cover,
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return const Center(
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        },
        errorBuilder: (context, error, stack) => _placeholder(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.grey.shade900,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _gold.withOpacity(0.4)),
        ),
        child: Row(
          children: [
            // Thumbnail (robust)
            Container(
              width: 88,
              height: 88,
              margin: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                color: Colors.black,
              ),
              child: _thumbnail(),
            ),
            // Text
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'PlayfairDisplay',
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: _gold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (effect.isNotEmpty)
                      Text(
                        effect,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'PlayfairDisplay',
                          fontSize: 13,
                          color: Colors.white70,
                        ),
                      ),
                    const SizedBox(height: 2),
                    if (terpenes.isNotEmpty || flavors.isNotEmpty)
                      Text(
                        [
                          if (terpenes.isNotEmpty) 'Terpenes: $terpenes',
                          if (flavors.isNotEmpty) 'Flavors: $flavors',
                        ].join(' • '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'PlayfairDisplay',
                          fontSize: 12,
                          color: Colors.white54,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(right: 8),
              child: Icon(Icons.chevron_right, color: Colors.white60),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 24),
        child: Text(
          'No recent strains yet.\nExplore and view any strain to see it here.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'PlayfairDisplay',
            fontSize: 14,
            color: Colors.white70,
          ),
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String message;
  const _ErrorView({required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: 'PlayfairDisplay',
            fontSize: 14,
            color: Colors.redAccent,
          ),
        ),
      ),
    );
  }
}

class _LoggedOutView extends StatelessWidget {
  const _LoggedOutView();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Please log in to view your recent strains.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'PlayfairDisplay',
                fontSize: 14,
                color: Colors.white70,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () {
                HapticFeedback.selectionClick();
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFC5A253), // replace _gold with direct color
                foregroundColor: Colors.black,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Log In',
                style: TextStyle(fontFamily: 'PlayfairDisplay'),
              ),
            )
          ],
        ),
      ),
    );
  }
}
