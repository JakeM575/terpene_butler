import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:terpene_butler/data/strain_data.dart';
import 'strain_detail_screen.dart';

class StrainResultsScreen extends StatefulWidget {
  final List<String> selectedTerpenes;

  const StrainResultsScreen({
    super.key,
    required this.selectedTerpenes,
  });

  @override
  State<StrainResultsScreen> createState() => _StrainResultsScreenState();
}

class _StrainResultsScreenState extends State<StrainResultsScreen> {
  List<Map<String, dynamic>> filteredStrains = [];

  @override
  void initState() {
    super.initState();
    _filterStrains();
  }

  void _filterStrains() {
    filteredStrains = strainData.where((strain) {
      final strainTerpenes = List<String>.from(strain['terpenes'] ?? []);
      return widget.selectedTerpenes.any((t) => strainTerpenes.contains(t));
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text(
          'Strain Results',
          style: TextStyle(
            fontFamily: 'PlayfairDisplay',
            fontSize: 20,
            color: Color(0xFFC5A253),
          ),
        ),
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Color(0xFFC5A253)),
        elevation: 0,
      ),
      body: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/images/monogram_leaf_only_dark.png'),
            fit: BoxFit.cover,
            opacity: 0.35,
          ),
        ),
        child: filteredStrains.isEmpty
            ? const Center(
                child: Text(
                  'No matching strains found.',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 16,
                    fontFamily: 'PlayfairDisplay',
                  ),
                ),
              )
            : ListView.builder(
                itemCount: filteredStrains.length,
                itemBuilder: (context, index) {
                  final strain = filteredStrains[index];
                  return GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => StrainDetailScreen(strain: strain),
                        ),
                      );
                    },
                    child: Container(
                      margin: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade900,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: const Color(0xFFC5A253).withOpacity(0.5),
                          width: 0.8,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFC5A253).withOpacity(0.3),
                            blurRadius: 10,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: const BorderRadius.horizontal(
                                left: Radius.circular(12)),
                            child: Image.asset(
                              'assets/images/strains/${strain['image'] ?? 'og-kush.jpg'}',
                              width: 100,
                              height: 100,
                              fit: BoxFit.cover,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    strain['name'] ?? 'Unnamed Strain',
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                      fontFamily: 'PlayfairDisplay',
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    strain['type'] ?? '',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      color: Colors.white70,
                                      fontFamily: 'PlayfairDisplay',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
