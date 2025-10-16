// lib/screens/terpene_detail_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/analytics.dart';

class TerpeneArg {
  final String name;
  final String family;
  final String flavor;
  final String common;
  final String notes;

  const TerpeneArg({
    required this.name,
    required this.family,
    required this.flavor,
    required this.common,
    required this.notes,
  });

  factory TerpeneArg.fromAny(Object? a) {
    if (a is TerpeneArg) return a;
    if (a is Map) {
      return TerpeneArg(
        name: (a['name'] ?? 'Unknown Terpene').toString(),
        family: (a['family'] ?? '').toString(),
        flavor: (a['flavor'] ?? '').toString(),
        common: (a['common'] ?? '').toString(),
        notes: (a['notes'] ?? '').toString(),
      );
    }
    return const TerpeneArg(
      name: 'Unknown Terpene',
      family: '',
      flavor: '',
      common: '',
      notes: '',
    );
  }
}

class TerpeneDetailScreen extends StatelessWidget {
  const TerpeneDetailScreen({super.key});

  static const Color _gold = Color(0xFFC5A253);

  @override
  Widget build(BuildContext context) {
    final args = TerpeneArg.fromAny(ModalRoute.of(context)?.settings.arguments);
    Analytics.i.logEvent('terpene_detail_open', {'name': args.name});

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        iconTheme: const IconThemeData(color: _gold),
        title: const Text(
          'Terpene Detail',
          style: TextStyle(
            color: _gold,
            fontFamily: 'PlayfairDisplay',
            fontSize: 20,
          ),
        ),
      ),
      body: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/images/monogram_leaf_only_dark.png'),
            fit: BoxFit.cover,
            opacity: 0.25,
          ),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header
              Text(
                args.name,
                style: const TextStyle(
                  color: _gold,
                  fontFamily: 'PlayfairDisplay',
                  fontSize: 30,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${args.family.isNotEmpty ? args.family : '—'} • ${args.flavor.isNotEmpty ? args.flavor : '—'}',
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 15,
                  fontFamily: 'PlayfairDisplay',
                ),
              ),

              const SizedBox(height: 16),
              if (args.notes.isNotEmpty || args.common.isNotEmpty)
                const Divider(color: Colors.white12, thickness: 0.8),
              const SizedBox(height: 14),

              // ── Notes
              if (args.notes.isNotEmpty) ...[
                Text(
                  'Notes',
                  style: const TextStyle(
                    color: _gold,
                    fontSize: 17,
                    fontFamily: 'PlayfairDisplay',
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  args.notes,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    height: 1.4,
                    fontFamily: 'PlayfairDisplay',
                  ),
                ),
                const SizedBox(height: 22),
              ],

              // ── Common Associations
              if (args.common.isNotEmpty) ...[
                Text(
                  'Common Associations',
                  style: const TextStyle(
                    color: _gold,
                    fontSize: 17,
                    fontFamily: 'PlayfairDisplay',
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  args.common,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    height: 1.4,
                    fontFamily: 'PlayfairDisplay',
                  ),
                ),
                const SizedBox(height: 28),
              ],

              // ── Explore CTA
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    HapticFeedback.mediumImpact();
                    Analytics.i.terpeneExplore(args.name);
                    Navigator.pushNamed(
                      context,
                      '/strain_results',
                      arguments: {
                        'filterTerpenes': [args.name],
                        'source': 'terpene_detail',
                      },
                    );
                  },
                  icon: const Icon(Icons.science, color: Colors.black),
                  label: Text(
                    'Explore strains with ${args.name}',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Colors.black,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _gold,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 6,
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
