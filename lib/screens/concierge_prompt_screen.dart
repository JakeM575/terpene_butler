// lib/screens/concierge_prompt_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'dart:convert'; // <-- needed for jsonDecode

import '../services/analytics.dart';
import 'concierge_ai_overlay_screen.dart';

class ConciergePromptScreen extends StatefulWidget {
  const ConciergePromptScreen({super.key});

  @override
  State<ConciergePromptScreen> createState() => _ConciergePromptScreenState();
}

class _ConciergePromptScreenState extends State<ConciergePromptScreen> {
  String? _selectedEffect;
  bool _enabled = true; // RC gate
  bool _loading = true; // UI lock while fetching RC/memory

  final List<String> _effectOptions = const [
    'Relaxed','Happy','Euphoric','Sleepy','Creative','Talkative','Focused','Hungry','Uplifted',
  ];

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    // Log open (use generic logEvent)
    // ignore: unawaited_futures
    Analytics.i.logEvent('concierge_open');

    // Remote Config gate
    final rc = FirebaseRemoteConfig.instance;
    try {
      await rc.setConfigSettings(RemoteConfigSettings(
        fetchTimeout: const Duration(seconds: 8),
        minimumFetchInterval: Duration.zero, // dev; raise for prod
      ));
      await rc.fetchAndActivate();
      _enabled = rc.getBool('concierge_enabled');
    } catch (_) {
      _enabled = true; // fail-open for dev
    }

    // Preselect last effect (memory)
    String? last;
    try {
      final prefs = await SharedPreferences.getInstance();
      last = prefs.getString('last_selected_effect');
      if (last != null && !_effectOptions.contains(last)) last = null;
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      _selectedEffect = last;
      _loading = false;
    });

    if (!_enabled && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Concierge is unavailable right now.')),
      );
    }
  }

  Future<void> _onSelect(String effect) async {
    HapticFeedback.selectionClick();
    setState(() => _selectedEffect = effect);
    // ignore: unawaited_futures
    Analytics.i.logEvent('concierge_effect_selected', {'effect': effect});

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('last_selected_effect', effect);
    } catch (_) {}
  }

  Future<void> _continue() async {
    if (!_enabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Concierge is disabled. Try later.')),
      );
      // ignore: unawaited_futures
      Analytics.i.logEvent('concierge_continue_blocked');
      return;
    }

    final e = _selectedEffect;
    if (e == null) {
      HapticFeedback.heavyImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pick how you want to feel first.')),
      );
      // ignore: unawaited_futures
      Analytics.i.logEvent('concierge_continue_no_selection');
      return;
    }

    HapticFeedback.mediumImpact();
    // ignore: unawaited_futures
    Analytics.i.logEvent('concierge_continue_tapped', {'effect': e});

    // Gather lightweight context for overlay (extend as needed)
    final ctx = await _gatherContext();

    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ConciergeAiOverlayScreen(
          effect: e,
          // These are supported if you pasted the updated overlay I gave you.
          favorites: ctx.favorites,
          recent: ctx.recent,
          topTerpenes: ctx.topTerpenes,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final disabled = !_enabled || _loading;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text(
          'Your Cannabis Concierge',
        style: TextStyle(
            fontFamily: 'PlayfairDisplay',
            fontSize: 20,
            color: Color(0xFFC5A253),
          ),
        ),
        backgroundColor: Colors.black,
        elevation: 0,
        iconTheme: const IconThemeData(color: Color(0xFFC5A253)),
      ),
      body: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/images/monogram_leaf_only_dark.png'),
            fit: BoxFit.cover,
            opacity: 0.34,
          ),
        ),
        child: _loading
            ? const Center(
                child: CircularProgressIndicator(color: Color(0xFFC5A253)))
            : ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  const Text(
                    'What are you hoping to feel tonight?',
                    style: TextStyle(
                      fontSize: 20,
                      color: Colors.white,
                      fontFamily: 'PlayfairDisplay',
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 20),
                  ..._effectOptions.map((effect) => Semantics(
                        button: true,
                        selected: _selectedEffect == effect,
                        label: 'Effect $effect',
                        child: GestureDetector(
                          onTap: disabled ? null : () => _onSelect(effect),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            margin: const EdgeInsets.symmetric(vertical: 8),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: _selectedEffect == effect
                                  ? const Color(0xFFC5A253).withOpacity(0.2)
                                  : Colors.grey.shade900,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: _selectedEffect == effect
                                    ? const Color(0xFFC5A253)
                                    : Colors.grey.shade800,
                                width: 1.5,
                              ),
                              boxShadow: _selectedEffect == effect
                                  ? [
                                      BoxShadow(
                                        color: const Color(0xFFC5A253)
                                            .withOpacity(0.3),
                                        blurRadius: 12,
                                        spreadRadius: 1,
                                      ),
                                    ]
                                  : [],
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  effect,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontFamily: 'PlayfairDisplay',
                                  ),
                                ),
                                if (_selectedEffect == effect)
                                  const Icon(Icons.check,
                                      color: Color(0xFFC5A253)),
                              ],
                            ),
                          ),
                        ),
                      )),
                  const SizedBox(height: 30),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: disabled ? null : _continue,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFC5A253),
                        foregroundColor: Colors.black,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        elevation: disabled ? 0 : 6,
                      ),
                      child: const Text(
                        'Continue',
                        style: TextStyle(
                          color: Colors.black,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'PlayfairDisplay',
                        ),
                      ),
                    ),
                  ),
                  if (!_enabled) ...[
                    const SizedBox(height: 12),
                    const Text(
                      'Concierge is paused. Try again soon.',
                      style: TextStyle(color: Colors.white54),
                    ),
                  ],
                ],
              ),
      ),
    );
  }

  /// Gather lightweight context for the overlay (favorites, recent, top terpenes).
  Future<_ConciergeContext> _gatherContext() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      final favRaw = prefs.getString('favorites');
      final recentRaw = prefs.getString('recently_viewed_strains');

      final favorites = <Map<String, dynamic>>[];
      final recent = <Map<String, dynamic>>[];

      if (favRaw != null && favRaw.isNotEmpty) {
        try {
          final list = (jsonDecode(favRaw) as List)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          favorites.addAll(list.take(10));
        } catch (_) {}
      }
      if (recentRaw != null && recentRaw.isNotEmpty) {
        try {
          final list = (jsonDecode(recentRaw) as List)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          recent.addAll(list.take(10));
        } catch (_) {}
      }

      final topTerps = _computeTopTerpenes(favorites, recent);
      return _ConciergeContext(favorites, recent, topTerps);
    } catch (_) {
      return const _ConciergeContext([], [], []);
    }
  }

  List<String> _computeTopTerpenes(
      List<Map<String, dynamic>> favs, List<Map<String, dynamic>> recents) {
    final counts = <String, int>{};
    void bump(List<dynamic>? terps) {
      for (final t in (terps ?? const [])) {
        final k = t.toString().toLowerCase().trim();
        if (k.isEmpty) continue;
        counts[k] = (counts[k] ?? 0) + 1;
      }
    }

    for (final m in favs) {
      bump(m['terpenes'] as List?);
    }
    for (final m in recents) {
      bump(m['terpenes'] as List?);
    }

    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return sorted.take(3).map((e) => e.key).toList();
  }
}

class _ConciergeContext {
  final List<Map<String, dynamic>> favorites;
  final List<Map<String, dynamic>> recent;
  final List<String> topTerpenes;
  const _ConciergeContext(this.favorites, this.recent, this.topTerpenes);
}
