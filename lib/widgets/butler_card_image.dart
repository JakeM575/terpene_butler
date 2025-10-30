import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../services/storage_urls.dart';

class ButlerCardImage extends StatelessWidget {
  final String path; // e.g. 'cards/linalool_front.jpg'
  final int version; // from Firestore
  final String cacheId; // e.g. '${card.id}-front'
  final double radius;
  final BoxFit fit;
  final double? width;
  final double? height;

  const ButlerCardImage({
    super.key,
    required this.path,
    required this.version,
    required this.cacheId,
    this.radius = 20,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: StorageUrls.resolve(path, version),
      builder: (c, snap) {
        if (!snap.hasData) return _placeholder();
        final url = snap.data!;
        return ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: CachedNetworkImage(
            imageUrl: url,
            cacheKey: '$cacheId-$version',
            width: width,
            height: height,
            fit: fit,
            placeholder: (c, _) => _placeholder(),
            errorWidget: (c, _, __) => _error(),
          ),
        );
      },
    );
  }

  Widget _placeholder() => Container(
        width: width,
        height: height,
        color: const Color(0xFF0B0B0B),
        alignment: Alignment.center,
        child: const SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );

  Widget _error() => Container(
        width: width,
        height: height,
        color: const Color(0xFF0B0B0B),
        alignment: Alignment.center,
        child: const Text('⟳',
            style: TextStyle(color: Color(0xFFC5A253), fontSize: 18)),
      );
}
