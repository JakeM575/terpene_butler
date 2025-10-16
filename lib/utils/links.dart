// lib/utils/links.dart
import 'package:url_launcher/url_launcher.dart';

enum MenuProvider { jane, dutchie, weedmaps, leafly, unknown }

String _enc(String s) => Uri.encodeComponent(s);

/// Build candidate "menu" URLs when we don't have a direct store menu link.
/// - If [storeName] is provided, prefer store-scoped queries first.
/// - If [city] and [region] are provided, prefer region-scoped queries next.
/// - [prefer] lets callers bias the order toward a specific provider.
List<Uri> buildMenuLinks({
  required String strainName,
  String? storeName,
  String? city,
  String? region, // e.g. "NM", "CA"
  MenuProvider prefer = MenuProvider.unknown,
}) {
  final strain = _enc(strainName.trim());
  final store  = (storeName ?? '').trim().isNotEmpty ? _enc(storeName!.trim()) : null;
  final place  = (city ?? '').trim().isNotEmpty && (region ?? '').trim().isNotEmpty
      ? _enc('${city!.trim()}, ${region!.trim()}')
      : null;

  // Provider-specific candidate builders
  List<Uri> jane() => [
        if (store != null) Uri.parse('https://www.iheartjane.com/search?q=$strain%20$store'),
        if (place != null) Uri.parse('https://www.iheartjane.com/search?q=$strain&near=$place'),
        Uri.parse('https://www.iheartjane.com/search?q=$strain'),
      ];

  List<Uri> dutchie() => [
        if (store != null) Uri.parse('https://dutchie.com/dispensaries?search=$strain%20$store'),
        if (place != null) Uri.parse('https://dutchie.com/dispensaries?search=$strain&location=$place'),
        Uri.parse('https://dutchie.com/dispensaries?search=$strain'),
      ];

  List<Uri> weedmaps() => [
        if (store != null) Uri.parse('https://weedmaps.com/search?search_query=$strain%20$store'),
        if (place != null) Uri.parse('https://weedmaps.com/search?search_query=$strain%20$place'),
        Uri.parse('https://weedmaps.com/search?search_query=$strain'),
      ];

  List<Uri> leafly() => [
        if (store != null) Uri.parse('https://www.leafly.com/search?q=$strain%20$store'),
        if (place != null) Uri.parse('https://www.leafly.com/search?q=$strain%20$place'),
        Uri.parse('https://www.leafly.com/search?q=$strain'),
      ];

  // Order providers, honoring "prefer" first
  final providersInOrder = <MenuProvider>[
    if (prefer != MenuProvider.unknown) prefer,
    MenuProvider.jane,
    MenuProvider.dutchie,
    MenuProvider.weedmaps,
    MenuProvider.leafly,
  ];

  // Build list without duplicates
  final seen = <String>{};
  final out = <Uri>[];

  void addAll(List<Uri> uris) {
    for (final u in uris) {
      final k = u.toString();
      if (seen.add(k)) out.add(u);
    }
  }

  for (final p in providersInOrder) {
    switch (p) {
      case MenuProvider.jane:     addAll(jane());     break;
      case MenuProvider.dutchie:  addAll(dutchie());  break;
      case MenuProvider.weedmaps: addAll(weedmaps()); break;
      case MenuProvider.leafly:   addAll(leafly());   break;
      case MenuProvider.unknown: /* no-op */         break;
    }
  }

  return out;
}

/// Open the first working URL in an external browser.
Future<bool> openFirstWorking(List<Uri> candidates) async {
  for (final uri in candidates) {
    try {
      if (await canLaunchUrl(uri)) {
        final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (ok) return true;
      }
    } catch (_) {
      // ignore and continue
    }
  }
  return false;
}
