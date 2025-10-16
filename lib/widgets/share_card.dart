// lib/widgets/share_card.dart
//
// Updated for watermark-only export flow (no footer text).
// Maintains 3:4 canvas, luxury typography, and safe padding.

import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Brand gold
const _gold = Color(0xFFC5A253);

/// Export-safe ShareCard widget
/// - Fixed canvas (3:4) for consistent exports
/// - Optional budshot background (ImageProvider)
/// - Optional brand texture (etched monogram)
/// - Optional tasting notes block
/// - No footer branding — watermark handled in export layer
class ShareCard extends StatelessWidget {
  ShareCard({
    super.key,
    required this.title,
    this.subtitle,
    this.tastingNotes,
    this.backgroundImage,
    this.monogramAsset = 'assets/images/monogram_leaf_only_dark.png',
    this.monogramOpacity = 0.18, // tweak: 0.10 (faint) → 0.35 (strong)
  });

  final String title;
  final String? subtitle;      // e.g., dominant terpene
  final String? tastingNotes;  // e.g., "Sweet berry, floral, calming body ease"
  final ImageProvider? backgroundImage;

  /// Brand texture (repeating monogram). Set to null to disable.
  final String? monogramAsset;
  /// 0.0–1.0 strength of the etched texture.
  final double monogramOpacity;

  /// Exposed repaint boundary key for capture
  final GlobalKey repaintKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 3 / 4, // elegant card aspect
      child: RepaintBoundary(
        key: repaintKey,
        child: ClipRect(
          child: SizedBox(
            width: 1080,
            height: 1440,
            child: _ShareCardCanvas(
              title: title,
              subtitle: subtitle,
              tastingNotes: tastingNotes,
              backgroundImage: backgroundImage,
              monogramAsset: monogramAsset,
              monogramOpacity: (monogramOpacity.clamp(0.0, 1.0)) as double,
            ),
          ),
        ),
      ),
    );
  }
}

class _ShareCardCanvas extends StatelessWidget {
  const _ShareCardCanvas({
    required this.title,
    required this.subtitle,
    required this.tastingNotes,
    required this.monogramAsset,
    required this.monogramOpacity,
    this.backgroundImage,
  });

  final String title;
  final String? subtitle;
  final String? tastingNotes;
  final String? monogramAsset;
  final double monogramOpacity;
  final ImageProvider? backgroundImage;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black,
      child: Stack(
        children: [
          // Budshot background
          if (backgroundImage != null)
            Positioned.fill(
              child: Image(image: backgroundImage!, fit: BoxFit.cover),
            ),

          // Brand texture overlay (etched monogram)
          if (monogramAsset != null && monogramOpacity > 0)
            Positioned.fill(
              child: IgnorePointer(
                child: Opacity(
                  opacity: monogramOpacity,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      image: DecorationImage(
                        image: AssetImage(monogramAsset!),
                        repeat: ImageRepeat.repeat,
                        fit: BoxFit.none,
                        alignment: Alignment.topLeft,
                        colorFilter: const ColorFilter.mode(
                          Colors.black87,
                          BlendMode.srcATop,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

          // Gradient for footer legibility (keep subtle for watermark zone)
          Positioned.fill(
            child: IgnorePointer(
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.center,
                    colors: [Colors.black87, Colors.transparent],
                  ),
                ),
              ),
            ),
          ),

          // Foreground content
          Padding(
            padding: const EdgeInsets.fromLTRB(64, 80, 64, 64),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Title
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    title,
                    maxLines: 2,
                    softWrap: true,
                    style: const TextStyle(
                      color: Colors.white,
                      fontFamily: 'PlayfairDisplay',
                      fontSize: 96,
                      fontWeight: FontWeight.w700,
                      height: 1.08,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
                if (subtitle != null && subtitle!.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        subtitle!,
                        maxLines: 1,
                        style: const TextStyle(
                          color: _gold,
                          fontFamily: 'PlayfairDisplay',
                          fontSize: 48,
                          fontWeight: FontWeight.w600,
                          height: 1.2,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  ),
                if (tastingNotes != null && tastingNotes!.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Text(
                      tastingNotes!,
                      softWrap: true,
                      overflow: TextOverflow.visible,
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.86),
                        fontFamily: 'PlayfairDisplay',
                        fontStyle: FontStyle.italic,
                        fontSize: 32,
                        height: 1.28,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                const Spacer(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// ------------------------------
/// EXPORT UTIL
/// ------------------------------
class ShareCardExport {
  static Future<Uint8List> toPngBytes(
    GlobalKey repaintKey, {
    double pixelRatio = 2.0,
    Duration settle = const Duration(milliseconds: 160),
  }) async {
    final binding = WidgetsBinding.instance;

    // Triple settle to guarantee paint on slower devices
    await binding.endOfFrame;
    await Future<void>.delayed(const Duration(milliseconds: 16));
    await binding.endOfFrame;
    await Future<void>.delayed(const Duration(milliseconds: 16));
    await binding.endOfFrame;
    await Future<void>.delayed(settle);

    final boundary =
        repaintKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) {
      throw Exception('ShareCard boundary not found');
    }

    Future<Uint8List> capture(double pr) async {
      final ui.Image image = await boundary.toImage(pixelRatio: pr);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      try {
        image.dispose();
      } catch (_) {}
      if (byteData == null) throw Exception('Failed to encode PNG');
      return byteData.buffer.asUint8List();
    }

    try {
      return await capture(pixelRatio);
    } catch (_) {
      await Future<void>.delayed(const Duration(milliseconds: 120));
      return await capture(1.5);
    }
  }
}
