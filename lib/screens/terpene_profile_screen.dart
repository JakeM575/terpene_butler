import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'strain_results_screen.dart'; // Ensure this import is correct for your project
import '../services/firestore_service.dart';
import 'package:firebase_auth/firebase_auth.dart';

class TerpeneProfileScreen extends StatefulWidget {
  final List<String> selectedTerpenes;
  final String effect;

  const TerpeneProfileScreen({
    super.key,
    required this.selectedTerpenes,
    required this.effect,
  });

  @override
  State<TerpeneProfileScreen> createState() => _TerpeneProfileScreenState();
}

class _TerpeneProfileScreenState extends State<TerpeneProfileScreen> {
  final Map<String, List<String>> effectToTerpenes = {
    'Relaxed': ['Myrcene', 'Caryophyllene', 'Linalool'],
    'Energetic': ['Pinene', 'Terpinolene', 'Limonene'],
    'Happy': ['Limonene', 'Myrcene'],
    'Focused': ['Pinene', 'Limonene'],
    'Creative': ['Linalool', 'Terpinolene'],
    'Euphoric': ['Caryophyllene', 'Limonene'],
    'Talkative': ['Limonene', 'Ocimene'],
    'Sleepy': ['Myrcene', 'Linalool'],
  };

  final Map<String, String> terpeneDescriptions = {
    'Limonene': 'Citrusy, mood-lifting, found in citrus peels.',
    'Myrcene': 'Earthy, sedating, found in mangoes and hops.',
    'Linalool': 'Floral, calming, found in lavender.',
    'Caryophyllene': 'Peppery, anti-inflammatory, found in cloves.',
    'Pinene': 'Piney, alertness-boosting, found in pine needles.',
    'Humulene': 'Woody, appetite suppressant, found in hops.',
    'Terpinolene': 'Fruity, uplifting, found in apples and lilacs.',
    'Ocimene': 'Herbal, energizing, found in mint and orchids.',
  };

  late List<String> _selectedTerpenes;
  late List<String> filteredTerpenes;

  @override
  void initState() {
    super.initState();
    _selectedTerpenes = [...widget.selectedTerpenes];
    filteredTerpenes = effectToTerpenes[widget.effect] ?? [];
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
              Text(
                'Recommended for: ${widget.effect}',
                style: const TextStyle(
                  fontSize: 22,
                  fontFamily: 'PlayfairDisplay',
                  fontWeight: FontWeight.bold,
                  color: Color(0xFFC5A253),
                ),
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 14,
                runSpacing: 14,
                alignment: WrapAlignment.center,
                children: filteredTerpenes.map((terpene) {
                  final isSelected = _selectedTerpenes.contains(terpene);
                  return GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() {
                        isSelected
                            ? _selectedTerpenes.remove(terpene)
                            : _selectedTerpenes.add(terpene);
                      });
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.all(14),
                      width: 150,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        color: isSelected
                            ? const Color(0xFFC5A253).withOpacity(0.4)
                            : Colors.grey.shade900,
                        border: Border.all(
                          color: isSelected
                              ? const Color(0xFFC5A253)
                              : Colors.grey.shade800,
                        ),
                        boxShadow: isSelected
                            ? [
                                BoxShadow(
                                  color:
                                      const Color(0xFFC5A253).withOpacity(0.7),
                                  blurRadius: 12,
                                  spreadRadius: 1,
                                )
                              ]
                            : [],
                      ),
                      child: Column(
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
                          ),
                        ],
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
                    onPressed: () async {
                      if (_selectedTerpenes.isEmpty) return;

                      HapticFeedback.lightImpact();

                      final prefs = await SharedPreferences.getInstance();
                      await prefs.setStringList(
                          'selected_terpenes', _selectedTerpenes);
                      await FirestoreService.instance.setPreferredTerpenes(
                        _selectedTerpenes,
                        uid: FirebaseAuth.instance.currentUser!.uid,
                      );

                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => StrainResultsScreen(
                            selectedTerpenes: _selectedTerpenes,
                          ),
                        ),
                      );
                    },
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
