// lib/services/collector_card_service.dart
//
// CollectorCardService — hardened save/share flow.
// ✅ Fixes iOS “spinner forever” by explicitly awaiting Photos permission.
// ✅ Uses photosAddOnly on iOS 14+ with graceful fallback.
// ✅ Triple-frame settle before capture; pixelRatio fallback 3.0 → 2.0 → 1.5.
// ✅ Clear snack feedback + haptics, and Settings shortcut if permission blocked.
// ✅ Safe ImageGallerySaver usage on both iOS/Android.
// ✅ Keeps your existing claim + precache helpers.

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:image_gallery_saver/image_gallery_saver.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';

class CollectorCardService {
  // Singleton (optional convenience)
  CollectorCardService._();
  static final CollectorCardService i = CollectorCardService._();

  // Default constructor so you can still do `CollectorCardService()`
  CollectorCardService();

  // Backend + utilities
  final _functions = FirebaseFunctions.instanceFor(region: 'us-west4');
  final _uuid = const Uuid();

  // Optional analytics hook (inject from app code if you have one)
  // ignore: prefer_function_declarations_over_variables
  void Function(String event, Map<String, Object?> params)? track;

  // ────────────────────────────────────────────────────────────────────────────
  // UX helpers
  // ────────────────────────────────────────────────────────────────────────────
  void _luxSnack(BuildContext ctx, String msg, {bool error = false, String? actionLabel, VoidCallback? onAction}) {
    final gold = const Color(0xFFC5A253);
    if (!error) HapticFeedback.lightImpact(); else HapticFeedback.mediumImpact();
    ScaffoldMessenger.of(ctx).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Text(error ? '⚠️ ' : '✨ ', style: const TextStyle(fontSize: 16)),
            Expanded(
              child: Text(
                msg,
                style: TextStyle(
                  fontFamily: 'PlayfairDisplay',
                  fontWeight: FontWeight.w700,
                  color: error ? Colors.white : Colors.black,
                ),
              ),
            ),
          ],
        ),
        action: (actionLabel != null && onAction != null)
            ? SnackBarAction(
                label: actionLabel,
                textColor: error ? Colors.white : Colors.black,
                onPressed: onAction,
              )
            : null,
        duration: const Duration(seconds: 3),
        elevation: 10,
        behavior: SnackBarBehavior.floating,
        backgroundColor: error ? Colors.redAccent.shade200 : gold,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
    );
  }

  // ────────────────────────────────────────────────────────────────────────────
  // Claim a card
  // ────────────────────────────────────────────────────────────────────────────
  Future<bool> claim(BuildContext context, String cardId, {String? slug}) async {
    try {
      final resp = await _functions.httpsCallable('claimCollectorCard').call({
        'cardId': cardId,
        if (slug != null && slug.isNotEmpty) 'slug': slug,
        'requestHash': _uuid.v4(),
      });

      final data = (resp.data is Map)
          ? Map<String, dynamic>.from(resp.data as Map)
          : const <String, dynamic>{};

      final status = (data['status'] as String?) ?? '';
      final serial = (data['serial'] as num?)?.toInt();
      final display = (serial != null && serial > 0) ? '#${serial.toString().padLeft(3, '0')}' : '';

      switch (status) {
        case 'claimed':
          _luxSnack(context, display.isNotEmpty ? 'Butler Card Secured — $display' : 'Butler Card Secured');
          track?.call('catalog_claim_result', {'status': 'claimed', 'serial': serial ?? 0});
          return true;
        case 'already_claimed':
          _luxSnack(context, 'Already in your Collection.', error: true);
          track?.call('catalog_claim_result', {'status': 'already_claimed'});
          return false;
        case 'sold_out':
          _luxSnack(context, 'This drop has sold out.', error: true);
          track?.call('catalog_claim_result', {'status': 'sold_out'});
          return false;
        case 'closed':
          _luxSnack(context, 'This drop isn’t live yet.', error: true);
          track?.call('catalog_claim_result', {'status': 'closed'});
          return false;
        default:
          _luxSnack(context, 'Unable to claim (status: ${status.isEmpty ? 'unknown' : status}).', error: true);
          track?.call('catalog_claim_result', {'status': status.isEmpty ? 'unknown' : status});
          return false;
      }
    } on FirebaseFunctionsException catch (e) {
      final msg = (e.code == 'failed-precondition')
          ? (e.message ?? 'Unlock required: rate 10 strains or favorite 15.')
          : (e.message ?? 'Claim failed. Please try again.');
      _luxSnack(context, msg, error: true);
      track?.call('catalog_claim_result', {'status': 'functions_error', 'code': e.code});
      return false;
    } catch (_) {
      _luxSnack(context, 'Claim failed. Please try again.', error: true);
      track?.call('catalog_claim_result', {'status': 'unknown_error'});
      return false;
    }
  }
  // ────────────────────────────────────────────────────────────────────────────
  // Capture / Save / Share utilities
  // ────────────────────────────────────────────────────────────────────────────

  /// Triple-settle & capture a PNG of the widget wrapped in a RepaintBoundary.
  Future<Uint8List?> capturePng(GlobalKey captureKey, {double pixelRatio = 3.0}) async {
    try {
      final binding = WidgetsBinding.instance;

      // Triple settle to avoid race conditions on slower devices.
      await binding.endOfFrame;
      await Future<void>.delayed(const Duration(milliseconds: 16));
      await binding.endOfFrame;
      await Future<void>.delayed(const Duration(milliseconds: 16));
      await binding.endOfFrame;
      await Future<void>.delayed(const Duration(milliseconds: 120));

      final boundary = captureKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return null;

      Future<Uint8List> grab(double pr) async {
        final ui.Image img = await boundary.toImage(pixelRatio: pr);
        final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
        try { img.dispose(); } catch (_) {}
        if (byteData == null) throw Exception('toByteData returned null');
        return byteData.buffer.asUint8List();
      }

      try {
        return await grab(pixelRatio);
      } catch (_) {
        // Memory/driver fallback path
        try { return await grab(2.0); } catch (_) {}
        return await grab(1.5);
      }
    } catch (_) {
      return null;
    }
  }

  /// Save raw PNG bytes to Photos (iOS) / Gallery (Android) with explicit permission flow.
  Future<bool> saveToPhotos(Uint8List png, {required String name}) async {
    PermissionStatus status;

    if (Platform.isIOS) {
      // Safer on iOS 14+: request add-only first, fallback to full if needed.
      status = await Permission.photosAddOnly.request();
      if (status.isDenied || status.isRestricted) {
        status = await Permission.photos.request();
      }
    } else {
      // Android 10+ uses scoped storage; storage permission may still be required on older devices.
      status = await Permission.storage.request();
    }

    if (!status.isGranted && !status.isLimited) {
      if (status.isPermanentlyDenied) {
        // Offer Settings shortcut
        await openAppSettings();
      }
      return false;
    }

    // Give iOS a moment to dismiss the system sheet before writing.
    await Future.delayed(const Duration(milliseconds: 250));

    try {
      final res = await ImageGallerySaver.saveImage(
        png,
        name: name,
        isReturnImagePathOfIOS: true,
        quality: 100,
      );

      final ok = res is Map &&
          (res['isSuccess'] == true ||
           res['filePath'] != null ||
           res['filePathList'] != null);

      return ok;
    } catch (e) {
      debugPrint('❌ saveToPhotos error: $e');
      return false;
    }
  }

  /// Share PNG bytes via the platform share sheet.
  Future<void> sharePng(Uint8List png, {required String filename, String? text}) async {
    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/$filename';
    final f = File(path);
    await f.writeAsBytes(png, flush: true);

    await Share.shareXFiles(
      [XFile(path, mimeType: 'image/png', name: filename)],
      text: text,
    );
  }

  /// Capture → Save flow with snacks + analytics.
  Future<void> captureAndSave({
    required BuildContext context,
    required GlobalKey captureKey,
    required String namePrefix,
  }) async {
    final png = await capturePng(captureKey);
    if (png == null) {
      _luxSnack(context, 'Could not capture card.', error: true);
      track?.call('card_view_save', {'result': 'capture_failed'});
      return;
    }

    final ts = DateTime.now().millisecondsSinceEpoch;
    final ok = await saveToPhotos(png, name: 'Butler_${namePrefix}_$ts');

    if (ok) {
      _luxSnack(context, 'Saved to Photos.');
      track?.call('card_view_save', {'result': 'success'});
    } else {
      _luxSnack(
        context,
        'Save failed. Check Photos permission.',
        error: true,
        actionLabel: Platform.isIOS ? 'Settings' : null,
        onAction: Platform.isIOS ? () { openAppSettings(); } : null,
      );
      track?.call('card_view_save', {'result': 'failed'});
    }
  }

  /// Capture → Share flow with snacks + analytics.
  Future<void> captureAndShare({
    required BuildContext context,
    required GlobalKey captureKey,
    required String filename,
    String? text,
  }) async {
    final png = await capturePng(captureKey);
    if (png == null) {
      _luxSnack(context, 'Could not capture card.', error: true);
      track?.call('card_view_share', {'result': 'capture_failed'});
      return;
    }
    await sharePng(png, filename: filename, text: text);
    _luxSnack(context, 'Share sheet opened.');
    track?.call('card_view_share', {'result': 'success'});
  }

  // ────────────────────────────────────────────────────────────────────────────
  // Storage helpers
  // ────────────────────────────────────────────────────────────────────────────

  /// Resolves a signed HTTPS URL and appends ?v=<artVersion> for cache bust.
  Future<String> resolveSignedUrl(String path, int version) async {
    final ref = FirebaseStorage.instance.ref(path);
    final raw = await ref.getDownloadURL(); // contains token
    final sep = raw.contains('?') ? '&' : '?';
    return '$raw${sep}v=$version';
  }

  Future<void> precacheUrls(BuildContext context, List<String?> urls) async {
    for (final u in urls) {
      if (u == null || u.isEmpty) continue;
      try {
        await precacheImage(CachedNetworkImageProvider(u), context);
      } catch (_) {/* best-effort */}
    }
  }
}
