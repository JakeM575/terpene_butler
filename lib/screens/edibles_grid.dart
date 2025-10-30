// lib/screens/edibles_grid.dart
//
// Terpene Butler™ — Edibles Grid Screen
// - Live Firestore query (type == 'edible', enabled == true)
// - Search by name/flavor
// - Quick filter by form (gummy, chocolate, tincture, beverage, capsule)
// - Responsive grid
// - Pull-to-refresh
// - Uses your existing widgets/edible_card.dart (Edible + onTap)

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/edible.dart';
import '../widgets/edible_card.dart';
import '../services/analytics.dart';
import '../screens/product_detail_screen.dart'; // ✅ direct push, no named route

class EdiblesGridScreen extends StatefulWidget {
  const EdiblesGridScreen({super.key});

  @override
  State<EdiblesGridScreen> createState() => _EdiblesGridScreenState();
}

class _EdiblesGridScreenState extends State<EdiblesGridScreen> {
  // ── UI state
  final TextEditingController _search = TextEditingController();
  Timer? _debounce;
  String _q = '';
  String? _form; // gummy / chocolate / tincture / beverage / capsule

  // force StreamBuilder rebuild on pull-to-refresh
  Key _refreshKey = UniqueKey();

  static const _gold = Color(0xFFC5A253);
  static const _forms = <String>['gummy', 'chocolate', 'tincture', 'beverage', 'capsule'];

  @override
  void initState() {
    super.initState();
    Analytics.i.logEvent('screen_view', {'screen_name': 'edibles_grid'});
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  // ── Firestore base query (kept simple: one orderBy to avoid needing a composite index)
  Query<Map<String, dynamic>> _baseQuery() {
    var q = FirebaseFirestore.instance
        .collection('products')
        .where('type', isEqualTo: 'edible')
        .where('enabled', isEqualTo: true);

    if (_form != null && _form!.isNotEmpty) {
      q = q.where('form', isEqualTo: _form!); // guarded non-null
    }

    // Single sort (freshest first). Add composite index if you later chain another orderBy.
    q = q.orderBy('updatedAt', descending: true);
    return q;
  }

  // client-side text search on streamed Edible items
  bool _matchesQuery(Edible e) {
    final needle = _q.trim().toLowerCase();
    if (needle.isEmpty) return true;
    bool hit(String? s) => (s ?? '').toLowerCase().contains(needle);
    final flavorsJoined = e.flavor.join(', '); // flavor is non-nullable List<String>
    return hit(e.name) || hit(flavorsJoined);
  }

  Future<void> _handleRefresh() async {
    HapticFeedback.selectionClick();
    setState(() => _refreshKey = UniqueKey());
    await Future<void>.delayed(const Duration(milliseconds: 150));
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          elevation: 0,
          iconTheme: const IconThemeData(color: _gold),
          title: const Text(
            'Edibles',
            style: TextStyle(color: _gold, fontFamily: 'PlayfairDisplay'),
          ),
        ),
        body: Column(
          children: [
            // ── Search
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                controller: _search,
                onChanged: (v) {
                  _debounce?.cancel();
                  _debounce = Timer(const Duration(milliseconds: 180), () {
                    if (!mounted) return;
                    if (_q != v) {
                      Analytics.i.logEvent('edibles_search', {'q_len': v.trim().length});
                    }
                    setState(() => _q = v);
                  });
                },
                onSubmitted: (_) => FocusScope.of(context).unfocus(),
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'Search edibles…',
                  hintStyle: const TextStyle(color: Colors.white54),
                  filled: true,
                  fillColor: const Color(0xFF121212),
                  border: const OutlineInputBorder(
                    borderSide: BorderSide.none,
                    borderRadius: BorderRadius.all(Radius.circular(10)),
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                  suffixIcon: (_q.isEmpty)
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close, color: Colors.white54, size: 20),
                          onPressed: () {
                            _search.clear();
                            setState(() => _q = '');
                            HapticFeedback.selectionClick();
                          },
                        ),
                ),
              ),
            ),

            // ── Quick form filters
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _FormChip(
                      label: 'All',
                      selected: _form == null,
                      onTap: () {
                        setState(() => _form = null);
                        Analytics.i.logEvent('edibles_filter', {'form': 'all'});
                        HapticFeedback.selectionClick();
                      },
                    ),
                    for (final f in _forms)
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: _FormChip(
                          label: f[0].toUpperCase() + f.substring(1),
                          selected: _form == f,
                          onTap: () {
                            setState(() => _form = f);
                            Analytics.i.logEvent('edibles_filter', {'form': f});
                            HapticFeedback.selectionClick();
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),

            // ── Grid (live)
            Expanded(
              child: RefreshIndicator(
                color: _gold,
                backgroundColor: Colors.black,
                onRefresh: _handleRefresh,
                child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  key: _refreshKey,
                  stream: _baseQuery().snapshots(),
                  builder: (ctx, snap) {
                    if (snap.connectionState == ConnectionState.waiting) {
                      return const _GridLoading();
                    }
                    if (snap.hasError) {
                      return _CenteredMessage(
                        text: 'Could not load edibles.',
                        actionText: 'Retry',
                        onAction: _handleRefresh,
                      );
                    }

                    final docs = snap.data?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[];

                    // Map snapshot -> Edible model (defensive)
                    final items = <Edible>[];
                    for (final d in docs) {
                      try {
                        items.add(Edible.fromMap(d.id, d.data()));
                      } catch (_) {
                        // swallow bad rows; avoid UI crash
                      }
                    }

                    // client-side search
                    final filtered = items.where(_matchesQuery).toList();

                    if (filtered.isEmpty) {
                      return _CenteredMessage(
                        text: 'No edibles match your filters.',
                        actionText: 'Clear',
                        onAction: () {
                          _search.clear();
                          setState(() {
                            _q = '';
                            _form = null;
                          });
                          HapticFeedback.selectionClick();
                        },
                      );
                    }

                    return LayoutBuilder(
                      builder: (ctx, constraints) {
                        final w = constraints.maxWidth;
                        int cols = 2;
                        if (w >= 900) cols = 4;
                        else if (w >= 600) cols = 3;

                        return GridView.builder(
                          padding: const EdgeInsets.fromLTRB(12, 6, 12, 16),
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: cols,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                            childAspectRatio: 0.80,
                          ),
                          itemCount: filtered.length,
                          itemBuilder: (_, i) {
                            final edible = filtered[i];
                            return EdibleCard(
                              edible: edible,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                Analytics.i.logEvent('edible_open', {
                                  'pid': edible.id,
                                  'name': edible.name,
                                  'form': edible.form,
                                });

                                // ✅ Direct navigation (fixes your "no generator for /edible_detail" crash)
                                final ref = FirebaseFirestore.instance
                                    .collection('products')
                                    .doc(edible.id);

                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => ProductDetailScreen(productRef: ref),
                                  ),
                                );
                              },
                            );
                          },
                        );
                      },
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── helpers / tiny widgets ────────────────────────────

class _FormChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _FormChip({required this.label, required this.selected, required this.onTap});

  static const _gold = Color(0xFFC5A253);

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      label: Text(
        label,
        style: TextStyle(
          color: selected ? Colors.black : _gold,
          fontFamily: 'PlayfairDisplay',
          fontSize: 13,
        ),
      ),
      selected: selected,
      onSelected: (_) => onTap(),
      showCheckmark: false,
      selectedColor: _gold,
      backgroundColor: Colors.transparent,
      side: BorderSide(color: _gold.withValues(alpha: 0.60)), // ✅ no deprecated withOpacity
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    );
  }
}

class _CenteredMessage extends StatelessWidget {
  final String text;
  final String? actionText;
  final VoidCallback? onAction;
  const _CenteredMessage({required this.text, this.actionText, this.onAction});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(height: 8),
        Text(text, style: const TextStyle(color: Colors.white70)),
        if (actionText != null) ...[
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: onAction,
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: _FormChip._gold),
              foregroundColor: _FormChip._gold,
            ),
            child: Text(actionText!),
          ),
        ],
      ]),
    );
  }
}

class _GridLoading extends StatelessWidget {
  const _GridLoading();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (ctx, c) {
      int cols = 2;
      if (c.maxWidth >= 900) cols = 4;
      else if (c.maxWidth >= 600) cols = 3;

      return GridView.builder(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 16),
        itemCount: cols * 4,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: cols,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 0.80,
        ),
        itemBuilder: (_, __) => Container(
          decoration: BoxDecoration(
            color: const Color(0xFF121212),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white10),
          ),
        ),
      );
    });
  }
}
