// lib/screens/home_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'strain_detail_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const gold = Color(0xFFC5A253);

  String greeting = '';
  String? effect;
  List<String> flavors = [];
  List<String> terpenes = [];
  List<Map<String, dynamic>> recentStrains = [];

  @override
  void initState() {
    super.initState();
    _generateGreeting();
    _loadMemory();
  }

  void _generateGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) {
      greeting = 'Good morning';
    } else if (hour < 17) {
      greeting = 'Good afternoon';
    } else {
      greeting = 'Good evening';
    }
  }

  Future<void> _loadMemory() async {
    final prefs = await SharedPreferences.getInstance();

    setState(() {
      effect = prefs.getString('selected_effect');
      flavors = prefs.getStringList('selected_flavors') ?? [];
      terpenes = prefs.getStringList('selected_terpenes') ?? [];

      final raw = prefs.getString('recently_viewed_strains');
      if (raw != null) {
        try {
          final List decoded = json.decode(raw);
          recentStrains = decoded
              .map<Map<String, dynamic>>((e) => Map<String, dynamic>.from(e))
              .take(3)
              .toList();
        } catch (_) {}
      }
    });
  }

  // --- Image helpers (URL | asset | placeholder) ---
  bool _hasImage(Map<String, dynamic> m) {
    final img = (m['image'] ?? '').toString();
    return (m['hasImage'] == true) || img.startsWith('http') || img.isNotEmpty;
  }

  Widget _placeholderThumb(String name, {double w = 100, double h = 100}) {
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
      padding: const EdgeInsets.all(8),
      child: Text(
        name,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: gold,
          fontFamily: 'PlayfairDisplay',
          fontWeight: FontWeight.w700,
          fontSize: 12,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  Widget _thumb(Map<String, dynamic> strain, {double w = 100, double h = 100}) {
    final name = (strain['name'] ?? '').toString();
    final img = (strain['image'] ?? '').toString();
    final isUrl = img.startsWith('http');
    final has = _hasImage(strain) && img.isNotEmpty;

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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        title: Text(
          '$greeting 👋',
          style: const TextStyle(
            fontSize: 20,
            fontFamily: 'PlayfairDisplay',
            fontWeight: FontWeight.bold,
            color: gold,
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
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Your Butler Remembers:',
              style: TextStyle(
                fontFamily: 'PlayfairDisplay',
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: gold,
              ),
            ),
            const SizedBox(height: 10),
            if (effect != null && effect!.isNotEmpty)
              _buildMemoryTile('Desired Effect', effect!),
            if (flavors.isNotEmpty)
              _buildMemoryTile('Favorite Flavors', flavors.join(', ')),
            if (terpenes.isNotEmpty)
              _buildMemoryTile('Preferred Terpenes', terpenes.join(', ')),
            const SizedBox(height: 20),
            const Text(
              'Recently Viewed:',
              style: TextStyle(
                fontFamily: 'PlayfairDisplay',
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: gold,
              ),
            ),
            const SizedBox(height: 10),
            if (recentStrains.isEmpty)
              const Text(
                'No recent activity yet.',
                style: TextStyle(
                  fontFamily: 'PlayfairDisplay',
                  fontSize: 14,
                  color: Colors.white70,
                ),
              ),
            ...recentStrains.map(_buildStrainCard),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: () {
                HapticFeedback.lightImpact();
                Navigator.pushNamed(context, '/concierge_recommendation',
                    arguments: {'effect': effect});
              },
              icon: const Icon(Icons.auto_awesome),
              label: const Text('Your Butler Recommends'),
              style: ElevatedButton.styleFrom(
                backgroundColor: gold,
                foregroundColor: Colors.black,
                padding:
                    const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
            ),
            const SizedBox(height: 30),
            const Text(
              'Butler’s Daily Pick:',
              style: TextStyle(
                fontFamily: 'PlayfairDisplay',
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: gold,
              ),
            ),
            const SizedBox(height: 12),
            _buildDailyPick(),
          ],
        ),
      ),
    );
  }

  Widget _buildMemoryTile(String title, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(
        '$title: $value',
        style: const TextStyle(
          fontFamily: 'PlayfairDisplay',
          fontSize: 14,
          color: Colors.white70,
        ),
      ),
    );
  }

  Widget _buildStrainCard(Map<String, dynamic> strain) {
    final name = (strain['name'] ?? 'Unnamed').toString();
    final type = (strain['type'] ?? 'Unknown').toString();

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
        margin: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: Colors.grey.shade900,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: gold.withOpacity(0.4), width: 1),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius:
                  const BorderRadius.horizontal(left: Radius.circular(12)),
              child: _thumb(strain, w: 100, h: 100),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        color: Colors.white,
                        fontFamily: 'PlayfairDisplay',
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      type,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Colors.white70,
                        fontFamily: 'PlayfairDisplay',
                      ),
                    ),
                  ],
                ),
              ),
            )
          ],
        ),
      ),
    );
  }

  Widget _buildDailyPick() {
    // Use placeholder by default (no asset dependency). If you later
    // set a real image URL or asset filename, it will render automatically.
    return _buildStrainCard({
      'name': 'Permanent Marker',
      'image': '', // empty -> placeholder
      'hasImage': false,
      'type': 'Hybrid',
      'terpenes': ['Limonene', 'Caryophyllene', 'Linalool'],
      'description':
          'A powerful hybrid with bright, citrusy notes and long-lasting relaxation.',
    });
  }
}
