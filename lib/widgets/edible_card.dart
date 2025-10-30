// lib/widgets/edible_card.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/edible.dart';
import '../widgets/edible_hero_image.dart';
import '../screens/product_detail_screen.dart';

class EdibleCard extends StatelessWidget {
  const EdibleCard({
    super.key,
    required this.edible,
    this.onTap,
  });

  final Edible edible;
  final VoidCallback? onTap;

  static final BorderRadius _radius = BorderRadius.circular(16); // reuse

  @override
  Widget build(BuildContext context) {
    final docRef = FirebaseFirestore.instance.collection('products').doc(edible.id);
    final displayName = edible.name.isEmpty ? 'Untitled' : edible.name;

    return Semantics(
      button: true,
      label: '$displayName edible', // keep SR consistent with UI fallback
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: _radius,
          // choose one vibe:
          splashFactory: NoSplash.splashFactory, // stealth-luxe; or InkSparkle.splashFactory
          onTap: onTap ??
              () {
                HapticFeedback.selectionClick();
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ProductDetailScreen(productRef: docRef),
                  ),
                );
              },
          child: ClipRRect(
            borderRadius: _radius,
            child: Stack(
              alignment: Alignment.bottomCenter,
              children: [
                // Image
                AspectRatio(
                  aspectRatio: 3 / 4,
                  child: Hero(
                    tag: 'edible-${edible.id}', // ensure detail screen uses the same
                    flightShuttleBuilder: (ctx, anim, dir, from, to) => to.widget,
                    child: EdibleHeroImage(
                      storagePath: edible.heroAiPath,
                      artVersion: edible.artVersion,
                      cornerRadius: 0, // parent clips
                      showGradient: true,
                      showWatermark: false,
                    ),
                  ),
                ),

                // Title pill
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontFamily: 'PlayfairDisplay',
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                        height: 1.1,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
