import 'package:flutter/material.dart';
import '../data/edibles_repository.dart';
import '../models/edible.dart';
import '../widgets/edible_card.dart';

class ExploreEdiblesScreen extends StatelessWidget {
  const ExploreEdiblesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text(
          'Edibles',
          style: TextStyle(
            color: Colors.white, fontFamily: 'PlayfairDisplay',
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: StreamBuilder<List<Edible>>(
        stream: EdiblesRepository.i.streamLatest(limit: 48),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final items = snap.data!;
          if (items.isEmpty) {
            return const Center(
              child: Text('No edibles yet', style: TextStyle(color: Colors.white70)),
            );
          }
          return GridView.builder(
            padding: const EdgeInsets.all(12),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2, childAspectRatio: 3 / 4, crossAxisSpacing: 12, mainAxisSpacing: 12,
            ),
            itemCount: items.length,
            itemBuilder: (_, i) => EdibleCard(edible: items[i]),
          );
        },
      ),
    );
  }
}
