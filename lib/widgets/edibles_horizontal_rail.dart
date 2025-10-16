import 'package:flutter/material.dart';
import '../data/edibles_repository.dart';
import '../widgets/edible_card.dart';
import '../models/edible.dart';

class EdiblesHorizontalRail extends StatelessWidget {
  const EdiblesHorizontalRail({
    super.key,
    required this.userFlavorsLc,
    this.title = 'Edibles for Your Palette',
  });

  final List<String> userFlavorsLc;
  final String title;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Edible>>(
      stream: EdiblesRepository.i.streamRecommended(userFlavorsLc: userFlavorsLc, limit: 12),
      builder: (context, snap) {
        final items = snap.data ?? const <Edible>[];
        if (items.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Text(
                title,
                style: const TextStyle(
                  color: Colors.white, fontFamily: 'PlayfairDisplay',
                  fontSize: 26, fontWeight: FontWeight.w700,
                ),
              ),
            ),
            SizedBox(
              height: 240,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                scrollDirection: Axis.horizontal,
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (context, i) {
                  final e = items[i];
                  return SizedBox(
                    width: 170,
                    child: EdibleCard(edible: e),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
