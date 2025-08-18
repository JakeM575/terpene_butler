import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'terpene_profile_screen.dart'; // 🔧 Required for direct navigation

class ExploreEffectsScreen extends StatefulWidget {
  final List<String>? selectedFlavors;

  const ExploreEffectsScreen({super.key, this.selectedFlavors});

  @override
  State<ExploreEffectsScreen> createState() => _ExploreEffectsScreenState();
}

class _ExploreEffectsScreenState extends State<ExploreEffectsScreen> {
  String? _selectedEffect;

  final List<String> effects = [
    'Relaxed',
    'Energetic',
    'Happy',
    'Focused',
    'Creative',
    'Euphoric',
    'Talkative',
    'Sleepy',
  ];

  void _onEffectTap(String effect) {
    HapticFeedback.selectionClick();
    setState(() => _selectedEffect = effect);
  }

  void _navigateToNext() {
    if (_selectedEffect == null) return;

    HapticFeedback.lightImpact();
    debugPrint('🧭 Navigating to TerpeneProfileScreen with effect: $_selectedEffect');

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TerpeneProfileScreen(
          effect: _selectedEffect!,
          selectedTerpenes: widget.selectedFlavors ?? [],
        ),
      ),
    );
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
            children: [
              const SizedBox(height: 30),
              const Text(
                'What Effect Are You Looking For?',
                style: TextStyle(
                  fontFamily: 'PlayfairDisplay',
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFFC5A253),
                ),
              ),
              const SizedBox(height: 20),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 12,
                children: effects.map((effect) {
                  final isSelected = _selectedEffect == effect;
                  return GestureDetector(
                    onTap: () => _onEffectTap(effect),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 14),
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
                                  color: const Color(0xFFC5A253)
                                      .withOpacity(0.7),
                                  blurRadius: 12,
                                  spreadRadius: 1,
                                )
                              ]
                            : [],
                      ),
                      child: Text(
                        effect,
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
                    onPressed: _navigateToNext,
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
