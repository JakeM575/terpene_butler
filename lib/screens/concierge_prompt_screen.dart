import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'concierge_ai_overlay_screen.dart'; // ✅ Required for direct navigation

class ConciergePromptScreen extends StatefulWidget {
  const ConciergePromptScreen({super.key});

  @override
  State<ConciergePromptScreen> createState() => _ConciergePromptScreenState();
}

class _ConciergePromptScreenState extends State<ConciergePromptScreen> {
  String? _selectedEffect;

  final List<String> _effectOptions = [
    'Relaxed',
    'Happy',
    'Euphoric',
    'Sleepy',
    'Creative',
    'Talkative',
    'Focused',
    'Hungry',
    'Uplifted',
  ];

  void _continue() {
    if (_selectedEffect != null) {
      HapticFeedback.lightImpact();
      debugPrint('🧭 Selected effect: $_selectedEffect');

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ConciergeAiOverlayScreen(effect: _selectedEffect!),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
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
        child: ListView(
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
            ..._effectOptions.map((effect) => GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _selectedEffect = effect);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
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
                                color: const Color(0xFFC5A253).withOpacity(0.3),
                                blurRadius: 12,
                                spreadRadius: 1,
                              ),
                            ]
                          : [],
                    ),
                    child: Text(
                      effect,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontFamily: 'PlayfairDisplay',
                      ),
                    ),
                  ),
                )),
            const SizedBox(height: 30),
            ElevatedButton(
              onPressed: _continue,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFC5A253),
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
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
          ],
        ),
      ),
    );
  }
}
