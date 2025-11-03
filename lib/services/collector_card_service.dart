// lib/services/collector_card_service.dart
//
// Single-responsibility helper for:
//  1) Claiming Butler collector cards via Cloud Functions
//  2) Saving rendered collector-card PNGs to Photos (iOS) / Gallery (Android)

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:gallery_saver_plus/gallery_saver.dart' as gsp;

class CollectorCardService {
  // ——— Singleton pattern that allows `CollectorCardService()` in your UI ———
  CollectorCardService._();
  static final CollectorCardService _instance = CollectorCardService._();
  factory CollectorCardService() => _instance;

  // Tune if you deploy functions elsewhere.
  static const String _functionsRegion = 'us-west4';
  static const String _albumName = 'Terpene Butler';

  // ---------------------------------------------------------------------------
  // 1) Claim a collector card drop via Firebase Function
  // ---------------------------------------------------------------------------
  Future<bool> claim(
    BuildContext context,
    String cardId, {
    String? slug,
  }) async {
    try {
      final functions = FirebaseFunctions.instanceFor(region: _functionsRegion);
      final callable = functions.httpsCallable('claimCollectorCard');

      final resp = await callable.call(<String, dynamic>{
        'cardId': cardId,
        if (slug != null && slug.isNotEmpty) 'slug': slug,
        // Simple replay guard; your backend can optionally check this
        'requestHash': DateTime.now().millisecondsSinceEpoch.toString(),
      });

      final data = (resp.data is Map)
          ? Map<String, dynamic>.from(resp.data as Map)
          : const <String, dynamic>{};
      final status = (data['status'] as String?) ?? '';

      if (status == 'claimed') {
        _snack(context, '✨ Butler Card secured!');
        return true;
      } else {
        _snack(context, '⚠️ Claim failed: ${status.isEmpty ? 'unknown' : status}');
        return false;
      }
    } catch (e) {
      _snack(context, '⚠️ Error claiming card: $e');
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // 2) Save raw PNG bytes to Photos/Gallery
  // ---------------------------------------------------------------------------
  Future<bool> saveToPhotos(
    Uint8List png, {
    required String name,
  }) async {
    try {
      // iOS: politely request add-only Photos access first (iOS 14+)
      if (Platform.isIOS) {
        final addOnly = await Permission.photosAddOnly.status;
        if (!addOnly.isGranted) {
          final res = await Permission.photosAddOnly.request();
          if (!res.isGranted) {
            final photos = await Permission.photos.request();
            if (!photos.isGranted) return false;
          }
        }
        // Let the permission sheet settle a beat
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }

      // Write bytes to a temp file; plugin needs a file path
      final tmpDir = await getTemporaryDirectory();
      final ts = DateTime.now().millisecondsSinceEpoch;
      final safeName = name.replaceAll(RegExp(r'\s+'), '_');
      final path = '${tmpDir.path}/Butler_${safeName}_$ts.png';

      final f = File(path);
      await f.writeAsBytes(png, flush: true);

      final ok = await gsp.GallerySaver.saveImage(path, albumName: _albumName);

      // Best-effort cleanup
      try {
        await f.delete();
      } catch (_) {}

      return ok == true;
    } catch (_) {
      return false;
    }
  }

  // Convenience if you already have a PNG file on disk.
  Future<bool> saveFileToPhotos(String absolutePngPath) async {
    try {
      if (!File(absolutePngPath).existsSync()) return false;

      if (Platform.isIOS) {
        final addOnly = await Permission.photosAddOnly.status;
        if (!addOnly.isGranted) {
          final res = await Permission.photosAddOnly.request();
          if (!res.isGranted) {
            final photos = await Permission.photos.request();
            if (!photos.isGranted) return false;
          }
        }
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }

      final ok =
          await gsp.GallerySaver.saveImage(absolutePngPath, albumName: _albumName);
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------
  void _snack(BuildContext context, String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}
