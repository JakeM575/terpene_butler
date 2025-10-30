import 'package:cached_network_image/cached_network_image.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';

/// Luxury 3:4 hero for Edibles with Storage/URL + cache-busting.
/// - Prefers a provided network URL (heroAiUrl) before hitting Storage.
/// - Memoizes the resolved URL to avoid re-fetching on rebuilds.
/// - Uses artVersion in both URL (query) and cacheKey.
/// - Optional gradient & watermark.
class EdibleHeroImage extends StatefulWidget {
  const EdibleHeroImage({
    super.key,
    // Either pass the full product map...
    this.product,
    // ...or pass direct fields (take precedence if provided).
    this.storagePath,
    this.artVersion,
    this.networkUrl, // <- NEW: direct URL shortcut (e.g., heroAiUrl)
    this.cornerRadius = 16,
    this.showGradient = true,
    this.gradientBottomOpacity = 0.87,
    this.gradientMidOpacity = 0.0,
    this.showWatermark = false,
    this.watermarkText = 'The Terpene Butler™',
  });

  final Map<String, dynamic>? product;
  final String? storagePath;
  final int? artVersion;
  final String? networkUrl; // <- NEW
  final double cornerRadius;
  final bool showGradient;
  final double gradientBottomOpacity;
  final double gradientMidOpacity;
  final bool showWatermark;
  final String watermarkText;

  @override
  State<EdibleHeroImage> createState() => _EdibleHeroImageState();
}

class _EdibleHeroImageState extends State<EdibleHeroImage> {
  Future<({String url, String cacheKey})?>? _future;

  String? _path() {
    final direct = widget.storagePath?.trim();
    if (direct != null && direct.isNotEmpty) return direct;
    final p = (widget.product?['heroAiPath'] as String?)?.trim();
    return (p != null && p.isNotEmpty) ? p : null;
  }

  String? _url() {
    final direct = widget.networkUrl?.trim();
    if (direct != null && direct.isNotEmpty) return direct;
    final u = (widget.product?['heroAiUrl'] as String?)?.trim();
    return (u != null && u.isNotEmpty) ? u : null;
  }

  int _version() {
    final v = widget.artVersion ?? (widget.product?['artVersion'] as int? ?? 0);
    return v < 0 ? 0 : v;
  }

  String _name() {
    final n = (widget.product?['name'] as String?)?.trim();
    return (n != null && n.isNotEmpty) ? n : 'Edible';
  }

  Future<({String url, String cacheKey})?> _resolveOnce() async {
    // 1) If we have a network URL, prefer it.
    final urlIn = _url();
    final v = _version();
    if (urlIn != null && urlIn.isNotEmpty) {
      final sep = urlIn.contains('?') ? '&' : '?';
      final withV = '$urlIn${sep}v=$v';
      // cacheKey uses path-ish shape when possible; URL fallback is fine.
      final key = 'edible-url:${withV}';
      return (url: withV, cacheKey: key);
    }

    // 2) Otherwise, try Firebase Storage path → signed URL.
    final p = _path();
    if (p == null || p.isEmpty) return null;

    try {
      final ref = FirebaseStorage.instance.ref(p);
      final raw = await ref.getDownloadURL();
      final sep = raw.contains('?') ? '&' : '?';
      final withV = '$raw${sep}v=$v';
      final key = '$p?v=$v';
      return (url: withV, cacheKey: key);
    } catch (_) {
      return null;
    }
  }

  void _refreshFutureIfNeeded() {
    _future ??= _resolveOnce();
  }

  @override
  void initState() {
    super.initState();
    _refreshFutureIfNeeded();
  }

  @override
  void didUpdateWidget(covariant EdibleHeroImage old) {
    super.didUpdateWidget(old);
    // Refresh future only when inputs that affect the resolved URL change.
    final changed = widget.storagePath != old.storagePath ||
        widget.networkUrl != old.networkUrl ||
        widget.artVersion != old.artVersion ||
        (widget.product?['heroAiPath'] != old.product?['heroAiPath']) ||
        (widget.product?['heroAiUrl'] != old.product?['heroAiUrl']) ||
        (widget.product?['artVersion'] != old.product?['artVersion']);
    if (changed) {
      _future = _resolveOnce();
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = widget.gradientBottomOpacity.clamp(0.0, 1.0);
    final mid = widget.gradientMidOpacity.clamp(0.0, 1.0);
    final radius = BorderRadius.circular(widget.cornerRadius);

    return Semantics(
      label: 'Edible image: ${_name()}',
      image: true,
      child: ClipRRect(
        borderRadius: radius,
        child: AspectRatio(
          aspectRatio: 3 / 4,
          child: FutureBuilder<({String url, String cacheKey})?>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return _Placeholder(gradient: widget.showGradient, bottom: bottom, mid: mid);
              }
              if (snap.hasError) {
                return _ErrorFrame(gradient: widget.showGradient, bottom: bottom, mid: mid);
              }
              final data = snap.data;
              if (data == null) {
                return _Placeholder(gradient: widget.showGradient, bottom: bottom, mid: mid);
              }

              final dpr = MediaQuery.devicePixelRatioOf(context);
              return Stack(
                fit: StackFit.expand,
                children: [
                  CachedNetworkImage(
                    imageUrl: data.url,
                    cacheKey: data.cacheKey,
                    fadeInDuration: const Duration(milliseconds: 220),
                    fit: BoxFit.cover,
                    placeholder: (_, __) =>
                        _Placeholder(gradient: widget.showGradient, bottom: bottom, mid: mid),
                    errorWidget: (_, __, ___) =>
                        _ErrorFrame(gradient: widget.showGradient, bottom: bottom, mid: mid),
                    // Render the final image with tuned quality & cache sizing.
                    imageBuilder: (ctx, provider) => Image(
                      image: provider,
                      fit: BoxFit.cover,
                      filterQuality: FilterQuality.medium,
                      // Rough cap; adjust if you see memory pressure.
                      // 3:4 tile; pick width based on layout — 400 is a sane grid width.
                      width: 400,
                      height: (400 / 3) * 4,
                    ),
                    memCacheWidth: (400 * dpr).round(),
                    memCacheHeight: ((400 / 3 * 4) * dpr).round(),
                  ),
                  if (widget.showGradient)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.center,
                          colors: [
                            Colors.black.withValues(alpha: bottom),
                            Colors.black.withValues(alpha: mid),
                          ],
                        ),
                      ),
                    ),
                  if (widget.showWatermark)
                    Positioned(
                      left: 12,
                      right: 12,
                      bottom: 10,
                      child: Text(
                        widget.watermarkText,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.88),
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
                  Colors.black.withValues(alpha: bottom),
                  Colors.black.withValues(alpha: mid),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _ErrorFrame extends StatelessWidget {
  const _ErrorFrame({
    this.gradient = true,
    this.bottom = 0.6,
    this.mid = 0.0,
  });

  final bool gradient;
  final double bottom;
  final double mid;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF1B0000), Color(0xFF000000)],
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
                  Colors.black.withValues(alpha: bottom),
                  Colors.black.withValues(alpha: mid),
                ],
              ),
            ),
          ),
        const Center(
          child: Icon(Icons.broken_image_outlined, color: Colors.white70, size: 40),
        ),
      ],
    );
  }
}
