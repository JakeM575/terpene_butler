// lib/utils/share_helpers.dart
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:firebase_storage/firebase_storage.dart';

/// Resolve a budshot URL/gs path into an ImageProvider and (best-effort) precache it.
/// Returns null if nothing resolvable.
Future<ImageProvider?> budshotProviderFor({
  required BuildContext context,
  required String strainName,
  String? budshotUrlOrGs,
  String Function(String)? slugify,
}) async {
  String? url = budshotUrlOrGs?.trim();
  debugPrint('🧩[budshot] in: $url  name="$strainName"');

  // Normalize http → https
  if (url != null && url.startsWith('http://')) {
    url = url.replaceFirst('http://', 'https://');
  }

  // gs:// → https
  if (url != null && url.startsWith('gs://')) {
    try {
      url = await FirebaseStorage.instance
          .refFromURL(url)
          .getDownloadURL()
          .timeout(const Duration(seconds: 5));
      debugPrint('🧩[budshot] gs→https: $url');
    } catch (e) {
      debugPrint('⚠️[budshot] gs getDownloadURL failed: $e');
      url = null; // fall through to slug path
    }
  }

  // If still nothing, try canonical slug path
  if ((url == null || url.isEmpty) && slugify != null) {
    final slug = slugify(strainName);
    final gs = 'gs://terpene-butler.firebasestorage.app/strains/budshots/$slug.png';
    try {
      url = await FirebaseStorage.instance
          .refFromURL(gs)
          .getDownloadURL()
          .timeout(const Duration(seconds: 5));
      debugPrint('🧩[budshot] slug gs→https: $url');
    } catch (e) {
      debugPrint('⚠️[budshot] slug getDownloadURL failed: $e');
    }
  }

  if (url == null || !url.startsWith('http')) {
    debugPrint('🚫[budshot] no resolvable URL');
    return null;
  }

  final provider = CachedNetworkImageProvider(url);

  // Precaching is best-effort and only if the context is still mounted.
  try {
    if (context is Element && (context as Element).mounted) {
      await precacheImage(provider, context);
      debugPrint('✅[budshot] precached');
    } else {
      debugPrint('ℹ️[budshot] skip precache (context not mounted)');
    }
  } catch (e) {
    debugPrint('⚠️[budshot] precache error: $e');
  }

  return provider;
}
