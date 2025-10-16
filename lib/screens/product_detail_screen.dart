// lib/screens/product_detail_screen.dart  (excerpt)
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../widgets/edible_hero_image.dart';

class ProductDetailScreen extends StatelessWidget {
  const ProductDetailScreen({super.key, required this.productRef});
  final DocumentReference<Map<String, dynamic>> productRef;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: productRef.snapshots(),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final product = snap.data!.data()!;
        final type = (product['type'] as String?)?.toLowerCase();

        return Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            title: Text(product['name'] ?? 'Product'),
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (type == 'edible')
                EdibleHeroImage(product: product, cornerRadius: 20)
              else
                // … your existing hero for flowers, etc.
                const SizedBox.shrink(),

              const SizedBox(height: 16),
              Text(
                product['name'] ?? '',
                style: const TextStyle(
                  color: Colors.white,
                  fontFamily: 'PlayfairDisplay',
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                (product['flavor'] as List?)?.join(' · ') ?? '',
                style: TextStyle(color: Colors.white.withOpacity(0.8)),
              ),
              // …rest of your detail UI
            ],
          ),
        );
      },
    );
  }
}

