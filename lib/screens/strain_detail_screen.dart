// lib/screens/strain_detail_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'package:geolocator/geolocator.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../widgets/availability_block.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';

// Share stack
import 'package:terpene_butler/services/share_card_service.dart';
import 'package:terpene_butler/data/terpene_flavor_map.dart';
import 'package:terpene_butler/widgets/share_card.dart';
import '../utils/share_helpers.dart';

// Network + Storage for budshots
import 'package:firebase_storage/firebase_storage.dart';
import 'package:cached_network_image/cached_network_image.dart';

import 'bottom_nav_screen.dart';
import '../services/firestore_service.dart';
import 'package:terpene_butler/models/strain_data.dart';
import '../services/analytics.dart';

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

  // Resolved HTTPS budshot for UI + share
  String? _budshotUrlHttps;

  // Try to map strain flavor strings to known flavor icons.
  List<FlavorIcon> _iconsForFlavors(List<String> flavors) {
    if (flavors.isEmpty) return const <FlavorIcon>[];
    final out = <FlavorIcon>[];
    final seen = <String>{};

    for (final f in flavors) {
      final key = f.toLowerCase().trim();
      final match = TerpeneFlavorMap.iconFor(key);
      if (match != null) {
        final sig = match.asset; // dedupe by asset path
        if (!seen.contains(sig)) {
          out.add(match);
          seen.add(sig);
        }
      }
    }
    return out;
  }

  /// Stable strain id used across local + cloud
  String get _sid {
    final raw = (widget.strain['id'] ?? widget.strain['name']).toString();
    return raw
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), '_')
        .replaceAll(RegExp(r'[^a-z0-9_]+'), '');
  }

  @override
  void initState() {
    super.initState();
    _loadFavoriteState();
    _loadUserNote();
    _trackRecentlyViewed();
    _loadRating();
    _computeMenusEnabled();

    // Resolve budshot + precache after first frame
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final rich = _hydrate(widget.strain);
      final url = await _resolveBudshotHttps(rich);
      if (mounted) {
        setState(() => _budshotUrlHttps = url);
        await _precacheShareAssets(rich, budUrl: url);
      }
    });

    // If UID wasn’t ready on first frame, try again once auth initializes.
    FirebaseAuth.instance.authStateChanges().first.then((user) {
      if (mounted && (user != null)) _loadUserNote();
    });
  }

  /// Hydrate incoming map with any richer local fields (legacy support).
  /// IMPORTANT: do NOT force a placeholder asset here.
  Map<String, dynamic> _hydrate(Map<String, dynamic> raw) {
    final Map<String, dynamic> base = Map<String, dynamic>.from(raw);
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
        'effects',
        'name',
        'budshotUrl', // pass-through if present in seed/Firestore
      ]) {
        final v = base[k];
        if (v == null || (v is String && v.trim().isEmpty)) base[k] = found[k];
      }
    }
    base['id'] ??= _sid;
    base['name'] ??= 'Unnamed Strain';
    base['type'] ??= 'Unknown Type';
    base['image'] ??= ''; // leave empty if not present
    base['description'] ??= 'No description available.';
    base['terpenes'] ??= const <String>[];
    base['flavors'] ??= const <String>[];
    base['effects'] ??= const <String>[];

    // If no budshotUrl given, leave empty; resolver will infer canonical path.
    base['budshotUrl'] ??= '';

    return base;
  }

  // ---------- Budshot resolution ----------
  String _slugify(String input) => input
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'_+'), '_')
      .replaceAll(RegExp(r'^_|_$'), '');

  Future<String?> _resolveBudshotHttps(Map<String, dynamic> rich) async {
    final dynamic raw = rich['budshotUrl'] ?? rich['image'];

    // 1) Already an HTTPS download URL
    if (raw is String && raw.startsWith('https://')) return raw;

    // 2) Convert gs:// to https via SDK
    if (raw is String && raw.startsWith('gs://')) {
      try {
        return await FirebaseStorage.instance.refFromURL(raw).getDownloadURL();
      } catch (_) {/* continue */}
    }

    // 3) Canonical fallback by slug: gs:// → https
    final String name = (rich['name'] ?? '').toString().trim();
    if (name.isEmpty) return null;
    final slug = _slugify(name);
    final gs =
        'gs://terpene-butler.firebasestorage.app/strains/budshots/$slug.png';
    try {
      return await FirebaseStorage.instance.refFromURL(gs).getDownloadURL();
    } catch (_) {
      return null;
    }
  }

  // ---------- State loaders ----------

  Future<void> _loadFavoriteState() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      try {
        final cloudFav =
            await FirestoreService.instance.isFavorite(_sid, uid: uid);
        _isFavorite.value = cloudFav;
        if (cloudFav) return;
      } catch (_) {}
    }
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

  // RC gate for “Check Menus”
  bool _showMenus = false;

  Future<void> _computeMenusEnabled() async {
    final rc = FirebaseRemoteConfig.instance;
    try {
      await rc.setConfigSettings(RemoteConfigSettings(
        fetchTimeout: const Duration(seconds: 8),
        minimumFetchInterval:
            const Duration(seconds: 0), // dev/testing; raise for prod
      ));
      await rc.fetchAndActivate();
    } catch (_) {
      // use cached/default values if fetch fails
    }

    final showJane = rc.getBool('menus_show_jane') ||
        rc.getString('jane_token').trim().isNotEmpty ||
        rc.getString('jane_base_url').trim().isNotEmpty;
    final showDutchie = rc.getBool('menus_show_dutchie');
    final showWeedmaps = rc.getBool('menus_show_weedmaps');
    final showLeafly = rc.getBool('menus_show_leafly');

    if (!mounted) return;
    setState(() {
      _showMenus = showJane || showDutchie || showWeedmaps || showLeafly;
    });
  }

  Future<void> _toggleFavorite() async {
    HapticFeedback.selectionClick();
    final wasFav = _isFavorite.value;
    final makeFav = !wasFav;

    _isFavorite.value = makeFav; // optimistic

    // Local prefs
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
        'image': _budshotUrlHttps ?? rich['image'],
        'description': rich['description'],
        'terpenes': rich['terpenes'],
        'flavors': rich['flavors'],
        'budshotUrl': _budshotUrlHttps ?? (rich['budshotUrl'] ?? ''),
      });
    }
    await prefs.setString('favorites', json.encode(favorites));

    // Cloud mirror
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      try {
        if (makeFav) {
          await FirestoreService.instance.addFavorite(
            {
              'id': _sid,
              'name': rich['name'],
              'type': rich['type'],
              'image': _budshotUrlHttps ?? rich['image'],
              'description': rich['description'],
              'terpenes': rich['terpenes'],
              'flavors': rich['flavors'],
              'budshotUrl': _budshotUrlHttps ?? (rich['budshotUrl'] ?? ''),
            },
            uid: uid,
            strainId: _sid,
          );

          // ✅ Earn event: favorite added
          await FirebaseFirestore.instance
              .collection('user_events')
              .doc(uid)
              .collection('events')
              .add({
            'type': 'favorite_added',
            'sid': _sid,
            'at': FieldValue.serverTimestamp()
          });
        } else {
          await FirestoreService.instance.removeFavorite(_sid, uid: uid);
        }
      } catch (_) {
        // rollback local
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
            'image': _budshotUrlHttps ?? rich['image'],
            'description': rich['description'],
            'terpenes': rich['terpenes'],
            'flavors': rich['flavors'],
            'budshotUrl': _budshotUrlHttps ?? (rich['budshotUrl'] ?? ''),
          });
        }
        await prefs.setString('favorites', json.encode(favs2));
      }
    }
  }

  Future<Map<String, String>> _loadNotesMap(
      SharedPreferences prefs, String uid) async {
    final raw = prefs.getString('strain_notes_$uid');
    if (raw == null || raw.isEmpty) return {};
    try {
      return Map<String, String>.from(jsonDecode(raw));
    } catch (_) {
      return {};
    }
  }

  Future<void> _saveNoteForStrain(String sid, String text) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      debugPrint('notes: no uid; skipping save');
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final map = await _loadNotesMap(prefs, uid);

    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      map.remove(sid);
    } else {
      map[sid] = trimmed;
    }

    final ok = await prefs.setString('strain_notes_$uid', jsonEncode(map));
    if (!ok) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save note. Try again.')),
        );
      }
      debugPrint('notes: setString returned false');
    } else {
      debugPrint('notes: saved for uid=$uid sid=$sid len=${trimmed.length}');
    }
  }

  Future<void> _loadUserNote() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final prefs = await SharedPreferences.getInstance();
    final map = await _loadNotesMap(prefs, uid);
    if (!mounted) return;
    setState(() => _userNote = map[_sid] ?? '');
  }

  Future<void> _saveUserNote(String text) async {
    await _saveNoteForStrain(_sid, text);
    if (!mounted) return;
    setState(() => _userNote = text.trim());

    // ✅ Earn event: note added
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      await FirebaseFirestore.instance
          .collection('user_events')
          .doc(uid)
          .collection('events')
          .add({
        'type': 'note_added',
        'sid': _sid,
        'at': FieldValue.serverTimestamp()
      });
    }
  }

  void _showNoteDialog() {
    final TextEditingController controller =
        TextEditingController(text: _userNote);
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: Colors.black,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text('My Note',
            style: TextStyle(
                color: Color(0xFFC5A253), fontFamily: 'PlayfairDisplay')),
        content: TextField(
          controller: controller,
          maxLines: 5,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: 'Write your private note here...',
            hintStyle: const TextStyle(color: Colors.white38),
            filled: true,
            fillColor: Colors.grey.shade900,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel',
                  style: TextStyle(color: Colors.white70))),
          ElevatedButton(
            onPressed: () async {
              await _saveUserNote(controller.text);
              if (!mounted) return;
              Navigator.pop(context);
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('Note saved')));
            },
            style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFC5A253)),
            child: const Text('Save', style: TextStyle(color: Colors.black)),
          ),
        ],
      ),
    );
  }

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

  Future<void> _trackRecentlyViewed() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('recently_viewed_strains');
    List<Map<String, dynamic>> history = [];
    if (raw != null) {
      try {
        final decoded = json.decode(raw);
        history = List<Map<String, dynamic>>.from(
            decoded.map((e) => Map<String, dynamic>.from(e)));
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
      'image': _budshotUrlHttps ?? rich['image'],
      'description': rich['description'],
      'terpenes': rich['terpenes'],
      'flavors': rich['flavors'],
      'budshotUrl': _budshotUrlHttps ?? (rich['budshotUrl'] ?? ''),
    });
    if (history.length > 10) history = history.sublist(0, 10);
    await prefs.setString('recently_viewed_strains', json.encode(history));

    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      // ignore: unawaited_futures
      FirestoreService.instance.addRecentlyViewed({
        'id': _sid,
        'name': rich['name'],
        'type': rich['type'],
        'image': _budshotUrlHttps ?? rich['image'],
        'description': rich['description'],
        'terpenes': rich['terpenes'],
        'flavors': rich['flavors'],
        'budshotUrl': _budshotUrlHttps ?? (rich['budshotUrl'] ?? ''),
      }, uid: uid, strainId: _sid);
    }
  }

  Future<void> _saveRating(double value) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('strain_ratings');
    Map<String, dynamic> ratings = {};
    if (raw != null) {
      try {
        ratings = Map<String, dynamic>.from(json.decode(raw));
      } catch (_) {}
    }
    ratings[_sid] = value;
    await prefs.setString('strain_ratings', json.encode(ratings));

    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      await FirestoreService.instance
          .addOrUpdateRating(strainId: _sid, rating: value, uid: uid);

      // ✅ Earn event: rating added
      await FirebaseFirestore.instance
          .collection('user_events')
          .doc(uid)
          .collection('events')
          .add({
        'type': 'rating_added',
        'sid': _sid,
        'at': FieldValue.serverTimestamp()
      });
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

  // ---------- Share flow (network budshot first) ----------
  Future<void> _shareStrainCard() async {
    try {
      HapticFeedback.mediumImpact();

      final rich = _hydrate(widget.strain);
      final String name = (rich['name'] ?? 'Unnamed Strain').toString();

      // Resolve/refresh budshot if needed
      final String? budUrl = _budshotUrlHttps ?? await _resolveBudshotHttps(rich);

      // Precaches (best-effort)
      await _precacheShareAssets(rich, budUrl: budUrl);

      // Data: prefer strain values, fallback to defaults
      final List<String> terps = List<String>.from(rich['terpenes'] ?? const <String>[]);
      final String dominant = _inferDominantTerpene(terps);
      final spec = flavorsFor(dominant);
      final List<String> strainFlavors = List<String>.from(rich['flavors'] ?? const <String>[]);
      final icons = _iconsForFlavors(strainFlavors).isNotEmpty
          ? _iconsForFlavors(strainFlavors)
          : spec.icons;

      // Build ShareCard with budshot background (nullable)
      final imageProvider = await budshotProviderFor(
        context: context,
        strainName: name,
        budshotUrlOrGs: budUrl ?? (rich['budshotUrl'] as String?),
        slugify: _slugify,
      );

      final Widget card = ShareCard(
        title: name,
        subtitle: _title(dominant),
        backgroundImage: imageProvider,
      );

      // Delegate capture/share to the hardened service
      await ShareCardService.shareNetworkCard(
        context: context,
        card: card,
        fileName: 'ttb_${_slug(name)}.png',
        text: 'Recommended by The Terpene Butler™ — Luxury Cannabis, Personally Selected.',
      );

      // Earn event: share completed (only after success)
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null) {
        await FirebaseFirestore.instance
            .collection('user_events')
            .doc(uid)
            .collection('events')
            .add({
          'type': 'share_completed',
          'sid': _sid,
          'at': FieldValue.serverTimestamp()
        });
      }
    } catch (e, st) {
      // Surface the real reason, not the legacy message
      debugPrint('share_strain_card error: $e\n$st');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Share failed — $e'),
          backgroundColor: Colors.redAccent.shade200,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }
  
  String _inferDominantTerpene(List<String> terps) {
    if (terps.isEmpty) return 'caryophyllene';
    const known = {
      'caryophyllene',
      'myrcene',
      'limonene',
      'pinene',
      'linalool',
      'humulene',
      'terpinolene',
      'ocimene'
    };
    for (final t in terps) {
      final k = t.toLowerCase().trim();
      if (known.contains(k)) return k;
    }
    return terps.first.toLowerCase().trim();
  }

  Future<void> _precacheShareAssets(Map<String, dynamic> rich,
      {String? budUrl}) async {
    // Try network budshot first
    if (budUrl != null) {
      try {
        await precacheImage(CachedNetworkImageProvider(budUrl), context);
      } catch (_) {/* fallback handled below */}
    }

    // Always precache fallbacks & brand
    await precacheImage(
        const AssetImage('assets/images/monogram_leaf_only_dark.png'), context);
    await precacheImage(
        const AssetImage('assets/images/terpene_butler_logo.png'), context);

    // Icon set
    final terps = List<String>.from(rich['terpenes'] ?? const <String>[]);
    final dom = _inferDominantTerpene(terps);
    for (final f in flavorsFor(dom).icons) {
      await precacheImage(AssetImage(f.asset), context);
    }
  }

  Color _typeColor(String type) {
    final t = type.toLowerCase();
    if (t.contains('sativa')) return const Color(0xFF2EC27E);
    if (t.contains('indica')) return const Color(0xFF6C5CE7);
    return const Color(0xFFE1B12C);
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
            letterSpacing: 0.3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = _hydrate(widget.strain);

    final String name = (data['name'] ?? 'Unnamed Strain') as String;
    final String type = (data['type'] ?? 'Unknown Type') as String;

    // ✅ Treat placeholder as empty
    final String rawDesc = (data['description'] ?? '').toString().trim();
    final bool hasRealDesc = rawDesc.isNotEmpty &&
        !RegExp(r'^no description available\.?$', caseSensitive: false)
            .hasMatch(rawDesc);
    final String description =
        hasRealDesc ? rawDesc : buildAutoDescription(data);

    // Image fields (legacy fallback only; budshot preferred below)
    final String image = (data['image'] ?? '') as String;
    final bool hasImage = (data['hasImage'] == true) ||
        image.startsWith('http') ||
        image.isNotEmpty;

    final List<String> terpenes =
        List<String>.from(data['terpenes'] ?? const <String>[]);

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text(name,
            style: const TextStyle(
                fontFamily: 'PlayfairDisplay',
                fontSize: 20,
                color: Color(0xFFC5A253))),
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Color(0xFFC5A253)),
        elevation: 0,
        actions: [
          IconButton(
              tooltip: 'Share',
              icon: const Icon(Icons.ios_share, color: Color(0xFFC5A253)),
              onPressed: _shareStrainCard),
          IconButton(
              icon: const Icon(Icons.edit_note, color: Color(0xFFC5A253)),
              onPressed: _showNoteDialog),
          ValueListenableBuilder<bool>(
            valueListenable: _isFavorite,
            builder: (_, isFav, __) => IconButton(
              icon: Icon(isFav ? Icons.favorite : Icons.favorite_border,
                  color: isFav ? Colors.red : Colors.white70),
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
              opacity: 0.35),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildImageCard(
                name: name,
                image: image,
                hasImage: hasImage,
                budshotUrl: _budshotUrlHttps ??
                    ((data['budshotUrl'] as String?)?.trim().isEmpty == true
                        ? null
                        : (data['budshotUrl'] as String?)),
              ),
              const SizedBox(height: 16),
              _buildTypePill(type),
              const SizedBox(height: 16),
              _buildSectionTitle('Description'),
              _buildDetailText('', description),
              const SizedBox(height: 20),
              _buildSectionTitle('Dominant Terpenes'),
              _buildTerpeneTags(terpenes),
              const SizedBox(height: 20),

              // 🔗 Availability block (only if RC says show)
              if (_showMenus)
                AvailabilityBlock(
                  strainName: name,
                ),

              if (_userNote.isNotEmpty) ...[
                _buildSectionTitle('My Note'),
                _buildDetailText('', _userNote),
                const SizedBox(height: 20),
              ],
              _buildSectionTitle('Rate This Strain'),
              _buildRatingSlider(),
              const SizedBox(height: 20),
              _buildLocationButton(),
              const SizedBox(height: 14),
              _buildFinishButton(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImageCard({
    required String name,
    required String image,
    required bool hasImage,
    required String? budshotUrl,
  }) {
    Widget child;

    if (budshotUrl != null && budshotUrl.startsWith('http')) {
      // Preferred: resolved network budshot
      child = CachedNetworkImage(
        imageUrl: budshotUrl,
        width: double.infinity,
        height: 200,
        fit: BoxFit.cover,
        fadeInDuration: const Duration(milliseconds: 120),
        placeholder: (c, _) => _placeholderImage(name),
        errorWidget: (c, _, __) => _fallbackOrAsset(name, image, hasImage),
      );
    } else if (hasImage && image.startsWith('http')) {
      // Remote photo (legacy)
      child = Image.network(
        image,
        width: double.infinity,
        height: 200,
        fit: BoxFit.cover,
      );
    } else if (hasImage && image.isNotEmpty) {
      // Bundled asset photo (legacy)
      child = Image.asset(
        'assets/images/strains/$image',
        width: double.infinity,
        height: 200,
        fit: BoxFit.cover,
        errorBuilder: (context, _, __) => _placeholderImage(name),
      );
    } else {
      // No image → premium placeholder
      child = _placeholderImage(name);
    }

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color: const Color(0xFFC5A253).withOpacity(0.6), width: 1),
        boxShadow: [
          BoxShadow(
              color: const Color(0xFFC5A253).withOpacity(0.2),
              blurRadius: 10,
              spreadRadius: 1)
        ],
      ),
      child: ClipRRect(borderRadius: BorderRadius.circular(14), child: child),
    );
  }

  Widget _fallbackOrAsset(String name, String image, bool hasImage) {
    if (hasImage && image.isNotEmpty) {
      return Image.asset(
        'assets/images/strains/$image',
        width: double.infinity,
        height: 200,
        fit: BoxFit.cover,
        errorBuilder: (context, _, __) => _placeholderImage(name),
      );
    }
    return _placeholderImage(name);
  }

  Widget _placeholderImage(String name) {
    return Container(
      width: double.infinity,
      height: 200,
      decoration: const BoxDecoration(
        color: Colors.black,
        image: DecorationImage(
          image: AssetImage('assets/images/monogram_leaf_only_dark.png'),
          fit: BoxFit.cover,
          opacity: 0.25,
        ),
      ),
      alignment: Alignment.bottomLeft,
      padding: const EdgeInsets.all(12),
      child: Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: Color(0xFFC5A253),
          fontFamily: 'PlayfairDisplay',
          fontWeight: FontWeight.w700,
          fontSize: 16,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  String buildAutoDescription(Map<String, dynamic> data) {
    final name = (data['name'] ?? 'This strain').toString();
    final type = (data['type'] ?? '').toString().toLowerCase();
    final terps =
        (data['terpenes'] as List?)?.cast<String>() ?? const <String>[];

    final typeLine = type.contains('indica')
        ? 'an indica-leaning cultivar'
        : type.contains('sativa')
            ? 'a sativa-forward cultivar'
            : 'a balanced hybrid';

    final terpLine = terps.isEmpty
        ? 'with a balanced terpene profile.'
        : 'featuring ${terps.take(3).join(', ')}.';

    return '$name is $typeLine $terpLine';
  }

  Widget _buildDetailText(String label, String value) {
    return Text(value,
        style: const TextStyle(
            fontSize: 14,
            color: Colors.white70,
            fontFamily: 'PlayfairDisplay'));
  }

  Widget _buildSectionTitle(String text) {
    return Text(text,
        style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Color(0xFFC5A253),
            fontFamily: 'PlayfairDisplay'));
  }

  Widget _buildTerpeneTags(List<String> terpenes) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: terpenes
          .map((t) => Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                    color: Colors.grey.shade900,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade700)),
                child: Text(t,
                    style: const TextStyle(
                        fontSize: 14,
                        color: Colors.white,
                        fontFamily: 'PlayfairDisplay')),
              ))
          .toList(),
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
        Text('Rating: ${_rating.toStringAsFixed(1)} / 5',
            style: const TextStyle(
                fontSize: 14,
                color: Colors.white70,
                fontFamily: 'PlayfairDisplay')),
      ],
    );
  }

  Widget _buildLocationButton() {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: ElevatedButton.icon(
        onPressed: () {
          _getLocation();
          final hydrated = _hydrate(widget.strain);
          final String strainName = hydrated['name'] ?? '';
          Analytics.i.findNearbyTapped(strainName);
          Navigator.pushNamed(context, '/nearby_dispensaries',
              arguments: strainName);
        },
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFFC5A253),
          foregroundColor: Colors.black,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          elevation: 6,
        ),
        icon: const Icon(Icons.location_on),
        label: const Text('Find This Strain Nearby',
            style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                fontFamily: 'PlayfairDisplay')),
      ),
    );
  }

  Widget _buildFinishButton() {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: ElevatedButton(
        onPressed: () {
          if (!mounted) return;
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const BottomNavScreen()),
            (route) => false,
          );
        },
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFFC5A253),
          foregroundColor: Colors.black,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          elevation: 8,
        ),
        child: const Text('Finish & Explore',
            style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                fontFamily: 'PlayfairDisplay',
                letterSpacing: 1.2)),
      ),
    );
  }

  String _title(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1).toLowerCase();
  String _slug(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'-+'), '-')
      .replaceAll(RegExp(r'^-|-$'), '');
}

