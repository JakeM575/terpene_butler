// lib/screens/profile_screen.dart
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../main.dart' show routeObserver; // ensure registered in MaterialApp
import '../services/firestore_service.dart';
import '../widgets/butler_connect_card.dart';
import 'login_screen.dart';
import '../widgets/profile_notifications_section.dart';
import '../services/analytics.dart';
import '../services/butler_connect_service.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> with RouteAware {
  String? selectedEffect;
  List<String> selectedFlavors = [];
  List<String> selectedTerpenes = [];
  int ratedCount = 0;
  int notesCount = 0;

  // Butler Connect opt-in
  bool _connectEnabled = false;

  // One-shot impression per visible session of this screen
  bool _sentImpressionThisView = false;

  // Avoid double join/leave spam
  bool _joinedThisSession = false;

  String _notesKey(String uid) => 'strain_notes_$uid';

  static const gold = Color(0xFFC5A253);

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute) {
      routeObserver.subscribe(this, route);
    }
  }

  @override
  void dispose() {
    routeObserver.unsubscribe(this);
    super.dispose();
  }

  // ---- RouteAware hooks (screen visibility) ----
  @override
  void didPush() => _onScreenVisible();
  @override
  void didPopNext() => _onScreenVisible();
  @override
  void didPushNext() => _onScreenHidden();
  @override
  void didPop() => _onScreenHidden();

  void _onScreenVisible() {
    _sentImpressionThisView = false;
    if (_connectEnabled && !_joinedThisSession) {
      _joinedThisSession = true;
      Analytics.i.connectJoin();
    }
  }

  void _onScreenHidden() {
    if (_connectEnabled && _joinedThisSession) {
      _joinedThisSession = false;
      Analytics.i.connectLeave();
    }
  }

  Future<void> _init() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      await _migrateLegacyNotes(uid); // idempotent
    }
    await _loadPrefsOnly();
    await _loadConnectOptIn();
  }

  // Reads local cache for quick UI; source of truth is Firestore via ButlerConnectService
  Future<void> _loadConnectOptIn() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _connectEnabled = prefs.getBool('butler_connect_opt_in') ?? false;
    });
  }

  // 🔗 Live: write Firestore + local cache, trigger matches, haptic
  Future<void> _setConnectOptIn(bool val) async {
    final prefs = await SharedPreferences.getInstance();

    // Persist local (legacy compatibility)
    await prefs.setBool('butler_connect_opt_in', val);

    // Live backend toggle
    try {
      await ButlerConnectService.i.setJoin(val);

      // 🔑 Analytics: track opt-in/out immediately
      if (val) {
        Analytics.i.connectJoin();
      } else {
        Analytics.i.connectLeave();
      }
    } catch (_) {
      // Revert local toggle if backend fails to keep UX honest
      await prefs.setBool('butler_connect_opt_in', !val);
      if (!mounted) return;
      setState(() => _connectEnabled = !val);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to update Butler Connect. Try again soon.'),
        ),
      );
      return;
    }

    if (!mounted) return;
    setState(() => _connectEnabled = val);
    HapticFeedback.selectionClick();
  }

  Future<void> _loadPrefsOnly() async {
    final prefs = await SharedPreferences.getInstance();

    // Read selected preferences
    final effectsList = prefs.getStringList('selected_effects');
    final effect = (effectsList != null && effectsList.isNotEmpty)
        ? effectsList.join(' + ')
        : prefs.getString('selected_effect'); // legacy fallback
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

    // Private notes count
    int notesLen = 0;
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null) {
        final raw = prefs.getString(_notesKey(uid));
        if (raw != null && raw.isNotEmpty) {
          final decoded = jsonDecode(raw);
          if (decoded is Map) notesLen = decoded.length;
        }
      } else {
        notesLen = prefs.getKeys().where((k) => k.startsWith('note_')).length;
      }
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

  Future<void> _migrateLegacyNotes(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    final legacyKeys =
        prefs.getKeys().where((k) => k.startsWith('note_')).toList();
    if (legacyKeys.isEmpty) return;

    final key = _notesKey(uid);
    final currentRaw = prefs.getString(key);
    final Map<String, dynamic> map = currentRaw == null
        ? <String, dynamic>{}
        : Map<String, dynamic>.from(jsonDecode(currentRaw));

    for (final k in legacyKeys) {
      final strainId = k.substring('note_'.length);
      final val = prefs.getString(k);
      if (val != null && val.isNotEmpty) {
        map[strainId] = val;
      }
    }

    await prefs.setString(key, jsonEncode(map));
    for (final k in legacyKeys) {
      await prefs.remove(k);
    }
  }

  Future<void> _clearLocalCache() async {
    final prefs = await SharedPreferences.getInstance();
    final toRemove = <String>[
      'selected_effect',
      'selected_effects',
      'selected_flavors',
      'selected_terpenes',
      'favorites',
      'strain_ratings',
      'recently_viewed_strains',
      'onboarding_complete',
      // intentionally NOT removing notes or butler_connect_opt_in
    ];
    for (final k in toRemove) {
      await prefs.remove(k);
    }
  }

  Future<void> _logout() async {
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
      splashColor: gold.withOpacity(0.25), // brand ripple
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(14),
        margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 20),
        decoration: BoxDecoration(
          color: Colors.grey.shade900,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: gold.withOpacity(0.4)),
        ),
        child: Row(
          children: [
            Text(
              '$title:',
              style: const TextStyle(
                fontSize: 16,
                color: gold,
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

  // 🔗 Butler Connect live section (Profile-embedded)
  Widget _butlerConnectSection() {
    if (!_connectEnabled) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.grey.shade900,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: gold.withOpacity(0.4)),
      ),
      child: StreamBuilder(
        stream: ButlerConnectService.i.watchMatches(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Text(
              'The Butler is tidying up matches. Please try again shortly.',
              style: TextStyle(color: Colors.white70),
            );
          }
          final peers = (snapshot.data ?? []);

          // Empty state
          if (peers.isEmpty) {
            if (!_sentImpressionThisView) {
              Analytics.i.connectImpression(peersShown: 0);
              _sentImpressionThisView = true;
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Butler Connect',
                  style: TextStyle(
                    color: gold,
                    fontFamily: 'PlayfairDisplay',
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'No introductions yet. The Butler is looking for a good match…',
                  style: TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton(
                    onPressed: () async {
                      HapticFeedback.lightImpact();
                      try {
                        await ButlerConnectService.i.refreshMatches(); // recompute in us-west4
                      } catch (_) {}
                    },
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: gold.withOpacity(0.6)),
                      foregroundColor: gold,
                    ),
                    child: const Text('Refresh Matches'),
                  ),
                ),
              ],
            );
          }

          // Non-empty: one-shot impression per visible session
          if (!_sentImpressionThisView) {
            Analytics.i.connectImpression(peersShown: peers.length);
            _sentImpressionThisView = true;
          }

          final p = peers.first; // best match
          return FutureBuilder<String>(
          future: ButlerConnectService.i.aliasFor(p.peerUid),
            builder: (context, aliasSnap) {
              final alias = aliasSnap.data ?? 'Guest';
              return ButlerConnectCard(
                matchUid: p.peerUid,
                matchName: alias,
                sharedTerpenes: p.sharedTerpenes,
                sharedVibe: p.sharedEffects.isNotEmpty
                    ? p.sharedEffects.join(' + ')
                    : 'Shared vibe detected',
                sharedStrains: const <String>[],
              );
            },
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;

    // clamp long effect label
    final effectLabel = () {
      final e = selectedEffect ?? '';
      return e.length > 40 ? '${e.substring(0, 40)}…' : e;
    }();

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        iconTheme: const IconThemeData(color: gold),
        title: RichText(
          text: const TextSpan(
            children: [
              TextSpan(
                text: 'THE TERPENE BUTLER',
                style: TextStyle(
                  fontFamily: 'PlayfairDisplay',
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: gold,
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
                      color: gold,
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
            _tile('Desired Effect', effectLabel, () {
              _pushNamed('/explore_effects');
            }),
            _tile('Favorite Flavors', selectedFlavors.join(', '), () {
              _pushNamed('/flavor_selection');
            }),
            _tile('Preferred Terpenes', selectedTerpenes.join(', '), () {
              _pushNamed('/terpene_catalog');
            }),
            _tile('Strains Rated', '$ratedCount', () {
              Navigator.pushNamed(context, '/rated_strains');
            }),
            _tile('Private Notes', '$notesCount', () {
              Navigator.pushNamed(context, '/notes_list');
            }),
            _tile('Collector Cards', 'View & claim', () {
              _pushNamed('/cards/catalog');
            }),
            _tile('My Collection', 'Your claimed cards', () {
              _pushNamed('/cards/mine');
            }),

            // Butler Connect toggle
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.grey.shade900,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: gold.withOpacity(0.4)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.link, color: gold),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Join Butler Connect',
                      style: TextStyle(
                        color: Colors.white,
                        fontFamily: 'PlayfairDisplay',
                        fontSize: 15,
                      ),
                    ),
                  ),
                  Switch(
                    value: _connectEnabled,
                    activeThumbColor: gold,
                    onChanged: (v) => _setConnectOptIn(v),
                  ),
                ],
              ),
            ),

            // Live matches
            _butlerConnectSection(),

            // LIVE: Favorites
            if (uid != null)
              StreamBuilder<List<Map<String, dynamic>>>(
                stream: FirestoreService.instance.favoritesStream(uid: uid),
                builder: (context, snap) {
                  final hasErr = snap.hasError;
                  final list = snap.data ?? const <Map<String, dynamic>>[];
                  final count = hasErr ? 0 : list.length;
                  return _tile('Favorites Saved', '$count', () {
                    _pushNamed('/favorites');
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

            // LIVE: Recently Viewed
            if (uid != null)
              StreamBuilder<List<Map<String, dynamic>>>(
                stream: FirestoreService.instance.recentlyViewedStream(uid: uid),
                builder: (context, snap) {
                  final hasErr = snap.hasError;
                  final list = snap.data ?? const <Map<String, dynamic>>[];
                  final count = hasErr ? 0 : list.length;
                  return _tile('Recently Viewed', '$count', () {
                    _pushNamed('/recently_viewed');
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

            // Daily reminder section
            const ProfileNotificationsSection(),

            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: ElevatedButton.icon(
                onPressed: _logout,
                icon: const Icon(Icons.logout),
                label: const Text('Log Out'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: gold,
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
