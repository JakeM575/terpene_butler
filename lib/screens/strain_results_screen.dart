// lib/screens/strain_results_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/strain_repository.dart';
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
  late Future<List<Map<String, dynamic>>> _futureStrains;

  // --- Filter helpers ---
  String _norm(String s) => s.trim().toLowerCase();

  // Common alias coverage (expand as needed)
  static const Map<String, List<String>> _aliases = {
    'pinene': ['alpha-pinene', 'beta-pinene', 'α-pinene', 'β-pinene', 'a-pinene', 'b-pinene'],
    'caryophyllene': ['beta-caryophyllene', 'β-caryophyllene'],
    'humulene': ['alpha-humulene', 'α-humulene'],
  };

  bool _matchesSelected(List<String> dataTerps) {
    if (widget.selectedTerpenes.isEmpty) return true; // no filter applied
    final set = dataTerps.map(_norm).toSet();

    for (final want in widget.selectedTerpenes.map(_norm)) {
      if (set.contains(want)) return true;
      final alts = _aliases[want];
      if (alts != null) {
        for (final alt in alts) {
          if (set.contains(_norm(alt))) return true;
        }
      }
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    _futureStrains = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    // Even if the repo already filters, we also post-filter below to be bulletproof.
    final list = await StrainRepository.i.fetchMerged(
      terpenes: widget.selectedTerpenes,
      limit: 60,
    );
    // Post-filter (case/alias safe)
    return list.where((s) {
      final terps = List<String>.from(s['terpenes'] ?? const <String>[]);
      return _matchesSelected(terps);
    }).toList();
  }

  Future<void> _refresh() async {
    setState(() => _futureStrains = _load());
    await _futureStrains;
  }

  Widget _strainImage(Map<String, dynamic> strain) {
    final hasImage = strain['hasImage'] == true;
    final image = (strain['image'] ?? '').toString();
    final isUrl = image.startsWith('http');
    final bool show = (hasImage || image.isNotEmpty);

    if (show && image.isNotEmpty) {
      final provider = isUrl
          ? NetworkImage(image)
          : AssetImage('assets/images/strains/$image') as ImageProvider;

      return Image(
        image: provider,
        width: 100,
        height: 100,
        fit: BoxFit.cover,
        errorBuilder: (context, _, __) => _placeholderTile(strain),
        loadingBuilder: (context, child, progress) =>
            progress == null ? child : _placeholderTile(strain),
      );
    }

    return _placeholderTile(strain);
  }

  Widget _placeholderTile(Map<String, dynamic> strain) {
    return Container(
      width: 100,
      height: 100,
      decoration: const BoxDecoration(
        color: Colors.black,
        image: DecorationImage(
          image: AssetImage('assets/images/monogram_leaf_only_dark.png'),
          fit: BoxFit.cover,
          opacity: 0.25,
        ),
      ),
      alignment: Alignment.bottomLeft,
      padding: const EdgeInsets.all(8),
      child: Text(
        (strain['name'] ?? '').toString(),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: Color(0xFFC5A253),
          fontFamily: 'PlayfairDisplay',
          fontWeight: FontWeight.w700,
          fontSize: 12,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFC5A253);
    final title = widget.selectedTerpenes.isEmpty
        ? 'Strain Results'
        : 'Strains with ${widget.selectedTerpenes.join(", ")}';

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text(
          title,
          style: const TextStyle(
            fontFamily: 'PlayfairDisplay',
            fontSize: 20,
            color: gold,
          ),
        ),
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: gold),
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
        child: FutureBuilder<List<Map<String, dynamic>>>(
          future: _futureStrains,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator(color: gold));
            }
            if (snapshot.hasError) {
              return const Center(
                child: Text(
                  'Error loading strains.',
                  style: TextStyle(color: Colors.white70, fontFamily: 'PlayfairDisplay'),
                ),
              );
            }

            final strains = snapshot.data ?? const <Map<String, dynamic>>[];
            if (strains.isEmpty) {
              return const Center(
                child: Text(
                  'No matching strains found.',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 16,
                    fontFamily: 'PlayfairDisplay',
                  ),
                ),
              );
            }

            return RefreshIndicator(
              color: gold,
              backgroundColor: Colors.black,
              onRefresh: _refresh,
              child: ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: strains.length,
                itemBuilder: (context, index) {
                  final strain = strains[index];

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
                      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade900,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: gold.withOpacity(0.5), width: 0.8),
                        boxShadow: [
                          BoxShadow(
                            color: gold.withOpacity(0.3),
                            blurRadius: 10,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: const BorderRadius.horizontal(left: Radius.circular(12)),
                            child: _strainImage(strain),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    (strain['name'] ?? 'Unnamed Strain').toString(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                      fontFamily: 'PlayfairDisplay',
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    (strain['type'] ?? '').toString(),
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
            );
          },
        ),
      ),
    );
  }
}
