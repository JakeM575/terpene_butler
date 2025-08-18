// lib/screens/profile_screen.dart
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../services/firestore_service.dart';
import 'login_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String? selectedEffect;
  List<String> selectedFlavors = [];
  List<String> selectedTerpenes = [];
  int ratedCount = 0;
  int notesCount = 0;

  @override
  void initState() {
    super.initState();
    _loadPrefsOnly(); // local, non-account data
  }

  Future<void> _loadPrefsOnly() async {
    final prefs = await SharedPreferences.getInstance();

    // Read selected preferences
    final effect = prefs.getString('selected_effect');
    final flavors = prefs.getStringList('selected_flavors') ?? [];
    final terps = prefs.getStringList('selected_terpenes') ?? [];

    // Ratings: stored as JSON map {strainId: rating}
    int ratingsLen = 0;
    final ratingsJson = prefs.getString('strain_ratings');
    if (ratingsJson != null && ratingsJson.isNotEmpty) {
      try {
        final decoded = jsonDecode(ratingsJson);
        if (decoded is Map) ratingsLen = decoded.length;
      } catch (_) {}
    }

    // Private notes: any key starting with note_
    int notesLen = 0;
    try {
      notesLen = prefs.getKeys().where((k) => k.startsWith('note_')).length;
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      selectedEffect = effect;
      selectedFlavors = flavors;
      selectedTerpenes = terps;
      ratedCount = ratingsLen;
      notesCount = notesLen;
    });
  }

  Future<void> _clearLocalCache() async {
    final prefs = await SharedPreferences.getInstance();
    final toRemove = <String>[
      'selected_effect',
      'selected_flavors',
      'selected_terpenes',
      'favorites',
      'strain_ratings',
      'recently_viewed_strains',
      'onboarding_complete',
    ];
    for (final k in toRemove) {
      await prefs.remove(k);
    }
    // clear private notes
    final noteKeys = prefs.getKeys().where((k) => k.startsWith('note_')).toList();
    for (final k in noteKeys) {
      await prefs.remove(k);
    }
    await prefs.remove('last_uid');
  }

  Future<void> _logout() async {
    // clear local cache FIRST so the UI doesn't flash old counts
    await _clearLocalCache();
    await FirebaseAuth.instance.signOut();
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  void _pushNamed(String route, {Object? arguments}) {
    HapticFeedback.selectionClick();
    Navigator.pushNamed(context, route, arguments: arguments);
  }

  Widget _tile(String title, String value, VoidCallback? onTap) {
    return InkWell(
      onTap: onTap,
      splashColor: Colors.amber.withOpacity(0.3),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(14),
        margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 20),
        decoration: BoxDecoration(
          color: Colors.grey.shade900,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFC5A253).withOpacity(0.4)),
        ),
        child: Row(
          children: [
            Text(
              '$title:',
              style: const TextStyle(
                fontSize: 16,
                color: Color(0xFFC5A253),
                fontFamily: 'PlayfairDisplay',
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                value.isNotEmpty ? value : 'None saved',
                style: const TextStyle(
                  fontSize: 15,
                  color: Colors.white70,
                  fontFamily: 'PlayfairDisplay',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        iconTheme: const IconThemeData(color: Color(0xFFC5A253)),
        title: RichText(
          text: const TextSpan(
            children: [
              TextSpan(
                text: 'THE TERPENE BUTLER',
                style: TextStyle(
                  fontFamily: 'PlayfairDisplay',
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFFC5A253),
                  letterSpacing: 1.2,
                ),
              ),
              WidgetSpan(
                alignment: PlaceholderAlignment.top,
                child: Padding(
                  padding: EdgeInsets.only(left: 4, top: 2),
                  child: Text(
                    '™',
                    style: TextStyle(
                      fontSize: 12,
                      fontFamily: 'PlayfairDisplay',
                      color: Color(0xFFC5A253),
                    ),
                  ),
                ),
              ),
            ],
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
          padding: const EdgeInsets.only(top: 20, bottom: 40),
          children: [
            // Local preference memory (not account-specific)
            _tile('Desired Effect', selectedEffect ?? '', null),
            _tile('Favorite Flavors', selectedFlavors.join(', '), null),
            _tile('Preferred Terpenes', selectedTerpenes.join(', '), null),
            _tile('Strains Rated', '$ratedCount', null),
            _tile('Private Notes', '$notesCount', null),

            // LIVE: Favorites (guard if uid is null)
            if (uid != null)
              StreamBuilder<List<Map<String, dynamic>>>(
                stream: FirestoreService.instance.favoritesStream(uid: uid),
                builder: (context, snap) {
                  final hasErr = snap.hasError;
                  final list = snap.data ?? const <Map<String, dynamic>>[];
                  final count = hasErr ? 0 : list.length;
                  return _tile('Favorites Saved', '$count', () {
                    _pushNamed('favorites');
                  });
                },
              )
            else
              _tile('Favorites Saved', '0', () {
                HapticFeedback.selectionClick();
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                );
              }),

            // LIVE: Recently Viewed (guard if uid is null)
            if (uid != null)
              StreamBuilder<List<Map<String, dynamic>>>(
                stream: FirestoreService.instance.recentlyViewedStream(uid: uid),
                builder: (context, snap) {
                  final hasErr = snap.hasError;
                  final list = snap.data ?? const <Map<String, dynamic>>[];
                  final count = hasErr ? 0 : list.length;
                  return _tile('Recently Viewed', '$count', () {
                    Navigator.pushNamed(context, 'recently_viewed');
                  });
                },
              )
            else
              _tile('Recently Viewed', '0', () {
                HapticFeedback.selectionClick();
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                );
              }),

            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: ElevatedButton.icon(
                onPressed: _logout,
                icon: const Icon(Icons.logout),
                label: const Text('Log Out'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFC5A253),
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 6,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

