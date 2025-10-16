// lib/widgets/availability_block.dart
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';

import '../services/analytics.dart';
import '../utils/links.dart'; // buildMenuLinks(...), openFirstWorking(...), MenuProvider

class AvailabilityBlock extends StatelessWidget {
  final String strainName;

  /// Optional context to improve provider search and fallback queries.
  final String? storeName;     // e.g., selected dispensary / brand
  final String? storeAddress;  // single-line address; used to parse City, ST
  final String? city;          // pass if you already have it
  final String? region;        // pass if you already have it (e.g., "CO")
  /// Store homepage (brand site) if known.
  final String? website;
  /// Direct provider menu URL if known (Dutchie/Jane/Leafly/Weedmaps).
  final String? menuUrl;       // ← NEW

  static const _gold = Color(0xFFC5A253);

  const AvailabilityBlock({
    super.key,
    required this.strainName,
    this.storeName,
    this.storeAddress,
    this.city,
    this.region,
    this.website,
    this.menuUrl,              // ← NEW
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 46,
      child: OutlinedButton.icon(
        onPressed: () => _showMenuSheet(context),
        icon: const Icon(Icons.menu_book, color: _gold, size: 18),
        label: const Text(
          'Check Menus',
          style: TextStyle(
            color: _gold,
            fontFamily: 'PlayfairDisplay',
            fontWeight: FontWeight.w600,
            letterSpacing: 0.3,
          ),
        ),
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: _gold),
          foregroundColor: _gold,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }

  // ────────────────────────────────────────────────────────────────────────────
  // Bottom sheet with RC-guarded providers + Website + Google fallback
  Future<void> _showMenuSheet(BuildContext context) async {
    final rc = FirebaseRemoteConfig.instance;

    // RC guards (booleans; Jane also allowed if creds present)
    final showJane = rc.getBool('menus_show_jane') ||
        rc.getString('jane_token').trim().isNotEmpty ||
        rc.getString('jane_base_url').trim().isNotEmpty;
    final showDutchie  = rc.getBool('menus_show_dutchie');
    final showWeedmaps = rc.getBool('menus_show_weedmaps');
    final showLeafly   = rc.getBool('menus_show_leafly');

    Analytics.i.logEvent('menu_sheet_open', {
      'strain': strainName,
      'jane': showJane,
      'dutchie': showDutchie,
      'weedmaps': showWeedmaps,
      'leafly': showLeafly,
      'has_website': (website ?? '').trim().isNotEmpty,
      'has_menuUrl': (menuUrl ?? '').trim().isNotEmpty, // ← NEW
    });

    final tiles = <Widget>[];

    // 0) Direct provider menu (preferred if present)
    if ((menuUrl ?? '').trim().isNotEmpty) {
      tiles.add(_tile(
        icon: Icons.storefront,
        label: 'Live Menu',
        onTap: () async {
          final url = menuUrl!.trim();
          final provider = _detectProvider(url);
          Analytics.i.logEvent('menu_provider_open', {
            'provider': provider.name, // 'dutchie'/'jane'/'leafly'/'weedmaps'/'unknown'
          });
          await _safeLaunch(Uri.parse(_withHttpScheme(url)));
          _pop(context);
        },
      ));
    }

    // 1) Website (if available)
    if ((website ?? '').trim().isNotEmpty) {
      tiles.add(_tile(
        icon: Icons.link,
        label: 'Website',
        onTap: () async {
          Analytics.i.logEvent('menu_provider_open', {'provider': 'website'});
          final uri = Uri.parse(_withHttpScheme(website!.trim()));
          await _safeLaunch(uri);
          _pop(context);
        },
      ));
    }

    // 2) Providers (RC-gated) – only useful when we do NOT have a direct link
    if ((menuUrl ?? '').trim().isEmpty) {
      if (showJane) {
        tiles.add(_providerTile(
          context: context,
          provider: 'Jane',
          icon: Icons.storefront,
          prefer: MenuProvider.jane,
        ));
      }
      if (showDutchie) {
        tiles.add(_providerTile(
          context: context,
          provider: 'Dutchie',
          icon: Icons.store_mall_directory,
          prefer: MenuProvider.dutchie,
        ));
      }
      if (showWeedmaps) {
        tiles.add(_providerTile(
          context: context,
          provider: 'Weedmaps',
          icon: Icons.map,
          prefer: MenuProvider.weedmaps,
        ));
      }
      if (showLeafly) {
        tiles.add(_providerTile(
          context: context,
          provider: 'Leafly',
          icon: Icons.local_florist,
          prefer: MenuProvider.leafly,
        ));
      }
    }

    // 3) Always: Google fallback
    tiles.add(_tile(
      icon: Icons.search,
      label: 'Google Search',
      onTap: () async {
        Analytics.i.logEvent('menu_provider_open', {'provider': 'google'});
        final q = _googleQuery();
        await _safeLaunch(Uri.parse('https://www.google.com/search?q=${Uri.encodeComponent(q)}'));
        _pop(context);
      },
    ));

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.black,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                height: 4, width: 44,
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const Text(
                'Check Menus',
                style: TextStyle(
                  color: _gold,
                  fontFamily: 'PlayfairDisplay',
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              ...tiles,
            ],
          ),
        ),
      ),
    );
  }

  // Provider tile wired to your deep-link helper + Google fallback
  Widget _providerTile({
    required BuildContext context,
    required String provider,
    required IconData icon,
    required MenuProvider prefer,
  }) {
    return _tile(
      icon: icon,
      label: provider,
      onTap: () async {
        Analytics.i.logEvent('menu_provider_open', {'provider': provider});
        final ok = await openFirstWorking(buildMenuLinks(
          strainName: strainName,
          storeName: storeName,
          city: _effectiveCity,
          region: _effectiveRegion,
          prefer: prefer,
        ));
        if (!ok) {
          final q = _googleQuery();
          await _safeLaunch(Uri.parse('https://www.google.com/search?q=${Uri.encodeComponent(q)}'));
        }
        _pop(context);
      },
    );
  }

  // Reusable luxe ListTile
  Widget _tile({required IconData icon, required String label, required VoidCallback onTap}) {
    return ListTile(
      leading: Icon(icon, color: Colors.white),
      title: Text(label, style: const TextStyle(color: Colors.white, fontFamily: 'PlayfairDisplay')),
      trailing: const Icon(Icons.chevron_right, color: _gold, size: 18),
      onTap: onTap,
      dense: false,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      visualDensity: VisualDensity.compact,
    );
  }

  // ────────────────────────────────────────────────────────────────────────────
  // Helpers

  // Safe launcher (no throw)
  Future<bool> _safeLaunch(Uri uri) async {
    try {
      if (await canLaunchUrl(uri)) {
        return await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}
    return false;
  }

  // Normalize plain domains to https://
  String _withHttpScheme(String url) {
    final t = url.trim();
    final hasScheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+\-.]*://').hasMatch(t);
    return hasScheme ? t : 'https://$t';
  }

  // Identify provider for analytics
  MenuProvider _detectProvider(String url) {
    final u = url.toLowerCase();
    if (u.contains('dutchie.com')) return MenuProvider.dutchie;
    if (u.contains('iheartjane') || u.contains('jane.app')) return MenuProvider.jane;
    if (u.contains('leafly.com')) return MenuProvider.leafly;
    if (u.contains('weedmaps.com')) return MenuProvider.weedmaps;
    return MenuProvider.unknown;
  }

  // Parse "City, ST" from a single-line address
  ({String? city, String? region}) _parseCityState(String addr) {
    final m = RegExp(r',\s*([A-Za-z.\s]+),\s*([A-Z]{2})\b').firstMatch(addr);
    if (m != null) {
      final city = m.group(1)?.trim();
      final region = m.group(2)?.trim();
      return (city: city?.isEmpty == true ? null : city, region: region);
    }
    return (city: null, region: null);
  }

  // Build a sharp Google query
  String _googleQuery() {
    final parsed = _parseCityState(storeAddress ?? '');
    final effectiveCity = _effectiveCity ?? parsed.city;
    final effectiveRegion = _effectiveRegion ?? parsed.region;

    return [
      if ((storeName ?? '').trim().isNotEmpty) storeName!.trim(),
      if ((effectiveCity ?? '').trim().isNotEmpty) effectiveCity!.trim(),
      if ((effectiveRegion ?? '').trim().isNotEmpty) effectiveRegion!.trim(),
      strainName.trim(),
      'menu'
    ].join(' ');
  }

  // Prefer explicit city/region props; else null (caller may supply address)
  String? get _effectiveCity => (city ?? '').trim().isNotEmpty ? city!.trim() : null;
  String? get _effectiveRegion => (region ?? '').trim().isNotEmpty ? region!.trim() : null;

  void _pop(BuildContext context) {
    if (Navigator.canPop(context)) Navigator.pop(context);
  }
}
