import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';

import '../models/collector_card.dart';
import '../services/collector_card_repository.dart';
import '../services/collector_card_service.dart';
import '../widgets/butler_card_image.dart';

class CollectorCatalogScreen extends StatefulWidget {
  const CollectorCatalogScreen({super.key});

  @override
  State<CollectorCatalogScreen> createState() => _CollectorCatalogScreenState();
}

class _CollectorCatalogScreenState extends State<CollectorCatalogScreen> {
  final _repo = CollectorCardRepository();
  final _svc = CollectorCardService(); // ✅ Works with your collector_card_service.dart
  late Future<List<CollectorCard>> _future;

  @override
  void initState() {
    super.initState();
    _future = _repo.fetchCatalog(onlyEnabled: true, onlyLive: false);
  }

  void _luxSnack(BuildContext ctx, String msg, {bool error = false}) {
    final gold = const Color(0xFFC5A253);
    HapticFeedback.selectionClick();
    ScaffoldMessenger.of(ctx).showSnackBar(
      SnackBar(
        content: Text(
          msg,
          style: TextStyle(
            fontFamily: 'PlayfairDisplay',
            fontWeight: FontWeight.w700,
            color: error ? Colors.white : Colors.black,
          ),
        ),
        backgroundColor: error ? Colors.redAccent.shade200 : gold,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    const gold = Color(0xFFC5A253);

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text(
          'Collector Cards',
          style: TextStyle(
            fontFamily: 'PlayfairDisplay',
            fontWeight: FontWeight.bold,
            color: gold,
          ),
        ),
        backgroundColor: Colors.black,
        elevation: 0,
        iconTheme: const IconThemeData(color: gold),
      ),
      body: FutureBuilder<List<CollectorCard>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(
              child: CircularProgressIndicator(color: gold),
            );
          }
          if (snap.hasError) {
            return Center(
              child: Text(
                '⚠️ Error loading cards: ${snap.error}',
                style: const TextStyle(color: Colors.white70),
              ),
            );
          }

          final cards = snap.data ?? [];
          if (cards.isEmpty) {
            return const Center(
              child: Text(
                'No collector cards available yet.',
                style: TextStyle(color: Colors.white70),
              ),
            );
          }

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
              final c = cards[i];
              final live = c.enabled && c.dropStatus == 'live';

              return GestureDetector(
                onTap: () {
                  if (live) HapticFeedback.lightImpact();
                },
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF121212),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: live ? gold.withOpacity(0.6) : Colors.white12,
                      width: 1.2,
                    ),
                    boxShadow: const [
                      BoxShadow(color: Colors.black54, blurRadius: 8),
                    ],
                  ),
                  child: Column(
                    children: [
                      Expanded(
                        child: ButlerCardImage(
                          path: c.frontPath,
                          version: c.version,
                          cacheId: '${c.id}-front',
                          radius: 12,
                          fit: BoxFit.cover,
                          width: double.infinity,
                        ),
                      ),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: ElevatedButton(
                          onPressed: (!live || uid == null)
                              ? null
                              : () async {
                                  try {
                                    final ok =
                                        await _svc.claim(context, c.id); // ✅ fixed reference
                                    if (!mounted) return;
                                    if (ok) {
                                      _luxSnack(context,
                                          '✨ ${c.name} added to your collection!');
                                    }
                                  } catch (e) {
                                    if (!mounted) return;
                                    _luxSnack(context, 'Error: $e', error: true);
                                  }
                                },
                          style: ElevatedButton.styleFrom(
                            backgroundColor:
                                live ? gold : Colors.grey.shade800,
                            foregroundColor:
                                live ? Colors.black : Colors.white54,
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: Text(
                            live ? 'Claim' : 'Coming Soon',
                            style: const TextStyle(
                              fontFamily: 'PlayfairDisplay',
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
