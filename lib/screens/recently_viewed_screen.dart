// lib/screens/recently_viewed_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../services/firestore_service.dart';
import 'login_screen.dart';

class RecentlyViewedScreen extends StatelessWidget {
  const RecentlyViewedScreen({super.key});

  static const _gold = Color(0xFFC5A253);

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
            ? _LoggedOutView()
            : StreamBuilder<List<Map<String, dynamic>>>(
                stream: FirestoreService.instance.recentlyViewedStream(uid: uid),
                builder: (context, snap) {
                  if (snap.hasError) {
                    return const _ErrorView(
                      message:
                          'Unable to load recently viewed. Check connection & permissions.',
                    );
                  }
                  if (!snap.hasData) {
                    return const Center(
                      child: CircularProgressIndicator(color: _gold),
                    );
                  }
                  final items = snap.data!;
                  if (items.isEmpty) {
                    return const _EmptyView();
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, i) {
                      final entry = items[i];

                      // Common shapes: either whole strain map or nested under 'strain'
                      final strain = _extractStrain(entry);

                      final name = (strain['name'] ?? strain['title'] ?? 'Unknown').toString();
                      final image = (strain['image'] ?? strain['imageUrl'] ?? '').toString();
                      final terps = _commaList(strain['terpenes']);
                      final flavors = _commaList(strain['flavors']);
                      final effect = (strain['effect'] ?? strain['primaryEffect'] ?? '').toString();

                      return _StrainCard(
                        name: name,
                        imagePathOrUrl: image,
                        terpenes: terps,
                        flavors: flavors,
                        effect: effect,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          // Pass the full strain map to detail; guard non-empty
                          Navigator.pushNamed(
                            context,
                            'strain_detail',
                            arguments: strain.isEmpty ? {'name': name} : strain,
                          );
                        },
                      );
                    },
                  );
                },
              ),
      ),
    );
  }

  static Map<String, dynamic> _extractStrain(Map<String, dynamic> entry) {
    // Handle shapes:
    // { strain: {...} } OR {... full strain ...}
    final s = entry['strain'];
    if (s is Map) {
      return Map<String, dynamic>.from(s);
    }
    return Map<String, dynamic>.from(entry);
  }

  static String _commaList(dynamic v) {
    if (v == null) return '';
    if (v is List) return v.map((e) => e.toString()).where((e) => e.isNotEmpty).join(', ');
    return v.toString();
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
    // Nothing? we'll try a name-based fallback below via _thumbnail()
    if (imagePathOrUrl.trim().isEmpty) return null;

    final v = imagePathOrUrl.trim();

    // Full network URL
    if (v.startsWith('http')) return NetworkImage(v);

    // Already a full assets path
    if (v.startsWith('assets/')) return AssetImage(v);

   // Bare filename (e.g., "og-kush.jpg"): prepend the strains folder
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
        // Loader for network images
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
        // Fallback if asset/URL fails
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
                backgroundColor: const Color(0xFFC5A253),
                foregroundColor: Colors.black,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text(
                'Log In',
                style: TextStyle(fontFamily: 'PlayfairDisplay'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
