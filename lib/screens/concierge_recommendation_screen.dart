import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/strain_data.dart';

class ConciergeRecommendationScreen extends StatelessWidget {
  final String effect;

  const ConciergeRecommendationScreen({super.key, required this.effect});

  // Safe number parser
  double _asDouble(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? 0.0;
    return 0.0;
  }

  List<Map<String, dynamic>> getRecommendedStrains() {
    final List<Map<String, dynamic>> allStrains = strainData;

    final e = effect.toLowerCase().trim();
    final matching = allStrains.where((strain) {
      final description = (strain['description'] ?? '').toString().toLowerCase();
      return description.contains(e);
    }).toList();

    // Sort by numeric rating desc, safely
    matching.sort((a, b) => _asDouble(b['rating']).compareTo(_asDouble(a['rating'])));
    return matching.take(3).toList();
  }

  @override
  Widget build(BuildContext context) {
    final recommendations = getRecommendedStrains();

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text(
          'Your Butler Recommends',
          style: TextStyle(
            fontFamily: 'PlayfairDisplay',
            fontSize: 20,
            color: Color(0xFFC5A253),
          ),
        ),
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Color(0xFFC5A253)),
        elevation: 0,
      ),
      body: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/images/monogram_leaf_only_dark.png'),
            fit: BoxFit.cover,
            opacity: 0.34,
          ),
        ),
        child: ListView.builder(
          padding: const EdgeInsets.all(20),
          itemCount: recommendations.length,
          itemBuilder: (context, index) {
            final strain = recommendations[index];

            return Container(
              margin: const EdgeInsets.only(bottom: 20),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.grey.shade900.withOpacity(0.9),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFC5A253), width: 1.2),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFC5A253).withOpacity(0.2),
                    blurRadius: 12,
                    spreadRadius: 1,
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    (strain['name'] ?? 'Unnamed Strain').toString(),
                    style: const TextStyle(
                      fontFamily: 'PlayfairDisplay',
                      fontSize: 18,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    (strain['description'] ?? 'No description.').toString(),
                    style: const TextStyle(
                      fontSize: 14,
                      color: Colors.white70,
                      fontFamily: 'PlayfairDisplay',
                    ),
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton(
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      Navigator.pushNamed(
                        context,
                        '/strain_detail', // ✅ add leading slash
                        arguments: strain,
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFC5A253),
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(
                        vertical: 12, horizontal: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      'View Strain Details',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'PlayfairDisplay',
                      ),
                    ),
                  )
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
