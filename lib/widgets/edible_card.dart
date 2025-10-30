// lib/widgets/edible_card.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/edible.dart';
import '../widgets/edible_hero_image.dart';
import '../screens/product_detail_screen.dart';

class EdibleCard extends StatelessWidget {
  const EdibleCard({super.key, required this.edible, this.onTap});

  final Edible edible;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // If your model already has a DocumentReference, prefer that:
    // final docRef = edible.ref;
    // Otherwise, build it from the id:
    final docRef = FirebaseFirestore.instance
        .collection('products')
        .doc(edible.id);

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap ??
          () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ProductDetailScreen(productRef: docRef),
                ),
              ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          children: [
            AspectRatio(
              aspectRatio: 3 / 4,
              child: EdibleHeroImage(
                storagePath: edible.heroAiPath,
                artVersion: edible.artVersion,
                cornerRadius: 0, // already clipped by parent
                showGradient: true,
                showWatermark: false,
              ),
            ),
            Positioned(
              left: 10,
              right: 10,
              bottom: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.55),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  edible.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontFamily: 'PlayfairDisplay',
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    height: 1.1,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
