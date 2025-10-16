// lib/services/share_card_service.dart
//
// ShareCardService — hardened release version with export-only watermark.
// - Frame-safe overlay capture (endOfFrame + settle delay)
// - Opaque rasterization (kills iOS "AlphaLast" warning)
// - Dynamic, subtle gold watermark at bottom-right (export only)
// - Clean logging + best-effort precache for budshots

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

String _ts() => DateTime.now().toIso8601String();
void _log(String m) => debugPrint('🧭 [ShareCard] ${_ts()}  $m');

class ShareCardService {
  ShareCardService._();
  static final ShareCardService i = ShareCardService._();

  // ────────────────────────────────────────────────────────────────
  // URL RESOLUTION + PRECACHE
  // ────────────────────────────────────────────────────────────────

  static Future<String?> resolveHttpsUrl(String? url) async {
    final u = (url ?? '').trim();
    if (u.isEmpty) return null;
    if (u.startsWith('http')) return u;
    if (u.startsWith('gs://')) {
      try {
        final ref = FirebaseStorage.instance.refFromURL(u);
        final https = await ref.getDownloadURL().timeout(const Duration(seconds: 5));
        _log('gs://→https resolved OK');
        return https;
      } catch (e) {
        _log('getDownloadURL failed for $u — $e');
      }
    }
    return null;
  }

  static Future<void> precacheBudshotIfAny(BuildContext context, String? gsOrHttpsUrl) async {
    final https = await resolveHttpsUrl(gsOrHttpsUrl);
    if (https == null) return;
    try {
      final prov = CachedNetworkImageProvider(https);
      await precacheImage(prov, context);
      _log('budshot precached');
    } catch (_) {/* best-effort */}
  }

  // ────────────────────────────────────────────────────────────────
  // PUBLIC API
  // ────────────────────────────────────────────────────────────────

  /// Renders [card] off-screen at [logicalSize], saves a PNG with an
  /// export-only watermark, and opens the system share sheet.
  static Future<void> shareNetworkCard({
    required BuildContext context,
    required Widget card,
    String fileName = 'terpene_butler_share.png',
    String? text,
    Size logicalSize = const Size(1080, 1920),
  }) async {
    _log('shareNetworkCard: START');
    try {
      // Ensure any pending layout/paints finish before we add our overlay.
      await WidgetsBinding.instance.endOfFrame;
      await Future.delayed(const Duration(milliseconds: 180));

      final path = await _captureAndSaveWidgetAsPng(
        context: context,
        widget: card,
        fileName: fileName,
        logicalSize: logicalSize,
      );

      _log('shareNetworkCard: image saved → $path');

      final renderBox = context.findRenderObject() as RenderBox?;
      final origin = renderBox != null
          ? (renderBox.localToGlobal(Offset.zero) & renderBox.size)
          : const Rect.fromLTWH(0, 0, 0, 0);

      final file = XFile(path, mimeType: 'image/png', name: fileName);
      await Share.shareXFiles([file], text: text, sharePositionOrigin: origin);
      _log('shareNetworkCard: Share.shareXFiles success');
    } catch (e, st) {
      _log('shareNetworkCard: ERROR → $e\n$st');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Share failed — $e'),
            backgroundColor: Colors.redAccent.shade200,
          ),
        );
      }
    }
  }

  // ────────────────────────────────────────────────────────────────
  // INTERNAL: CAPTURE + WATERMARK + SAVE
  // ────────────────────────────────────────────────────────────────

  static Future<String> _captureAndSaveWidgetAsPng({
    required BuildContext context,
    required Widget widget,
    String fileName = 'terpene_butler_share.png',
    Size logicalSize = const Size(1080, 1920),
  }) async {
    _log('_captureAndSaveWidgetAsPng: building overlay');

    final overlay = Overlay.of(context, rootOverlay: true) ??
        Navigator.of(context, rootNavigator: true).overlay;
    if (overlay == null) throw StateError('No overlay found for ShareCard.');

    final key = GlobalKey();
    final overlayEntry = OverlayEntry(
      builder: (_) => ColoredBox(
        color: Colors.black, // ensures opaque back buffer
        child: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox(
              width: logicalSize.width,
              height: logicalSize.height,
              child: widget,
            ),
          ),
        ),
      ),
    );

    overlay.insert(overlayEntry);
    _log('overlay inserted, waiting frames…');

    // Let layout/paint fully settle before capture
    await Future.delayed(const Duration(milliseconds: 250));
    await WidgetsBinding.instance.endOfFrame;

    final rb = key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (rb == null) throw StateError('Render boundary not found');

    try {
      // 1) capture opaque image (no alpha),
      // 2) add watermark,
      // 3) write PNG
      final img = await _captureOpaqueImage(rb, 3.0);
      final bytes = await _encodeWithWatermark(baseImage: img);
      img.dispose();

      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/$fileName');
      await file.writeAsBytes(bytes, flush: true);
      _log('PNG written to ${file.path} (${bytes.length} bytes)');

      return file.path;
    } finally {
      await Future.delayed(const Duration(milliseconds: 100));
      overlayEntry.remove();
      _log('overlay removed');
    }
  }

  /// Captures the repaint boundary as an opaque image (black background),
  /// eliminating premultiplied alpha artifacts and iOS "AlphaLast" warnings.
  static Future<ui.Image> _captureOpaqueImage(
    RenderRepaintBoundary rb,
    double pixelRatio,
  ) async {
    _log('_captureOpaqueImage: @$pixelRatio');
    final raw = await rb.toImage(pixelRatio: pixelRatio);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final w = raw.width.toDouble();
    final h = raw.height.toDouble();

    // Force opaque black background, then draw the content.
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = const Color(0xFF000000));
    canvas.drawImage(raw, Offset.zero, Paint());

    final picture = recorder.endRecording();
    final opaque = await picture.toImage(raw.width, raw.height);
    raw.dispose();
    return opaque;
  }

  /// Draws a subtle, slightly larger gold watermark in the bottom-right safe area,
  /// then encodes the final PNG. Font size auto-scales with width.
  static Future<Uint8List> _encodeWithWatermark({
    required ui.Image baseImage,
    String text = 'Shared via The Terpene Butler™',
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final size = Size(baseImage.width.toDouble(), baseImage.height.toDouble());

    // Draw base image
    canvas.drawImage(baseImage, Offset.zero, Paint());

    // Dynamic sizing: ~2.6% of width (1080 → ~28px), clamped for safety
    final fs = _clamp(baseImage.width * 0.026, 22.0, 36.0);
    const gold = Color(0xFFC5A253);

    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'PlayfairDisplay', // graceful fallback if not bundled
          fontWeight: FontWeight.w600,
          fontSize: fs,
          color: gold,
          letterSpacing: -0.25,
        ),
      ),
      maxLines: 1,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: size.width * 0.9);

    // Placement with generous safe padding (a bit larger than before)
    final pad = _clamp(baseImage.width * 0.035, 26.0, 42.0); // scale with width
    final dx = size.width - tp.width - pad;
    final dy = size.height - tp.height - pad;

    // Soft shadow for legibility on bright story backgrounds
    final shadow = Paint()
      ..color = Colors.black.withOpacity(0.35)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);
    canvas.save();
    canvas.translate(dx + 1, dy + 1);
    canvas.drawRect(Rect.fromLTWH(0, 0, tp.width, tp.height), shadow);
    canvas.restore();

    // Elegant overall opacity—keeps it luxe, not loud
    canvas.saveLayer(
      Rect.fromLTWH(0, 0, size.width, size.height),
      Paint()..color = Colors.white.withOpacity(0.42),
    );
    tp.paint(canvas, Offset(dx, dy));
    canvas.restore();

    final picture = recorder.endRecording();
    final out = await picture.toImage(baseImage.width, baseImage.height);
    final data = await out.toByteData(format: ui.ImageByteFormat.png);
    out.dispose();
    if (data == null) {
      throw StateError('encode watermark: toByteData returned null');
    }
    return data.buffer.asUint8List();
  }

  static double _clamp(double v, double min, double max) =>
      v < min ? min : (v > max ? max : v);
}
