// lib/screens/terpene_profile_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../services/firestore_service.dart';
import '../services/analytics.dart';

class TerpeneProfileScreen extends StatefulWidget {
  final List<String>? selectedTerpenes; // legacy
  final String? effect;                 // legacy

  const TerpeneProfileScreen({
    super.key,
    this.selectedTerpenes,
    this.effect,
  });

  @override
  State<TerpeneProfileScreen> createState() => _TerpeneProfileScreenState();
}

class _TerpeneProfileScreenState extends State<TerpeneProfileScreen> {
  // ───────── Constants / Keys
  static const _kPrefsSelectedEffects = 'selected_effects';
  static const _kPrefsSelectedTerpenes = 'selected_terpenes';
  static const _gold = Color(0xFFC5A253);

  // Effect → Terpenes mapping (seeded; replace/extend from data later)
  final Map<String, List<String>> effectToTerpenes = const {
    'Relaxed':   ['Myrcene', 'Caryophyllene', 'Linalool'],
    'Energetic': ['Pinene', 'Terpinolene', 'Limonene'],
    'Happy':     ['Limonene', 'Myrcene'],
    'Focused':   ['Pinene', 'Limonene'],
    'Creative':  ['Linalool', 'Terpinolene'],
    'Euphoric':  ['Caryophyllene', 'Limonene'],
    'Talkative': ['Limonene', 'Ocimene'],
    'Sleepy':    ['Myrcene', 'Linalool'],
    'Hungry':    ['Myrcene', 'Caryophyllene', 'Limonene'],
  };

  final Map<String, String> terpeneDescriptions = const {
    'Limonene':      'Citrusy, mood-lifting, found in citrus peels.',
    'Myrcene':       'Earthy, sedating, found in mangoes and hops.',
    'Linalool':      'Floral, calming, found in lavender.',
    'Caryophyllene': 'Peppery, soothing, found in cloves.',
    'Pinene':        'Piney, alertness-boosting, found in pine needles.',
    'Humulene':      'Woody, appetite-modulating, found in hops.',
    'Terpinolene':   'Fruity, uplifting, found in apples and lilacs.',
    'Ocimene':       'Herbal, energizing, found in mint and orchids.',
  };

  bool _didInit = false;
  List<String> _selectedEffects = const <String>[];
  final Set<String> _pickedTerpenes = <String>{};

  // Derived, weighted suggestions (name → weight)
  List<MapEntry<String, int>> _suggestions = const <MapEntry<String, int>>[];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didInit) return;
    _didInit = true;

    // Route args / legacy
    final args =
        (ModalRoute.of(context)?.settings.arguments ?? {}) as Map<dynamic, dynamic>?;
    final fromRouteEffects =
        (args?['selectedEffects'] as List?)?.cast<String>() ?? const <String>[];
    final fromRouteTerps =
        (args?['selectedTerpenes'] as List?)?.cast<String>() ?? const <String>[];

    final legacyEffect = widget.effect;
    final legacyTerps = widget.selectedTerpenes ?? const <String>[];

    final effects = <String>[];
    if (fromRouteEffects.isNotEmpty) {
      effects.addAll(fromRouteEffects);
    } else if (legacyEffect != null && legacyEffect.isNotEmpty) {
      effects.add(legacyEffect);
    }
    _selectedEffects = effects;

    // Seed selected terps from args/legacy
    _pickedTerpenes
      ..addAll(fromRouteTerps)
      ..addAll(legacyTerps);

    if (_selectedEffects.isEmpty) {
      _loadEffectsFromMemory();
    } else {
      _recomputeSuggestions();
    }

    // Screen analytics
    Analytics.i.logEvent('screen_view', {'screen_name': 'terpene_profile'});
  }

  Future<void> _loadEffectsFromMemory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final mem = prefs.getStringList(_kPrefsSelectedEffects) ?? const <String>[];
      if (mem.isNotEmpty) {
        _selectedEffects = mem;
      }
    } catch (_) {/* non-fatal */}
    _recomputeSuggestions();
    if (mounted) setState(() {});
  }

  // Weight by frequency across chosen effects, then alpha
  void _recomputeSuggestions() {
    final Map<String, int> weights = {};
    for (final e in _selectedEffects) {
      for (final t in effectToTerpenes[e] ?? const <String>[]) {
        weights[t] = (weights[t] ?? 0) + 1;
      }
    }
    final entries = weights.entries.toList()
      ..sort((a, b) {
        final byWeight = b.value.compareTo(a.value);
        return byWeight != 0 ? byWeight : a.key.compareTo(b.key);
      });
    _suggestions = entries;
  }

  Future<void> _continue() async {
    if (_pickedTerpenes.isEmpty) {
      HapticFeedback.selectionClick();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Pick at least one terpene to continue.'),
          backgroundColor: Colors.redAccent.shade200,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    HapticFeedback.lightImpact();
    Analytics.i.logEvent('terpene_profile_continue', {
      'effects': _selectedEffects.join('|'),
      'count': _pickedTerpenes.length,
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_kPrefsSelectedTerpenes, _pickedTerpenes.toList());
    } catch (_) {/* non-fatal */}

    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        await FirestoreService.instance.setPreferredTerpenes(
          _pickedTerpenes.toList(),
          uid: user.uid,
        );
      } catch (_) {/* non-fatal */}
    }

    if (!mounted) return;
    Navigator.pushNamed(
      context,
      '/strain_results',
      arguments: {'selectedTerpenes': _pickedTerpenes.toList()},
    );
  }

  @override
  Widget build(BuildContext context) {
    final subtitle = _selectedEffects.isEmpty
        ? 'Recommended terpenes'
        : 'Recommended for: ${_selectedEffects.join(" + ")}';

    return Scaffold(
      backgroundColor: Colors.black,
      body: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/images/monogram_leaf_only_dark.png'),
            fit: BoxFit.cover,
            opacity: 0.35,
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              const SizedBox(height: 30),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 22,
                  fontFamily: 'PlayfairDisplay',
                  fontWeight: FontWeight.bold,
                  color: _gold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),

              if (_suggestions.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Select one or more effects to get terpene suggestions.',
                    style: TextStyle(color: Colors.white70),
                    textAlign: TextAlign.center,
                  ),
                )
              else
                Wrap(
                  spacing: 14,
                  runSpacing: 14,
                  alignment: WrapAlignment.center,
                  children: _suggestions.map((entry) {
                    final terpene = entry.key;
                    final weight = entry.value;
                    final isSelected = _pickedTerpenes.contains(terpene);
                    final bling = weight > 1; // boosted recommendation

                    return GestureDetector(
                      onLongPress: () {
                        // Quick jump to detail if you wire it:
                        // Navigator.pushNamed(context, '/terpene_detail', arguments: {'name': terpene});
                      },
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() {
                          if (isSelected) {
                            _pickedTerpenes.remove(terpene);
                            Analytics.i.logEvent('terpene_profile_unpick', {'name': terpene});
                          } else {
                            _pickedTerpenes.add(terpene);
                            Analytics.i.logEvent('terpene_profile_pick', {
                              'name': terpene,
                              'weight': weight,
                            });
                          }
                        });
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.all(14),
                        width: 160,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          color: isSelected
                              ? _gold.withOpacity(0.40)
                              : Colors.grey.shade900,
                          border: Border.all(
                            color: isSelected
                                ? _gold
                                : bling ? _gold.withOpacity(0.55) : Colors.grey.shade800,
                            width: bling && !isSelected ? 1.2 : 1.0,
                          ),
                          boxShadow: isSelected
                              ? [
                                  BoxShadow(
                                    color: _gold.withOpacity(0.7),
                                    blurRadius: 12,
                                    spreadRadius: 1,
                                  ),
                                ]
                              : [],
                        ),
                        child: Column(
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  terpene,
                                  style: TextStyle(
                                    fontFamily: 'PlayfairDisplay',
                                    fontSize: 16,
                                    color: isSelected ? Colors.black : Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (bling) const SizedBox(width: 6),
                                if (bling)
                                  Icon(Icons.auto_awesome, size: 14,
                                      color: isSelected ? Colors.black : _gold),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              terpeneDescriptions[terpene] ?? '',
                              style: TextStyle(
                                fontSize: 12,
                                color: isSelected
                                    ? Colors.black.withOpacity(0.8)
                                    : Colors.white70,
                                fontFamily: 'PlayfairDisplay',
                              ),
                              textAlign: TextAlign.center,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),

              const Spacer(),

              // Footer actions
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          HapticFeedback.selectionClick();
                          setState(() => _pickedTerpenes.clear());
                          Analytics.i.logEvent('terpene_profile_clear');
                          // (Optional) persist clear state
                          try {
                            final prefs = await SharedPreferences.getInstance();
                            await prefs.remove(_kPrefsSelectedTerpenes);
                          } catch (_) {}
                        },
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: _gold),
                          foregroundColor: _gold,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text('Clear'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _continue,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _gold,
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          elevation: 8,
                        ),
                        child: const Text(
                          'Continue',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.black,
                            letterSpacing: 1.1,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
