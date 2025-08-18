import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'strain_detail_screen.dart'; // 🔧 Required for direct navigation

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  List<Map<String, dynamic>> favoriteStrains = [];

  @override
  void initState() {
    super.initState();
    _loadFavorites();
  }

  Future<void> _loadFavorites() async {
    final prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString('favorites');
    if (raw != null) {
      try {
        final List decoded = json.decode(raw);
        final List<Map<String, dynamic>> mapped =
            decoded.whereType<Map<String, dynamic>>().toList();
        setState(() => favoriteStrains = mapped);
      } catch (_) {
        setState(() => favoriteStrains = []);
      }
    }
  }

  Future<void> _toggleFavorite(Map<String, dynamic> strain) async {
    HapticFeedback.selectionClick();
    final prefs = await SharedPreferences.getInstance();
    final List<Map<String, dynamic>> current = [...favoriteStrains];

    final already = current.any((s) => s['name'] == strain['name']);
    if (already) {
      current.removeWhere((s) => s['name'] == strain['name']);
    } else {
      current.add(strain);
    }

    setState(() {
      favoriteStrains = current;
    });
    await prefs.setString('favorites', json.encode(current));
  }

  void _shareFavorites() {
    if (favoriteStrains.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No favorites to share')),
      );
      return;
    }

    final strainNames = favoriteStrains.map((s) => '• ${s['name']}').join('\n');

    final message = '''
Here are my favorite cannabis strains curated with The Terpene Butler 🍃✨

$strainNames

Explore your perfect match:
www.terpenebutler.app
''';

    Share.share(message);
  }

  bool _isFavorite(Map<String, dynamic> strain) {
    return favoriteStrains.any((s) => s['name'] == strain['name']);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text(
          'Your Favorites',
          style: TextStyle(
            fontFamily: 'PlayfairDisplay',
            fontSize: 20,
            color: Color(0xFFC5A253),
          ),
        ),
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Color(0xFFC5A253)),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.share, color: Color(0xFFC5A253)),
            onPressed: _shareFavorites,
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/images/monogram_leaf_only_dark.png'),
            fit: BoxFit.cover,
            opacity: 0.35,
          ),
        ),
        child: favoriteStrains.isEmpty
            ? const Center(
                child: Text(
                  'No favorites yet.',
                  style: TextStyle(
                    fontFamily: 'PlayfairDisplay',
                    fontSize: 16,
                    color: Colors.white70,
                  ),
                ),
              )
            : ListView.builder(
                itemCount: favoriteStrains.length,
                itemBuilder: (context, index) {
                  final strain = favoriteStrains[index];
                  return GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => StrainDetailScreen(strain: strain),
                        ),
                      );
                    },
                    child: Container(
                      margin: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade900,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: const Color(0xFFC5A253).withOpacity(0.4),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFC5A253).withOpacity(0.25),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: const BorderRadius.horizontal(
                                left: Radius.circular(12)),
                            child: Image.asset(
                              'assets/images/strains/${strain['image'] ?? 'og-kush.jpg'}',
                              width: 100,
                              height: 100,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) {
                                return Container(
                                  width: 100,
                                  height: 100,
                                  color: Colors.grey.shade800,
                                  child: const Icon(
                                    Icons.image_not_supported,
                                    color: Colors.white54,
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(vertical: 12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    strain['name'] ?? 'Unnamed Strain',
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                      fontFamily: 'PlayfairDisplay',
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    strain['type'] ?? '',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      color: Colors.white70,
                                      fontFamily: 'PlayfairDisplay',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          IconButton(
                            icon: Icon(
                              _isFavorite(strain)
                                  ? Icons.favorite
                                  : Icons.favorite_border,
                              color: const Color(0xFFC5A253),
                            ),
                            onPressed: () => _toggleFavorite(strain),
                          )
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

