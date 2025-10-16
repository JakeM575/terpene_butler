// lib/screens/explore_effects_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ✅ added for earn-event write
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class ExploreEffectsScreen extends StatefulWidget {
  const ExploreEffectsScreen({super.key});

  @override
  State<ExploreEffectsScreen> createState() => _ExploreEffectsScreenState();
}

class _ExploreEffectsScreenState extends State<ExploreEffectsScreen> {
  // ---- Config ----
  static const int _max = 3;

  // One source of truth for all selectable effects (order = display order)
  static const List<String> _effects = [
    'Relaxed',
    'Energetic',
    'Happy',
    'Focused',
    'Creative',
    'Euphoric',
    'Talkative',
    'Sleepy',
    'Hungry',
    'Calm',
    'Social',
    'Pain Relief',
    'Clear-Headed',
  ];

  // ---- State ----
  final Set<String> _selected = <String>{};
  bool _loading = true;
  bool _forceShow = false; // when true, never auto-skip (e.g., opened from Profile/Edit)
  bool _argsRead = false;

  @override
  void initState() {
    super.initState();
    // Bootstrap deferred to after didChangeDependencies so we can read forceShow first.
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_argsRead) return;
    _argsRead = true;

    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map && args['forceShow'] == true) {
      _forceShow = true;
    }
    _bootstrap(); // now that _forceShow is known, we can bootstrap safely
  }

  Future<void> _bootstrap() async {
    final prefs = await SharedPreferences.getInstance();

    // --- migrate legacy single key (if any) ---
    final legacy = prefs.getString('selected_effect');
    if (legacy != null && legacy.trim().isNotEmpty) {
      await prefs.remove('selected_effect');
      await prefs.setStringList('selected_effects', [legacy]);
    }

    // --- load saved multi-select (if any) ---
    final saved = prefs.getStringList('selected_effects') ?? const <String>[];
    final valid = saved.where(_effects.contains).take(_max).toList();

    if (!mounted) return;
    setState(() {
      _selected
        ..clear()
        ..addAll(valid);
      _loading = false;
    });

    // ⛔️ No smart-skip here — linear flow only (user taps Continue).
  }

  // ---- Actions ----
  void _toggle(String effect) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selected.contains(effect)) {
        _selected.remove(effect);
      } else {
        if (_selected.length >= _max) {
          ScaffoldMessenger.of(context).clearSnackBars();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Pick up to 3 effects'),
              duration: Duration(milliseconds: 1200),
              behavior: SnackBarBehavior.floating,
            ),
          );
          return;
        }
        _selected.add(effect);
      }
    });
  }

  Future<void> _saveAndContinue() async {
    if (_selected.isEmpty) return;
    HapticFeedback.mediumImpact();

    // Save locally
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('selected_effects', _selected.toList());

    // Fire-and-forget earn event; do NOT block navigation
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      FirebaseFirestore.instance
          .collection('user_events').doc(uid).collection('events')
          .add({'type': 'onboarding_done', 'at': FieldValue.serverTimestamp()})
          .catchError((e) {
            // Log but don't stop flow
            debugPrint('onboarding_done write failed: $e');
          });
    }

    if (!mounted) return;
    _goToProfile(_selected.toList());
  }

  void _goToProfile(List<String> effects) {
    Navigator.pushReplacementNamed(
      context,
      '/terpene_profile',
      arguments: {'selectedEffects': effects},
    );
  }

  void _clearAll() {
    if (_selected.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() => _selected.clear());
  }

  // ---- UI ----
  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFFC5A253)),
        ),
      );
    }

    final gold = const Color(0xFFC5A253);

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
              const SizedBox(height: 24),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  children: [
                    const Text(
                      'What Effects Are You Looking For?',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'PlayfairDisplay',
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFFC5A253),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _forceShow
                          ? 'Tap to edit. Pick up to $_max.'
                          : 'Pick up to $_max to personalize your terpene suggestions.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'PlayfairDisplay',
                        fontSize: 14,
                        color: Colors.white70,
                      ),
                    ),
                    if (_selected.isNotEmpty && _forceShow) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Currently selected: ${_selected.join(' + ')}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontFamily: 'PlayfairDisplay',
                          fontSize: 14,
                          color: Colors.white60,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 12,
                    runSpacing: 12,
                    children: _effects.map((e) {
                      final isSelected = _selected.contains(e);
                      return FilterChip(
                        label: Text(
                          e,
                          style: TextStyle(
                            fontFamily: 'PlayfairDisplay',
                            fontWeight: FontWeight.w600,
                            color: isSelected ? Colors.black : Colors.white,
                          ),
                        ),
                        selected: isSelected,
                        onSelected: (_) => _toggle(e),
                        selectedColor: gold.withOpacity(0.88),
                        backgroundColor: Colors.grey.shade900,
                        side: BorderSide(
                          color: isSelected ? gold : Colors.grey.shade800,
                          width: 1.5,
                        ),
                        showCheckmark: false,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      );
                    }).toList(),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton(
                            onPressed: _selected.isEmpty ? null : _saveAndContinue,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: gold,
                              padding: const EdgeInsets.symmetric(vertical: 18),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              elevation: 8,
                              disabledBackgroundColor: Colors.grey.shade800,
                            ),
                            child: const Text(
                              'Continue',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.black,
                                letterSpacing: 1.05,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextButton(
                      onPressed: _selected.isEmpty ? null : _clearAll,
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white70,
                      ),
                      child: const Text('Clear selection', style: TextStyle(letterSpacing: 0.2)),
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

