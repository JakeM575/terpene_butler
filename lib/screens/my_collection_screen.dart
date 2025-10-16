// lib/screens/my_collection_screen.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';

import '../models/user_card.dart';
import '../widgets/butler_card_image.dart';
import '../services/analytics.dart';
import 'card_viewer_screen.dart';

class MyCollectionScreen extends StatelessWidget {
  const MyCollectionScreen({super.key});

  static const gold = Color(0xFFC5A253);

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Text('Please sign in first', style: TextStyle(color: Colors.white)),
        ),
      );
    }

    // Screen open analytics (cheap & useful)
    // (Guard with try to avoid blocking UI if Analytics is down)
    try { Analytics.i.logEvent('collection_open'); } catch (_) {}

    final stream = FirebaseFirestore.instance
        .collection('user_cards').doc(uid).collection('cards')
        .orderBy('serial')
        .snapshots();

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('My Collection'),
        elevation: 0,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: stream,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const _CenteredSpinner();
          }
          if (!snap.hasData || snap.data!.docs.isEmpty) {
            return const Center(
              child: Text(
                'No cards yet. Claim your first!',
                style: TextStyle(color: Colors.white70),
              ),
            );
          }

          final cards = snap.data!.docs
              .map((d) => UserCard.fromFirestore(d.id, d.data()))
              .toList();

          // Distinct catalog cardIds to hydrate once.
          final cardIds = cards.map((c) => c.cardId).toSet().toList();

          return FutureBuilder<Map<String, _CatalogArt>>(
            future: _loadCatalogArt(cardIds),
            builder: (context, catSnap) {
              if (catSnap.connectionState != ConnectionState.done) {
                return const _CenteredSpinner();
              }
              final catalog = catSnap.data ?? const {};

              return GridView.builder(
                padding: const EdgeInsets.all(12),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  childAspectRatio: 0.66,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                ),
                itemCount: cards.length,
                itemBuilder: (_, i) {
                  final owned = cards[i];
                  final art = catalog[owned.cardId];

                  // Fallback tile if catalog doc missing/incomplete
                  if (art == null || art.frontPath.isEmpty || art.backPath.isEmpty) {
                    return _CardThumb(
                      title: owned.name,
                      serial: owned.displaySerial,
                      rarity: owned.rarity,
                      gold: gold,
                      onTap: () {
                        ScaffoldMessenger.of(_).showSnackBar(
                          const SnackBar(content: Text('Card art missing; please update catalog.')),
                        );
                      },
                    );
                  }

                  return _CardThumb(
                    title: owned.name,
                    serial: owned.displaySerial,
                    rarity: owned.rarity,
                    gold: gold,
                    imageBuilder: () => ButlerCardImage(
                      path: art.frontPath,
                      version: art.version,
                      cacheId: '${owned.cardId}-front',
                      radius: 13,
                      fit: BoxFit.cover,
                    ),
                    onTap: () async {
                      // Lightweight progress overlay while resolving & precaching
                      final overlay = OverlayEntry(
                        builder: (ctx) => const _FullscreenProgress(),
                      );
                      Overlay.of(context).insert(overlay);

                      try {
                        final front = await _resolveSigned(art.frontPath, art.version);
                        final back  = await _resolveSigned(art.backPath,  art.version);

                        // Precache both to avoid white flashes / blank captures
                        await precacheImage(NetworkImage(front), context);
                        await precacheImage(NetworkImage(back), context);

                        try {
                          Analytics.i.logEvent('card_open', {
                            'cardId': owned.cardId,
                            'rarity': owned.rarity,
                          });
                        } catch (_) {}

                        if (!context.mounted) return;
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => CardViewerScreen(
                              title: owned.name,
                              serial: owned.displaySerial,
                              rarity: owned.rarity,
                              frontUrl: front,
                              backUrl: back,
                              heroTag: '${owned.cardId}_${owned.serial}',
                            ),
                          ),
                        );
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Couldn’t open card — $e')),
                          );
                        }
                      } finally {
                        overlay.remove();
                      }
                    },
                    // Optional: long-press quick actions (open/share/save in viewer)
                    onLongPress: () {
                      showModalBottomSheet(
                        context: context,
                        backgroundColor: const Color(0xFF101010),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        builder: (_) => _QuickActionsSheet(
                          onOpen: () => Navigator.pop(context), // handled by onTap after
                        ),
                      );
                    },
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

/// Batch-load `cards` catalog docs in chunks of 10 (Firestore whereIn limit).
Future<Map<String, _CatalogArt>> _loadCatalogArt(List<String> ids) async {
  final fs = FirebaseFirestore.instance;
  final Map<String, _CatalogArt> out = {};

  for (var i = 0; i < ids.length; i += 10) {
    // ✅ Safe integer end bound (no .clamp bug)
    final end = (i + 10 <= ids.length) ? i + 10 : ids.length;
    final chunk = ids.sublist(i, end);

    final qs = await fs
        .collection('cards')
        .where(FieldPath.documentId, whereIn: chunk)
        .get();

    for (final d in qs.docs) {
      final m = d.data();
      final frontPath = (m['frontPath'] ?? '') as String;
      final backPath  = (m['backPath']  ?? '') as String;
      final version   = (m['artVersion'] ?? m['version'] ?? 1) as int;

      if (frontPath.isEmpty || backPath.isEmpty) continue;
      out[d.id] = _CatalogArt(
        frontPath: frontPath,
        backPath: backPath,
        version: version,
      );
    }
  }
  return out;
}

/// Resolve a signed download URL and append a cache-buster.
Future<String> _resolveSigned(String path, int version) async {
  final ref = FirebaseStorage.instance.ref(path);
  final raw = await ref.getDownloadURL(); // includes token
  final sep = raw.contains('?') ? '&' : '?';
  return '$raw${sep}v=$version';
}

class _CatalogArt {
  final String frontPath;
  final String backPath;
  final int version;
  const _CatalogArt({
    required this.frontPath,
    required this.backPath,
    required this.version,
  });
}

class _CardThumb extends StatelessWidget {
  final String title;
  final String serial;
  final String rarity;
  final Color gold;
  final Widget Function()? imageBuilder;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const _CardThumb({
    required this.title,
    required this.serial,
    required this.rarity,
    required this.gold,
    this.imageBuilder,
    this.onTap,
    this.onLongPress,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final rarityLc = rarity.toLowerCase();
    final badgeColor = rarityLc == 'epic'
        ? const Color(0xFFE6D6FF) // subtle iridescent for EPIC
        : gold;

    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Stack(
        children: [
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFF101010),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: gold.withOpacity(0.35)),
              boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 8)],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: imageBuilder != null
                  ? imageBuilder!()
                  : Container(color: Colors.black26),
            ),
          ),
          // Title
          Positioned(
            left: 8, top: 8, right: 8,
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: gold,
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
              ),
            ),
          ),
          // Serial badge (hidden for Butler or empty)
          if (rarityLc != 'butler' && serial.isNotEmpty)
            Positioned(
              right: 8, top: 28,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.6),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: gold.withOpacity(0.5)),
                ),
                child: Text(
                  serial,
                  style: const TextStyle(color: Colors.white, fontSize: 11.5),
                ),
              ),
            ),
          // Rarity chip
          Positioned(
            left: 8, bottom: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.55),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: badgeColor.withOpacity(0.7)),
              ),
              child: Text(
                rarity.toUpperCase(),
                style: TextStyle(
                  color: badgeColor,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CenteredSpinner extends StatelessWidget {
  const _CenteredSpinner();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: CircularProgressIndicator(color: MyCollectionScreen.gold),
    );
  }
}

class _FullscreenProgress extends StatelessWidget {
  const _FullscreenProgress();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black54,
      child: const Center(
        child: CircularProgressIndicator(color: MyCollectionScreen.gold),
      ),
    );
  }
}

/// Optional bottom sheet stub (kept minimal; you can wire actions to open viewer)
class _QuickActionsSheet extends StatelessWidget {
  final VoidCallback onOpen;
  const _QuickActionsSheet({required this.onOpen});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Wrap(
        children: [
          ListTile(
            leading: const Icon(Icons.open_in_full, color: Colors.white),
            title: const Text('Open Card', style: TextStyle(color: Colors.white)),
            onTap: onOpen,
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }
}
