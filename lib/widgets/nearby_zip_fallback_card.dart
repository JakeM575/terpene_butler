import 'dart:io' show Platform;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

// 👇 Place the helper right here, above your widget class
Future<void> openDispensariesNearZip(String zip) async {
  final query = 'cannabis dispensary near $zip';
  final qEnc = Uri.encodeComponent(query);

  if (Platform.isIOS) {
    final apple = Uri.parse('http://maps.apple.com/?q=$qEnc');
    if (await canLaunchUrl(apple)) {
      await launchUrl(apple, mode: LaunchMode.externalApplication);
      return;
    }
  } else {
    final geo = Uri.parse('geo:0,0?q=$qEnc');
    if (await canLaunchUrl(geo)) {
      await launchUrl(geo, mode: LaunchMode.externalApplication);
      return;
    }
  }

  // Universal fallback
  final web = Uri.parse('https://www.google.com/maps/search/$qEnc');
  await launchUrl(web, mode: LaunchMode.externalApplication);
}

class NearbyZipFallbackCard extends StatefulWidget {
  const NearbyZipFallbackCard({super.key});

  @override
  State<NearbyZipFallbackCard> createState() => _NearbyZipFallbackCardState();
}

class _NearbyZipFallbackCardState extends State<NearbyZipFallbackCard> {
  final _zipCtrl = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _zipCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFC5A253);

    return Card(
      color: Colors.black,
      margin: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: gold.withOpacity(0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Nearby search is offline.',
              style: TextStyle(color: Colors.white, fontSize: 16, fontFamily: 'PlayfairDisplay'),
            ),
            const SizedBox(height: 8),
            const Text(
              'Enter your ZIP and we’ll open a map search for dispensaries.',
              style: TextStyle(color: Colors.white70, fontSize: 13, fontFamily: 'PlayfairDisplay'),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _zipCtrl,
              keyboardType: TextInputType.number,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                hintText: 'ZIP code',
                hintStyle: TextStyle(color: Colors.white54),
                filled: true,
                fillColor: Color(0xFF121212),
                border: OutlineInputBorder(borderSide: BorderSide.none),
                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _busy
                    ? null
                    : () async {
                        final zip = _zipCtrl.text.trim();
                        if (zip.isEmpty) return;
                        setState(() => _busy = true);
                        try {
                          await openDispensariesNearZip(zip); // 👈 calling the helper
                        } finally {
                          if (mounted) setState(() => _busy = false);
                        }
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: gold,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                child: Text(_busy ? 'Opening…' : 'Open in Maps'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
