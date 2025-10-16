// lib/widgets/edible_hero_image.dart
import 'package:cached_network_image/cached_network_image.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';

/// Luxury 3:4 hero for Edibles with Storage-signed URL + cache-busting.
/// - Uses artVersion for both query param *and* cacheKey (CDN-safe).
/// - Works with a Firestore `product` map or direct fields.
/// - Optional gradient & watermark.
class EdibleHeroImage extends StatelessWidget {
  const EdibleHeroImage({
    super.key,
    // Either pass the full product map...
    this.product,
    // ...or pass path/version directly (takes precedence if provided).
    this.storagePath,
    this.artVersion,
    this.cornerRadius = 16,
    this.showGradient = true,
    this.gradientBottomOpacity = 0.87,
    this.gradientMidOpacity = 0.0,
    // Watermark is typically OFF in grids/rails, ON in detail if you want.
    this.showWatermark = false,
    this.watermarkText = 'The Terpene Butler™',
  });

  /// Firestore product map with `heroAiPath`, `artVersion`, `name`
  final Map<String, dynamic>? product;

  /// Optional direct storage path override (e.g., 'app_images/edibles/slug/hero_ai.png')
  final String? storagePath;

  /// Optional direct art version override
  final int? artVersion;

  final double cornerRadius;
  final bool showGradient;
  final double gradientBottomOpacity;
  final double gradientMidOpacity;

  final bool showWatermark;
  final String watermarkText;

  String? _path() {
    if (storagePath != null && storagePath!.trim().isNotEmpty) {
      return storagePath!.trim();
    }
    final p = (product?['heroAiPath'] as String?)?.trim();
    // FIX: return non-empty path, otherwise null
    return (p != null && p.isNotEmpty) ? p : null;
  }

  int _version() {
    final v = artVersion ?? (product?['artVersion'] as int? ?? 0);
    return v < 0 ? 0 : v;
  }

  String _name() {
    final n = (product?['name'] as String?)?.trim();
    return (n != null && n.isNotEmpty) ? n : 'Edible';
  }

  Future<({String url, String cacheKey})?> _resolveSigned() async {
    final p = _path();
    if (p == null || p.isEmpty) return null;
    try {
      final ref = FirebaseStorage.instance.ref(p);
      final raw = await ref.getDownloadURL();
      final v = _version();
      final sep = raw.contains('?') ? '&' : '?';
      final url = '$raw${sep}v=$v';
      // Some intermediaries ignore query params; force cache-bust via cacheKey too.
      final cacheKey = '$p?v=$v';
      return (url: url, cacheKey: cacheKey);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = gradientBottomOpacity.clamp(0.0, 1.0);
    final mid = gradientMidOpacity.clamp(0.0, 1.0);

    return Semantics(
      label: 'Edible image: ${_name()}',
      image: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(cornerRadius),
        child: AspectRatio(
          aspectRatio: 3 / 4,
          child: FutureBuilder<({String url, String cacheKey})?>(
            future: _resolveSigned(),
            builder: (context, snap) {
              // While loading or if no path, show premium placeholder
              if (snap.connectionState == ConnectionState.waiting) {
                return _Placeholder(gradient: showGradient, bottom: bottom, mid: mid);
              }
              if (snap.hasError) {
                return const _ErrorFrame();
              }
              final data = snap.data;
              if (data == null) {
                return _Placeholder(gradient: showGradient, bottom: bottom, mid: mid);
              }

              return Stack(
                fit: StackFit.expand,
                children: [
                  // Using cacheKey guarantees a new cached file per artVersion bump.
                  CachedNetworkImage(
                    imageUrl: data.url,
                    cacheKey: data.cacheKey,
                    fit: BoxFit.cover,
                    fadeInDuration: const Duration(milliseconds: 220),
                    placeholder: (_, __) =>
                        _Placeholder(gradient: showGradient, bottom: bottom, mid: mid),
                    errorWidget: (_, __, ___) => const _ErrorFrame(),
                  ),
                  if (showGradient)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.center,
                          colors: [
                            Colors.black.withOpacity(bottom),
                            Colors.black.withOpacity(mid),
                          ],
                        ),
                      ),
                    ),
                  if (showWatermark)
                    Positioned(
                      left: 12,
                      right: 12,
                      bottom: 10,
                      child: Text(
                        watermarkText,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.88),
                          fontFamily: 'PlayfairDisplay',
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.2,
                          shadows: const [Shadow(blurRadius: 2, color: Colors.black)],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({
    required this.gradient,
    required this.bottom,
    required this.mid,
  });

  final bool gradient;
  final double bottom;
  final double mid;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // Matte, slightly alive background to feel premium while loading.
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF0F0F0F), Color(0xFF1B1B1B)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        if (gradient)
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.center,
                colors: [
                  Colors.black.withOpacity(bottom),
                  Colors.black.withOpacity(mid),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _ErrorFrame extends StatelessWidget {
  const _ErrorFrame();
  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Icon(Icons.broken_image_outlined, color: Colors.white70, size: 40),
    );
  }
}
