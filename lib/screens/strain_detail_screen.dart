// lib/screens/strain_detail_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'package:geolocator/geolocator.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'bottom_nav_screen.dart';
import '../services/firestore_service.dart';
import 'package:terpene_butler/data/strain_data.dart';

class StrainDetailScreen extends StatefulWidget {
  final Map<String, dynamic> strain;

  const StrainDetailScreen({
    super.key,
    required this.strain,
  });

  @override
  State<StrainDetailScreen> createState() => _StrainDetailScreenState();
}

class _StrainDetailScreenState extends State<StrainDetailScreen> {
  double _rating = 3.0;
  final ValueNotifier<bool> _isFavorite = ValueNotifier(false);
  String _userNote = '';

  /// Stable strain id used across local + cloud
  String get _sid {
    final raw = (widget.strain['id'] ?? widget.strain['name']).toString();
    return raw.toLowerCase().replaceAll(RegExp(r'\s+'), '_');
  }

  @override
  void initState() {
    super.initState();
    _loadFavoriteState();
    _loadNote();
    _trackRecentlyViewed();
    _loadRating();
  }

  // ---------- Hydrate: fill missing fields from local catalog ----------
  Map<String, dynamic> _hydrate(Map<String, dynamic> raw) {
    final Map<String, dynamic> base = Map<String, dynamic>.from(raw);

    // find by id or by name (case-insensitive)
    Map<String, dynamic> found = {};
    final sidLower = _sid;
    final nameLower = (raw['name'] ?? '').toString().toLowerCase();

    for (final s in strainData) {
      final idMatch = (s['id']?.toString().toLowerCase() == sidLower);
      final nameMatch = (s['name']?.toString().toLowerCase() == nameLower &&
          nameLower.isNotEmpty);
      if (idMatch || nameMatch) {
        found = Map<String, dynamic>.from(s);
        break;
      }
    }

    if (found.isNotEmpty) {
      for (final k in const [
        'type',
        'image',
        'description',
        'terpenes',
        'flavors',
        'name'
      ]) {
        final v = base[k];
        if (v == null || (v is String && v.trim().isEmpty)) {
          base[k] = found[k];
        }
      }
    }

    // Always ensure id/name fallbacks
    base['id'] ??= _sid;
    base['name'] ??= 'Unnamed Strain';
    base['type'] ??= 'Unknown Type';
    base['image'] ??= 'placeholder.jpg';
    base['description'] ??= 'No description available.';
    base['terpenes'] ??= const <String>[];
    base['flavors'] ??= const <String>[];
    return base;
  }

  // ---------- Favorite state (Firestore first, then local fallback) ----------
  Future<void> _loadFavoriteState() async {
    // Try Firestore first
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      try {
        final cloudFav =
            await FirestoreService.instance.isFavorite(_sid, uid: uid);
        _isFavorite.value = cloudFav;
        if (cloudFav) return;
      } catch (_) {
        // fall back to local if cloud read fails
      }
    }

    // Fallback to local SharedPreferences
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('favorites');
    if (raw != null) {
      try {
        final List decoded = json.decode(raw);
        final List<Map<String, dynamic>> favorites =
            decoded.map((e) => Map<String, dynamic>.from(e)).toList();
        final found = favorites.any((s) =>
            (s['id']?.toString().toLowerCase() == _sid) ||
            (s['name'] == widget.strain['name']));
        _isFavorite.value = found;
      } catch (_) {
        _isFavorite.value = false;
      }
    } else {
      _isFavorite.value = false;
    }
  }

  Future<void> _toggleFavorite() async {
    HapticFeedback.selectionClick();

    final wasFav = _isFavorite.value;
    final makeFav = !wasFav;

    // Optimistic UI
    _isFavorite.value = makeFav;

    // Update local prefs consistently by _sid
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('favorites');
    List<Map<String, dynamic>> favorites = [];
    if (raw != null) {
      try {
        final List decoded = json.decode(raw);
        favorites = decoded.map((e) => Map<String, dynamic>.from(e)).toList();
      } catch (_) {}
    }
    favorites.removeWhere((s) =>
        (s['id']?.toString().toLowerCase() == _sid) ||
        (s['name'] == widget.strain['name']));

    final rich = _hydrate(widget.strain);
    if (makeFav) {
      favorites.insert(0, {
        'id': _sid,
        'name': rich['name'],
        'type': rich['type'],
        'image': rich['image'],
        'description': rich['description'],
        'terpenes': rich['terpenes'],
        'flavors': rich['flavors'],
      });
    }
    await prefs.setString('favorites', json.encode(favorites));

    // Mirror to Firestore; rollback if it fails
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      try {
        if (makeFav) {
          await FirestoreService.instance.addFavorite(
            {
              'id': _sid,
              'name': rich['name'],
              'type': rich['type'],
              'image': rich['image'],
              'description': rich['description'],
              'terpenes': rich['terpenes'],
              'flavors': rich['flavors'],
            },
            uid: uid,
            strainId: _sid,
          );
        } else {
          await FirestoreService.instance.removeFavorite(_sid, uid: uid);
        }
      } catch (_) {
        // rollback
        _isFavorite.value = wasFav;
        final raw2 = prefs.getString('favorites');
        List<Map<String, dynamic>> favs2 = [];
        if (raw2 != null) {
          try {
            final List decoded = json.decode(raw2);
            favs2 = decoded.map((e) => Map<String, dynamic>.from(e)).toList();
          } catch (_) {}
        }
        favs2.removeWhere((s) => s['id']?.toString().toLowerCase() == _sid);
        if (wasFav) {
          favs2.insert(0, {
            'id': _sid,
            'name': rich['name'],
            'type': rich['type'],
            'image': rich['image'],
            'description': rich['description'],
            'terpenes': rich['terpenes'],
            'flavors': rich['flavors'],
          });
        }
        await prefs.setString('favorites', json.encode(favs2));
      }
    }
  }

  // ---------- Notes (local only; private) ----------
  Future<void> _loadNote() async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'note_$_sid';
    final note = prefs.getString(key) ?? '';
    setState(() => _userNote = note);
  }

  Future<void> _saveNote(String text) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'note_$_sid';
    await prefs.setString(key, text);
    setState(() => _userNote = text);
  }

  void _showNoteDialog() {
    final TextEditingController controller =
        TextEditingController(text: _userNote);

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: Colors.black,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text(
          'My Note',
          style: TextStyle(
              color: Color(0xFFC5A253), fontFamily: 'PlayfairDisplay'),
        ),
        content: TextField(
          controller: controller,
          maxLines: 5,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: 'Write your private note here...',
            hintStyle: const TextStyle(color: Colors.white38),
            filled: true,
            fillColor: Colors.grey.shade900,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child:
                const Text('Cancel', style: TextStyle(color: Colors.white70)),
          ),
          ElevatedButton(
            onPressed: () {
              _saveNote(controller.text.trim());
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFC5A253),
            ),
            child: const Text('Save', style: TextStyle(color: Colors.black)),
          ),
        ],
      ),
    );
  }

  // ---------- Location (for nearby dispensaries) ----------
  Future<void> _getLocation() async {
    if (!await Geolocator.isLocationServiceEnabled()) return;
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return;
      }
    }
    final position = await Geolocator.getCurrentPosition();
    // ignore: avoid_print
    print('📍 Location: ${position.latitude}, ${position.longitude}');
  }

  // ---------- Recently viewed (local + cloud mirror) ----------
  Future<void> _trackRecentlyViewed() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('recently_viewed_strains');
    List<Map<String, dynamic>> history = [];

    if (raw != null) {
      try {
        final decoded = json.decode(raw);
        history = List<Map<String, dynamic>>.from(
          decoded.map((e) => Map<String, dynamic>.from(e)),
        );
      } catch (_) {}
    }

    final rich = _hydrate(widget.strain);

    history.removeWhere((s) =>
        (s['id']?.toString().toLowerCase() == _sid) ||
        (s['name'] == rich['name']));
    history.insert(0, {
      'id': _sid,
      'name': rich['name'],
      'type': rich['type'],
      'image': rich['image'],
      'description': rich['description'],
      'terpenes': rich['terpenes'],
      'flavors': rich['flavors'],
    });
    if (history.length > 10) history = history.sublist(0, 10);

    await prefs.setString('recently_viewed_strains', json.encode(history));

    // Mirror to Firestore (non-blocking)
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      // ignore: unawaited_futures
      FirestoreService.instance.addRecentlyViewed(
        {
          'id': _sid,
          'name': rich['name'],
          'type': rich['type'],
          'image': rich['image'],
          'description': rich['description'],
          'terpenes': rich['terpenes'],
          'flavors': rich['flavors'],
        },
        uid: uid,
        strainId: _sid,
      );
    }
  }

  // ---------- Ratings (store by _sid; mirror to Firestore) ----------
  Future<void> _saveRating(double value) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('strain_ratings');
    Map<String, dynamic> ratings = {};
    if (raw != null) {
      try {
        ratings = Map<String, dynamic>.from(json.decode(raw));
      } catch (_) {}
    }
    ratings[_sid] = value; // use stable id
    await prefs.setString('strain_ratings', json.encode(ratings));

    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      await FirestoreService.instance.addOrUpdateRating(
        strainId: _sid,
        rating: value,
        uid: uid,
      );
    }
  }

  Future<void> _loadRating() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('strain_ratings');
    if (raw != null) {
      try {
        final ratings = Map<String, dynamic>.from(json.decode(raw));
        setState(() {
          _rating = (ratings[_sid] as num?)?.toDouble() ?? 3.0;
        });
      } catch (_) {}
    }
  }

  // ---------- UI helpers ----------
  Color _typeColor(String type) {
    final t = type.toLowerCase();
    if (t.contains('sativa')) return const Color(0xFF2EC27E); // green
    if (t.contains('indica')) return const Color(0xFF6C5CE7); // purple
    return const Color(0xFFE1B12C); // gold for Hybrid/Unknown
  }

  Widget _buildTypePill(String type) {
    final c = _typeColor(type);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: c.withOpacity(0.15),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: c.withOpacity(0.7), width: 1),
      ),
      child: Text(
        type,
        style: TextStyle(
          color: c,
          fontFamily: 'PlayfairDisplay',
          fontSize: 13,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = _hydrate(widget.strain);

    final String name = (data['name'] ?? 'Unnamed Strain') as String;
    final String type = (data['type'] ?? 'Unknown Type') as String;
    final String description =
        data['description']?.toString().trim().isNotEmpty == true
            ? data['description']
            : 'No description available.';
    final String image = (data['image'] ?? 'placeholder.jpg') as String;
    final List<String> terpenes =
        List<String>.from(data['terpenes'] ?? const <String>[]);

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text(
          name,
          style: const TextStyle(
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
            icon: const Icon(Icons.edit_note, color: Color(0xFFC5A253)),
            onPressed: _showNoteDialog,
          ),
          ValueListenableBuilder<bool>(
            valueListenable: _isFavorite,
            builder: (_, isFav, __) => IconButton(
              icon: Icon(
                isFav ? Icons.favorite : Icons.favorite_border,
                color: isFav ? Colors.red : Colors.white70,
              ),
              onPressed: _toggleFavorite,
            ),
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
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildImageCard(image),
              const SizedBox(height: 16),
              _buildTypePill(type),
              const SizedBox(height: 16),
              _buildSectionTitle('Description'),
              _buildDetailText('', description),
              const SizedBox(height: 20),
              _buildSectionTitle('Dominant Terpenes'),
              _buildTerpeneTags(terpenes),
              const SizedBox(height: 20),
              if (_userNote.isNotEmpty) ...[
                _buildSectionTitle('My Note'),
                _buildDetailText('', _userNote),
                const SizedBox(height: 20),
              ],
              _buildSectionTitle('Rate This Strain'),
              _buildRatingSlider(),
              const SizedBox(height: 20),
              _buildLocationButton(),
              _buildFinishButton(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImageCard(String image) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color: const Color(0xFFC5A253).withOpacity(0.6), width: 1),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFC5A253).withOpacity(0.2),
            blurRadius: 10,
            spreadRadius: 1,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.asset(
          'assets/images/strains/$image',
          width: double.infinity,
          height: 200,
          fit: BoxFit.cover,
          errorBuilder: (context, _, __) {
            return Image.asset(
              'assets/images/strains/placeholder.jpg',
              width: double.infinity,
              height: 200,
              fit: BoxFit.cover,
            );
          },
        ),
      ),
    );
  }

  Widget _buildDetailText(String label, String value) {
    return Text(
      value,
      style: const TextStyle(
        fontSize: 14,
        color: Colors.white70,
        fontFamily: 'PlayfairDisplay',
      ),
    );
  }

  Widget _buildSectionTitle(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.bold,
        color: Color(0xFFC5A253),
        fontFamily: 'PlayfairDisplay',
      ),
    );
  }

  Widget _buildTerpeneTags(List<String> terpenes) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: terpenes.map((terpene) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.grey.shade900,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade700),
          ),
          child: Text(
            terpene,
            style: const TextStyle(
              fontSize: 14,
              color: Colors.white,
              fontFamily: 'PlayfairDisplay',
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildRatingSlider() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Slider(
          value: _rating,
          onChanged: (value) {
            HapticFeedback.lightImpact();
            setState(() => _rating = value);
            _saveRating(value);
          },
          min: 0,
          max: 5,
          divisions: 10,
          label: _rating.toStringAsFixed(1),
          activeColor: const Color(0xFFC5A253),
          inactiveColor: Colors.grey.shade800,
        ),
        Text(
          'Rating: ${_rating.toStringAsFixed(1)} / 5',
          style: const TextStyle(
            fontSize: 14,
            color: Colors.white70,
            fontFamily: 'PlayfairDisplay',
          ),
        ),
      ],
    );
  }

  Widget _buildLocationButton() {
    return ElevatedButton.icon(
      onPressed: () {
        _getLocation();
        final hydrated = _hydrate(widget.strain);
        Navigator.pushNamed(
          context,
          'nearby_dispensaries',
          arguments: hydrated['name'],
        );
      },
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFFC5A253),
        foregroundColor: Colors.black,
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        elevation: 6,
      ),
      icon: const Icon(Icons.location_on),
      label: const Text(
        'Find This Strain Nearby',
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.bold,
          fontFamily: 'PlayfairDisplay',
        ),
      ),
    );
  }

  Widget _buildFinishButton() {
    return ElevatedButton(
      onPressed: () async {
        HapticFeedback.selectionClick();
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('onboarding_complete', true);
        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const BottomNavScreen()),
        );
      },
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFFC5A253),
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 32),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        elevation: 8,
      ),
      child: const Text(
        'Finish & Explore',
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.bold,
          color: Colors.black,
          fontFamily: 'PlayfairDisplay',
          letterSpacing: 1.2,
        ),
      ),
    );
  }
}
