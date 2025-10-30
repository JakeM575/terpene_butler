// lib/widgets/share_card_canvas.dart
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';

/// 1080x1920 share canvas for strain cards.
/// Designed to be rendered off-screen by ShareCardService.
class ShareCardCanvas extends StatelessWidget {
  final String strainName;
  final String? budshotHttps;      // resolved https (not gs://)
  final List<Widget> flavorIcons;  // prebuilt icon widgets (e.g., Image.asset)
  final List<String> effects;
  final String terpeneName;

  // Optional config
  final String logoAsset;
  final String monogramAsset;
  final String? cacheBust; // e.g., Remote Config artVersion -> "?v=123"
  final double iconSize;   // logical pixels for flavor icons
  final EdgeInsets padding;

  const ShareCardCanvas({
    super.key,
    required this.strainName,
    required this.budshotHttps,
    required this.flavorIcons,
    required this.effects,
    required this.terpeneName,
    this.logoAsset = 'assets/images/terpene_butler_logo.png',
    this.monogramAsset = 'assets/images/monogram_leaf_only_dark.png',
    this.cacheBust,
    this.iconSize = 56,
    this.padding = const EdgeInsets.all(64.0),
  });

  @override
  Widget build(BuildContext context) {
    // Gold brand color once, avoid magic numbers.
    const gold = Color(0xFFC5A253);

    final bg = _BackgroundLayer(
      budshotHttps: budshotHttps,
      monogramAsset: monogramAsset,
      cacheBust: cacheBust,
    );

    return SizedBox(
      width: 1080,
      height: 1920,
      child: Stack(
        fit: StackFit.expand,
        children: [
          bg,

          // Bottom gradient for legibility
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.center,
                colors: [Colors.black87, Colors.transparent],
              ),
            ),
          ),

          // Foreground content
          Padding(
            padding: padding,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Strain name (wrap-safe, slight glow)
                _ShadowText(
                  strainName,
                  maxLines: 2,
                  allowWrap: true,
                  style: const TextStyle(
                    fontFamily: 'PlayfairDisplay',
                    fontSize: 72,
                    fontWeight: FontWeight.bold,
                    color: gold,
                    height: 1.05,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(height: 28),

                // Terpene label (caps)
                _ShadowText(
                  'TERPENE: ${_caps(terpeneName)}',
                  allowWrap: true,
                  style: const TextStyle(
                    fontFamily: 'PlayfairDisplay',
                    fontSize: 36,
                    color: Colors.white,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 20),

                // Flavor icons (normalized size)
                Wrap(
                  spacing: 20,
                  runSpacing: 16,
                  children: flavorIcons
                      .map((w) => SizedBox(
                            width: iconSize,
                            height: iconSize,
                            child: Center(child: w),
                          ))
                      .toList(),
                ),
                const SizedBox(height: 24),

                // Effects line (trim to 3, wrap-safe)
                _ShadowText(
                  effects.take(3).join(' • '),
                  maxLines: 2,
                  allowWrap: true,
                  style: const TextStyle(
                    fontFamily: 'PlayfairDisplay',
                    fontSize: 30,
                    color: Colors.white70,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 40),

                // Branding footer
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Image.asset(logoAsset, height: 96, semanticLabel: 'Terpene Butler logo'),
                    const SizedBox(width: 24),
                    const Expanded(
                      child: _ShadowText(
                        'Recommended by\nThe Terpene Butler™',
                        maxLines: 2,
                        allowWrap: true,
                        style: TextStyle(
                          fontFamily: 'PlayfairDisplay',
                          fontSize: 28,
                          color: Colors.white,
                          height: 1.15,
                        ),
                      ),
                    ),
                  ],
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
}

/// Background with network budshot (cached) or monogram fallback.
/// No fades/animations (prevents missed frames during capture).
class _BackgroundLayer extends StatelessWidget {
  const _BackgroundLayer({
    required this.budshotHttps,
    required this.monogramAsset,
    this.cacheBust,
  });

  final String? budshotHttps;
  final String monogramAsset;
  final String? cacheBust;

  @override
  Widget build(BuildContext context) {
    final hasUrl = (budshotHttps != null && budshotHttps!.startsWith('http'));
    final url = (hasUrl && cacheBust != null && cacheBust!.isNotEmpty)
        ? _appendCacheBust(budshotHttps!, cacheBust!)
        : budshotHttps;

    if (hasUrl) {
      return CachedNetworkImage(
        imageUrl: url!,
        fit: BoxFit.cover,
        fadeInDuration: Duration.zero,
        fadeOutDuration: Duration.zero,
        memCacheWidth: 1080,
        memCacheHeight: 1920,
        placeholder: (_, __) => Image.asset(monogramAsset, fit: BoxFit.cover),
        errorWidget: (_, __, ___) => Image.asset(monogramAsset, fit: BoxFit.cover),
      );
    }

    return Image.asset(monogramAsset, fit: BoxFit.cover);
  }

  String _appendCacheBust(String url, String v) {
    final hasQuery = url.contains('?');
    return hasQuery ? '$url&v=$v' : '$url?v=$v';
  }
}

/// Text with a subtle shadow to remain readable over busy photos.
class _ShadowText extends StatelessWidget {
  const _ShadowText(
    this.text, {
    required this.style,
    this.maxLines,
    this.allowWrap = false,
  });

  final String text;
  final TextStyle style;
  final int? maxLines;
  final bool allowWrap;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: maxLines,
      softWrap: allowWrap,
      overflow: allowWrap ? TextOverflow.visible : TextOverflow.ellipsis,
      style: style.copyWith(
        shadows: const [
          Shadow(blurRadius: 6, color: Colors.black54, offset: Offset(0, 1)),
          Shadow(blurRadius: 18, color: Colors.black45, offset: Offset(0, 2)),
        ],
      ),
    );
  }
}
