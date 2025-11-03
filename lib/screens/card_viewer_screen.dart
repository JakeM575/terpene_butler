// lib/screens/card_viewer_screen.dart
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:gallery_saver_plus/gallery_saver.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

class CardViewerScreen extends StatefulWidget {
  final String title;
  final String serial; // e.g., "No. 001/250"
  final String rarity;

  // Back-compat (URLs already resolved)
  final String? frontUrl;
  final String? backUrl;

  // Preferred: storage paths + version (for cache-bust)
  final String? frontPath;
  final String? backPath;
  final int? version;

  final Object? heroTag;

  const CardViewerScreen({
    super.key,
    required this.title,
    required this.serial,
    required this.rarity,
    this.frontUrl,
    this.backUrl,
    this.frontPath,
    this.backPath,
    this.version,
    this.heroTag,
  });

  @override
  State<CardViewerScreen> createState() => _CardViewerScreenState();
}

class _CardViewerScreenState extends State<CardViewerScreen>
    with SingleTickerProviderStateMixin {
  static const _gold = Color(0xFFC5A253);

  late final AnimationController _ctrl;
  bool _isFront = true;

  String? _frontResolved;
  String? _backResolved;

  final GlobalKey _captureKey = GlobalKey();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
      value: 0.0,
    );
    _resolveIfNeeded();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _resolveIfNeeded() async {
    try {
      if ((widget.frontUrl?.isNotEmpty ?? false) &&
          (widget.backUrl?.isNotEmpty ?? false)) {
        _frontResolved = widget.frontUrl!;
        _backResolved = widget.backUrl!;
      } else if (widget.frontPath != null &&
          widget.backPath != null &&
          widget.version != null) {
        _frontResolved = await _signedUrl(widget.frontPath!, widget.version!);
        _backResolved = await _signedUrl(widget.backPath!, widget.version!);
      }

      if (mounted) {
        if (_frontResolved != null) {
          await precacheImage(
              CachedNetworkImageProvider(_frontResolved!), context);
        }
        if (_backResolved != null) {
          await precacheImage(
              CachedNetworkImageProvider(_backResolved!), context);
        }
        setState(() {});
      }
    } catch (_) {
      if (mounted) setState(() {});
    }
  }

  Future<String> _signedUrl(String path, int version) async {
    final ref = FirebaseStorage.instance.ref(path);
    final raw = await ref.getDownloadURL(); // includes token
    final sep = raw.contains('?') ? '&' : '?';
    return '$raw${sep}v=$version';
  }

  void _toggle() {
    setState(() => _isFront = !_isFront);
    _isFront ? _ctrl.reverse() : _ctrl.forward();
  }

  // ─────────────────────────── Capture / Save / Share ─────────────────────────

  Future<Uint8List?> _capturePng({double pixelRatio = 3.0}) async {
    try {
      // Let final frame paint (esp. after flip)
      await WidgetsBinding.instance.endOfFrame;

      final boundary =
          _captureKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return null;

      ui.Image img = await boundary.toImage(pixelRatio: pixelRatio);
      final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
      try {
        img.dispose();
      } catch (_) {}
      return byteData?.buffer.asUint8List();
    } catch (_) {
      // Fallback downscale if needed
      try {
        final boundary =
            _captureKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
        if (boundary == null) return null;
        ui.Image img = await boundary.toImage(pixelRatio: 2.0);
        final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
        try {
          img.dispose();
        } catch (_) {}
        return byteData?.buffer.asUint8List();
      } catch (_) {
        return null;
      }
    }
  }

  Future<void> _saveToPhotos() async {
    if (_busy) return;
    setState(() => _busy = true);

    try {
      final png = await _capturePng();
      if (png == null) {
        _toast('Could not capture card.');
        return;
      }

      // Write bytes to a temporary file; GallerySaver works with file paths
      final dir = await getTemporaryDirectory();
      final filename =
          'Butler_${widget.title.replaceAll(" ", "_")}_${DateTime.now().millisecondsSinceEpoch}.png';
      final path = '${dir.path}/$filename';
      final f = File(path);
      await f.writeAsBytes(png, flush: true);

      // Save to Photos/Gallery; creates album on Android if needed
      final ok = await GallerySaver.saveImage(path, albumName: 'Terpene Butler');

      // Clean up temp
      try {
        await f.delete();
      } catch (_) {}

      _toast(ok == true ? 'Saved to Photos.' : 'Save failed.');
    } catch (e) {
      _toast('Save failed — $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareImage() async {
    if (_busy) return;
    setState(() => _busy = true);

    try {
      final png = await _capturePng();
      if (png == null) {
        _toast('Could not capture card.');
        return;
      }

      final dir = await getTemporaryDirectory();
      final filename = '${widget.title.replaceAll(" ", "_")}.png';
      final path = '${dir.path}/$filename';
      final f = File(path);
      await f.writeAsBytes(png, flush: true);

      await Share.shareXFiles(
        [XFile(path, mimeType: 'image/png', name: filename)],
        text: '${widget.title} • ${widget.rarity} • The Terpene Butler™',
      );
    } catch (e) {
      _toast('Share failed — $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.black87,
      ),
    );
  }

  // ────────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final rarityColor =
        widget.rarity.toLowerCase() == 'epic' ? const Color(0xFFE6D6FF) : _gold;

    return Stack(
      children: [
        Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            title: Text(widget.title),
            actions: [
              if (widget.serial.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Center(
                    child: Text(
                      widget.serial,
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ),
                ),
              IconButton(
                tooltip: 'Save to Photos',
                icon: const Icon(Icons.download_outlined, color: _gold),
                onPressed: _busy ? null : _saveToPhotos,
              ),
              IconButton(
                tooltip: 'Share',
                icon: const Icon(Icons.ios_share, color: _gold),
                onPressed: _busy ? null : _shareImage,
              ),
            ],
          ),
          body: Center(
            child: GestureDetector(
              onTap: _toggle,
              onDoubleTap: _toggle,
              child: AnimatedBuilder(
                animation: _ctrl,
                builder: (context, _) {
                  final angle = _ctrl.value * 3.14159265;
                  final showingBack = angle > 1.5707963; // >90°
                  final mirror = showingBack
                      ? (Matrix4.identity()..rotateY(3.14159265))
                      : Matrix4.identity();

                  final url = showingBack ? _backResolved : _frontResolved;

                  return Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, 0.0012) // perspective
                      ..rotateY(angle),
                    child: Transform(
                      alignment: Alignment.center,
                      transform: mirror,
                      child: Hero(
                        tag: widget.heroTag ?? widget.title,
                        child: AspectRatio(
                          aspectRatio: 0.66,
                          child: RepaintBoundary(
                            key: _captureKey,
                            child: Container(
                              decoration: BoxDecoration(
                                color: const Color(0xFF101010),
                                borderRadius: BorderRadius.circular(20),
                                border:
                                    Border.all(color: _gold.withOpacity(0.5)),
                                boxShadow: const [
                                  BoxShadow(
                                      color: Colors.black54, blurRadius: 14),
                                ],
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: _ZoomableImage(url: url),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Rarity chip
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.55),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: rarityColor.withOpacity(0.7)),
                    ),
                    child: Text(
                      widget.rarity.toUpperCase(),
                      style: TextStyle(
                        color: rarityColor,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                  Text(
                    _isFront ? 'Tap to view BACK' : 'Tap to view FRONT',
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),
          ),
        ),

        if (_busy)
          const ColoredBox(
            color: Color(0x88000000),
            child: Center(
              child: CircularProgressIndicator(color: _gold),
            ),
          ),
      ],
    );
  }
}

class _ZoomableImage extends StatelessWidget {
  final String? url;
  const _ZoomableImage({required this.url});

  @override
  Widget build(BuildContext context) {
    if (url == null || url!.isEmpty) {
      return const _PlaceholderCard();
    }
    return InteractiveViewer(
      minScale: 0.9,
      maxScale: 4.0,
      child: CachedNetworkImage(
        imageUrl: url!,
        fit: BoxFit.cover,
        placeholder: (_, __) =>
            const Center(child: CircularProgressIndicator(strokeWidth: 1)),
        errorWidget: (_, __, ___) => const _PlaceholderCard(),
      ),
    );
  }
}

class _PlaceholderCard extends StatelessWidget {
  const _PlaceholderCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF101010),
      alignment: Alignment.center,
      child: const Icon(Icons.image_not_supported,
          color: Colors.white30, size: 36),
    );
  }
}
