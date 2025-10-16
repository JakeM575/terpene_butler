// lib/widgets/butler_connect_card.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/analytics.dart';
import '../services/butler_connect_service.dart'; // add service

class ButlerConnectCard extends StatefulWidget {
  final String matchUid;             // peer UID (needed for cheers)
  final String matchName;            // 'Alex' or alias
  final List<String> sharedTerpenes; // ['Limonene','Myrcene']
  final String sharedVibe;           // 'Relaxed + Focused'
  final List<String> sharedStrains;  // ['Wedding Cake','Durban Poison']

  const ButlerConnectCard({
    super.key,
    required this.matchUid,
    required this.matchName,
    required this.sharedTerpenes,
    required this.sharedVibe,
    required this.sharedStrains,
  });

  @override
  State<ButlerConnectCard> createState() => _ButlerConnectCardState();
}

class _ButlerConnectCardState extends State<ButlerConnectCard> {
  static const gold = Color(0xFFC5A253);
  bool _sendingCheers = false;

  String get _primaryStrain =>
      (widget.sharedStrains.isNotEmpty ? widget.sharedStrains.first : '').trim();

  Future<void> _handleFindNearby(BuildContext context) async {
    if (_primaryStrain.isEmpty) return;
    HapticFeedback.selectionClick();
    // Keep if your Analytics wrapper defines this; if not, feel free to remove.
    try {
      Analytics.i.findNearbyTapped(_primaryStrain);
    } catch (_) {}
    Navigator.pushNamed(
      context,
      '/nearby_dispensaries', // ensure your route name matches
      arguments: _primaryStrain,
    );
  }

  Future<void> _handleCheers(BuildContext context) async {
    if (_sendingCheers) return; // hard guard against double taps
    setState(() => _sendingCheers = true);
    try {
      HapticFeedback.mediumImpact();
      await ButlerConnectService.i.cheer(widget.matchUid);
      // Include peer UID when available for better attribution
      try {
        Analytics.i.cheersSent(widget.matchName, peerUid: widget.matchUid);
      } catch (_) {
        // Fallback if your analytics signature doesn't take peerUid
        Analytics.i.cheersSent(widget.matchName);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cheers sent. The Butler has delivered your greeting.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      HapticFeedback.vibrate();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Already cheered today.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _sendingCheers = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final terpsText = (widget.sharedTerpenes.isEmpty)
        ? '—'
        : widget.sharedTerpenes.join(', ');

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.black,
        border: Border.all(color: gold.withOpacity(0.6), width: 1.2),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Butler Connect',
            style: TextStyle(
              color: gold,
              fontFamily: 'PlayfairDisplay',
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'The Butler introduces ${widget.matchName}',
            style: const TextStyle(color: Colors.white, fontSize: 15),
          ),
          const SizedBox(height: 8),
          Text('Shared terpenes: $terpsText',
              style: const TextStyle(color: Colors.white70)),
          Text('Vibe: ${widget.sharedVibe}',
              style: const TextStyle(color: Colors.white70)),

          // Actions
          if (_primaryStrain.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                // Find Nearby
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: gold,
                      side: const BorderSide(color: gold),
                    ),
                    onPressed: () => _handleFindNearby(context),
                    child: const Text('Find This Strain Nearby'),
                  ),
                ),
                const SizedBox(width: 10),

                // Cheers — debounced & disabled while sending
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _sendingCheers ? Colors.white38 : gold,
                      side: BorderSide(color: _sendingCheers ? Colors.white38 : gold),
                    ),
                    onPressed: _sendingCheers ? null : () => _handleCheers(context),
                    child: AnimatedOpacity(
                      opacity: _sendingCheers ? 0.7 : 1.0,
                      duration: const Duration(milliseconds: 150),
                      child: Text(_sendingCheers ? 'Sending…' : 'Cheers 🍻'),
                    ),
                  ),
                ),
              ],
            ),
          ],

          const SizedBox(height: 8),
          const Text(
            'Introduced with care by The Terpene Butler™',
            style: TextStyle(color: Colors.white38, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
