import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/firestore_service.dart';
import 'package:firebase_auth/firebase_auth.dart';

class FlavorSelectionScreen extends StatefulWidget {
  final String? effect; // legacy pass-through (kept for compatibility)

  const FlavorSelectionScreen({super.key, this.effect});

  @override
  State<FlavorSelectionScreen> createState() => _FlavorSelectionScreenState();
}

class _FlavorSelectionScreenState extends State<FlavorSelectionScreen> {
  final List<String> _selectedFlavors = [];

  final List<String> flavors = const [
    'Citrus',
    'Earthy',
    'Fruity',
    'Pine',
    'Sweet',
    'Spicy',
    'Diesel',
    'Berry',
  ];

  Future<void> _continue() async {
    HapticFeedback.lightImpact();

    // 1) Save flavors locally
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('selected_flavors', _selectedFlavors);

    // 2) Save flavors remotely (best effort)
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        await FirestoreService.instance.setSelectedFlavors(
          _selectedFlavors,
          uid: user.uid,
        );
      } catch (_) {
        // non-fatal: continue flow even if Firestore write fails
      }
    }

    // 3) Legacy migration: if a single effect was passed in, fold into multi-select key.
    final passedEffect = widget.effect;
    if (passedEffect != null && passedEffect.isNotEmpty) {
      final existing = prefs.getStringList('selected_effects') ?? const <String>[];
      if (!existing.contains(passedEffect)) {
        final updated = [...existing, passedEffect];
        await prefs.setStringList('selected_effects', updated);
      }
    }

    // 4) Always proceed to Explore Effects (linear onboarding).
    if (!mounted) return;
    Navigator.pushReplacementNamed(context, '/explore_effects');
  }

  @override
  Widget build(BuildContext context) {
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
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(height: 30),
              const Text(
                'Choose Your Favorite Flavors',
                style: TextStyle(
                  fontSize: 22,
                  fontFamily: 'PlayfairDisplay',
                  fontWeight: FontWeight.bold,
                  color: Color(0xFFC5A253),
                ),
              ),
              const SizedBox(height: 20),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 12,
                children: flavors.map((flavor) {
                  final isSelected = _selectedFlavors.contains(flavor);
                  return GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() {
                        isSelected
                            ? _selectedFlavors.remove(flavor)
                            : _selectedFlavors.add(flavor);
                      });
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        color: isSelected
                            ? const Color(0xFFC5A253).withOpacity(0.4)
                            : Colors.grey.shade900,
                        border: Border.all(
                          color: isSelected
                              ? const Color(0xFFC5A253)
                              : Colors.grey.shade800,
                          width: 1.5,
                        ),
                        boxShadow: isSelected
                            ? [
                                BoxShadow(
                                  color: const Color(0xFFC5A253).withOpacity(0.7),
                                  blurRadius: 12,
                                  spreadRadius: 1,
                                )
                              ]
                            : [],
                      ),
                      child: Text(
                        flavor,
                        style: TextStyle(
                          fontFamily: 'PlayfairDisplay',
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          color: isSelected ? Colors.black : Colors.white,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.all(20.0),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _continue,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFC5A253),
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
              ),
            ],
          ),
        ),
      ),
    );
  }
}
