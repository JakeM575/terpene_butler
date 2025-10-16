// lib/widgets/share_card_net.dart
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';

/// Network-image tasting card for sharing/export (fixed 1080x1920 canvas).
/// Pair with ShareCardService.shareWidgetAsPng(...) after precaching.
class ShareCardNet extends StatelessWidget {
  final String strainName;
  /// Full network URL (HTTPS strongly recommended).
  final String? strainImageUrl;

  /// Already-prepared, brand-matched flavor icon widgets (chips/images).
  final List<Widget> flavorIcons;

  /// Display up to ~3 effects inline.
  final List<String> effects;

  /// Pretty terpene name for the subtitle.
  final String terpeneName;

  /// Brand assets
  final String logoAsset;       // e.g. 'assets/images/terpene_butler_logo.png'
  final String monogramBgAsset; // e.g. 'assets/images/monogram_leaf_only_dark.png'

  /// Optional cache buster (e.g., Remote Config artVersion).
  final String? cacheBust;

  /// Optional CTA block (hidden by default).
  /// Provide a QR image asset path (square-ish) and a short caption to show a CTA stripe.
  final String? qrAsset;
  final String? ctaCaption;

  const ShareCardNet({
    super.key,
    required this.strainName,
    required this.strainImageUrl,
    required this.flavorIcons,
    required this.effects,
    required this.terpeneName,
    required this.logoAsset,
    this.monogramBgAsset = 'assets/images/monogram_leaf_only_dark.png',
    this.cacheBust,
    this.qrAsset,
    this.ctaCaption,
  });

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFC5A253);
    const offWhite = Color(0xFFF4F2EE);

    // Fixed capture canvas
    const canvasW = 1080.0;
    const canvasH = 1920.0;
    const pad = 72.0;
    const innerW = canvasW - pad * 2; // 936
    const imageH = 540.0;

    // Trim effects for compact display
    final shownEffects =
        (effects.isEmpty ? const ['Relaxed', 'Euphoric'] : effects).take(3).toList();

    final hasCta = (qrAsset != null && qrAsset!.isNotEmpty) ||
        (ctaCaption != null && ctaCaption!.trim().isNotEmpty);

    final bg = _BackgroundLayer(
      monogramAsset: monogramBgAsset,
      imageUrl: _bust(strainImageUrl, cacheBust),
    );

    return SizedBox(
      width: canvasW,
      height: canvasH,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Background
          bg,

          // Bottom gradient for legibility
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.center,
                colors: [Colors.black87, Colors.transparent],
              ),
            ),
          ),

          // Foreground content
          Padding(
            padding: const EdgeInsets.all(pad),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Title — wrap-safe up to 2 lines
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: innerW),
                  child: Text(
                    strainName,
                    maxLines: 2,
                    softWrap: true,
                    overflow: TextOverflow.visible,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: offWhite,
                      fontFamily: 'PlayfairDisplay',
                      fontWeight: FontWeight.w700,
                      fontSize: 96,
                      height: 1.08,
                      letterSpacing: 0.2,
                      shadows: [
                        Shadow(blurRadius: 12, color: Colors.black54, offset: Offset(0, 2)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 28),

                // Network hero (with strong fallback + gapless decoding)
                ClipRRect(
                  borderRadius: BorderRadius.circular(36),
                  child: SizedBox(
                    width: innerW,
                    height: imageH,
                    child: _HeroNet(
                      url: _bust(strainImageUrl, cacheBust),
                      fallbackAsset: monogramBgAsset,
                    ),
                  ),
                ),

                const SizedBox(height: 32),

                // Flavor icons
                if (flavorIcons.isNotEmpty)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: innerW),
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 36,
                      runSpacing: 16,
                      children: flavorIcons,
                    ),
                  ),
                if (flavorIcons.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  const _SmallGoldLabel(text: 'FLAVOR'),
                ],

                const SizedBox(height: 10),

                // Effects — wrap-safe (up to 2 lines)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: innerW),
                  child: Text(
                    shownEffects.join(' · '),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    softWrap: true,
                    overflow: TextOverflow.visible,
                    style: const TextStyle(
                      color: gold,
                      fontFamily: 'PlayfairDisplay',
                      fontStyle: FontStyle.italic,
                      fontWeight: FontWeight.w600,
                      fontSize: 64,
                      height: 1.12,
                      shadows: [
                        Shadow(blurRadius: 10, color: Colors.black54, offset: Offset(0, 2)),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 14),
                const _SmallGoldLabel(text: 'TERPENE'),
                const SizedBox(height: 8),

                // Terpene name — wrap-safe (up to 2 lines)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: innerW),
                  child: Text(
                    _caps(terpeneName),
                    maxLines: 2,
                    softWrap: true,
                    overflow: TextOverflow.visible,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: offWhite,
                      fontFamily: 'PlayfairDisplay',
                      fontWeight: FontWeight.w700,
                      fontSize: 84,
                      height: 1.08,
                      shadows: [
                        Shadow(blurRadius: 12, color: Colors.black54, offset: Offset(0, 2)),
                      ],
                    ),
                  ),
                ),

                const Spacer(),

                // Optional CTA block (QR + caption)
                if (hasCta) ...[
                  const SizedBox(height: 8),
                  _CtaStripe(qrAsset: qrAsset, caption: ctaCaption),
                  const SizedBox(height: 20),
                ],

                // Branding row — wrap-safe tagline
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: innerW),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Image.asset(
                        logoAsset,
                        height: 120,
                        fit: BoxFit.contain,
                        semanticLabel: 'Terpene Butler logo',
                        errorBuilder: (_, __, ___) =>
                            const SizedBox(height: 120, width: 120),
                      ),
                      const SizedBox(width: 24),
                      const Expanded(child: _BrandingBlock()),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _caps(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1).toLowerCase();

  static String? _bust(String? url, String? v) {
    final u = (url ?? '').trim();
    if (u.isEmpty || v == null || v.isEmpty) return u.isEmpty ? null : u;
    return u.contains('?') ? '$u&v=$v' : '$u?v=$v';
  }
}

/// Background with network budshot (cached) or monogram fallback.
/// No fades/animations (prevents missed frames during capture).
class _BackgroundLayer extends StatelessWidget {
  const _BackgroundLayer({
    required this.monogramAsset,
    required this.imageUrl,
  });

    final String monogramAsset;
    final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    final url = (imageUrl ?? '').trim();
    final hasUrl = url.startsWith('https://');

    if (!hasUrl) {
      return Image.asset(monogramAsset, fit: BoxFit.cover);
    }

    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.cover,
      fadeInDuration: Duration.zero,
      fadeOutDuration: Duration.zero,
      memCacheWidth: 1080,
      memCacheHeight: 1920,
      placeholder: (_, __) => Image.asset(monogramAsset, fit: BoxFit.cover),
      errorWidget: (_, __, ___) => Image.asset(monogramAsset, fit: BoxFit.cover),
    );
  }
}

/// Network hero slice with robust loading + fallback, tuned for capture.
/// Using CachedNetworkImage here ensures cache hits after precache.
class _HeroNet extends StatelessWidget {
  final String? url;
  final String fallbackAsset;
  const _HeroNet({required this.url, required this.fallbackAsset});

  @override
  Widget build(BuildContext context) {
    final u = (url ?? '').trim();
    final valid = u.startsWith('https://'); // ATS-safe

    if (!valid) {
      return _MonogramFill(asset: fallbackAsset);
    }

    return CachedNetworkImage(
      imageUrl: u,
      fit: BoxFit.cover,
      fadeInDuration: Duration.zero,
      fadeOutDuration: Duration.zero,
      memCacheWidth: 1080,
      memCacheHeight: 540,
      placeholder: (_, __) => _MonogramFill(asset: fallbackAsset),
      errorWidget: (_, __, ___) => _MonogramFill(asset: fallbackAsset),
    );
  }
}

class _MonogramFill extends StatelessWidget {
  final String asset;
  const _MonogramFill({required this.asset});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black,
        image: DecorationImage(
          image: AssetImage(asset),
          fit: BoxFit.cover,
          opacity: 0.24,
        ),
      ),
    );
  }
}

class _BrandingBlock extends StatelessWidget {
  const _BrandingBlock();

  @override
  Widget build(BuildContext context) {
    const offWhite = Color(0xFFF4F2EE);
    const grayTagline = Color(0xFFBFC2C7);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: const [
        // Wrap-safe line
        Text(
          'Recommended by',
          maxLines: 2,
          softWrap: true,
          overflow: TextOverflow.visible,
          style: TextStyle(
            fontFamily: 'PlayfairDisplay',
            fontSize: 50,
            color: offWhite,
            fontWeight: FontWeight.w500,
          ),
        ),
        // Brand line (allow wrap to avoid clipping)
        Text(
          'The Terpene Butler™',
          maxLines: 2,
          softWrap: true,
          overflow: TextOverflow.visible,
          style: TextStyle(
            fontFamily: 'PlayfairDisplay',
            fontSize: 70,
            color: offWhite,
            fontWeight: FontWeight.w700,
            height: 1.08,
          ),
        ),
        SizedBox(height: 6),
        // Tagline — up to 2 lines, no ellipsis
        Text(
          'Luxury Cannabis, Personally Selected',
          maxLines: 2,
          softWrap: true,
          overflow: TextOverflow.visible,
          style: TextStyle(
            fontFamily: 'PlayfairDisplay',
            fontStyle: FontStyle.italic,
            fontSize: 38,
            color: grayTagline,
          ),
        ),
      ],
    );
  }
}

class _SmallGoldLabel extends StatelessWidget {
  final String text;
  const _SmallGoldLabel({required this.text});

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFC5A253);
    return Text(
      text,
      style: const TextStyle(
        letterSpacing: 3,
        fontSize: 36,
        color: gold,
        fontWeight: FontWeight.w600,
        fontFamily: 'PlayfairDisplay',
        shadows: [
          Shadow(blurRadius: 8, color: Colors.black45, offset: Offset(0, 1)),
        ],
      ),
    );
  }
}

/// Optional CTA stripe for QR + caption (kept minimal; enable when needed).
class _CtaStripe extends StatelessWidget {
  final String? qrAsset;
  final String? caption;
  const _CtaStripe({required this.qrAsset, required this.caption});

  @override
  Widget build(BuildContext context) {
    if ((qrAsset == null || qrAsset!.isEmpty) &&
        (caption == null || caption!.trim().isEmpty)) {
      return const SizedBox.shrink();
    }
    const gold = Color(0xFFC5A253);
    const offWhite = Color(0xFFF4F2EE);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.35),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: gold.withOpacity(0.45)),
      ),
      child: Row(
        children: [
          if (qrAsset != null && qrAsset!.isNotEmpty) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                qrAsset!,
                width: 120,
                height: 120,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox(width: 120, height: 120),
              ),
            ),
            const SizedBox(width: 14),
          ],
          if (caption != null && caption!.trim().isNotEmpty)
            Expanded(
              child: Text(
                caption!,
                maxLines: 3,
                softWrap: true,
                overflow: TextOverflow.visible,
                style: const TextStyle(
                  color: offWhite,
                  fontFamily: 'PlayfairDisplay',
                  fontSize: 34,
                  height: 1.2,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

