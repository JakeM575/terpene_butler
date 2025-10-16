import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:terpene_butler/firebase_options.dart';

/// ONE-TIME MIGRATION:
/// Copies docs from legacy `card_catalog` → durable `cards`.
/// - Reads legacy shape:
///     art.front_url/back_url (tokened download URLs)
///     meta.name, meta.rarity
///     enabled (bool), drop_status (string), edition ("No. 001/500")
/// - Writes durable shape into `cards/{id}`:
///     name, rarity, enabled, drop_status, totalSupply
///     frontPath/backPath (storage paths like 'cards/linalool_front.jpg')
///     version (int, default 1)
///
/// Run: dart run tool/migrate_card_catalog.dart
///
/// Prereqs:
/// - lib/firebase_options.dart must exist (FlutterFire configured)
/// - Storage files must be named like cards/<key>_front.<ext> and cards/<key>_back.<ext>
///   (If not, this script still tries to derive the path from the legacy URL.)
Future<void> main() async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  final fs = FirebaseFirestore.instance;

  final legacyCol = fs.collection('card_catalog');
  final durableCol = fs.collection('cards');

  final snap = await legacyCol.get();
  stdout.writeln('Found ${snap.docs.length} legacy docs in card_catalog');

  int written = 0, skipped = 0;

  for (final d in snap.docs) {
    final id = d.id; // keep same id if you like: e.g., "rare_linalool"
    final m = d.data();

    // ----- Extract legacy fields -----
    final meta = (m['meta'] ?? {}) as Map<String, dynamic>;
    final name = (meta['name'] ?? id).toString();
    final rarity = (meta['rarity'] ?? 'regular').toString();

    final enabled = m['enabled'] == true;
    final dropStatus = (m['drop_status'] ?? 'teaser').toString();

    final art = (m['art'] ?? {}) as Map<String, dynamic>;
    final legacyFrontUrl = (art['front_url'] ?? '').toString();
    final legacyBackUrl  = (art['back_url']  ?? '').toString();

    final edition = (m['edition'] ?? '').toString(); // e.g., "No. 001/500"
    final int? totalSupply = _parseEditionTotal(edition);

    // ----- Convert URL → storage path (cards/<file>) -----
    final frontPath = _pathFromLegacyUrl(legacyFrontUrl);
    final backPath  = _pathFromLegacyUrl(legacyBackUrl);

    if (frontPath.isEmpty || backPath.isEmpty) {
      stdout.writeln('SKIP $id: could not derive front/back paths from legacy URLs');
      skipped++;
      continue;
    }

    // Optional: sanitize rarity (lowercase)
    final rarityNorm = rarity.toLowerCase().trim();

    // Default cache-buster version
    final version = 1;

    // ----- Write to new durable collection -----
    final data = <String, Object?>{
      'name'        : name,
      'rarity'      : rarityNorm,
      'enabled'     : enabled,
      'drop_status' : dropStatus,
      if (totalSupply != null) 'totalSupply': totalSupply,
      'frontPath'   : frontPath,  // e.g., cards/linalool_front.jpg
      'backPath'    : backPath,   // e.g., cards/linalool_back.jpg
      'version'     : version,
      'updatedAt'   : FieldValue.serverTimestamp(),
    };

    await durableCol.doc(_durableId(id)).set(data, SetOptions(merge: true));
    stdout.writeln('WROTE cards/${_durableId(id)} → $frontPath / $backPath');
    written++;
  }

  stdout.writeln('Done. Wrote=$written  Skipped=$skipped');
}

/// Try to convert a Firebase Storage download URL into a gs path portion:
/// "https://firebasestorage.googleapis.com/.../o/cards%2Flinalool_front.jpg?alt=media&token=..."
///  -> "cards/linalool_front.jpg"
String _pathFromLegacyUrl(String url) {
  if (url.isEmpty) return '';
  // Split after '/o/' and strip query, then URL-decode
  final parts = url.split('/o/');
  if (parts.length < 2) return '';
  final encoded = parts[1].split('?').first;
  return Uri.decodeComponent(encoded);
}

/// Extract the "/500" part from edition strings like "No. 001/500".
int? _parseEditionTotal(String edition) {
  if (edition.isEmpty) return null;
  final slash = edition.lastIndexOf('/');
  if (slash == -1) return null;
  final after = edition.substring(slash + 1).replaceAll(RegExp(r'[^0-9]'), '');
  if (after.isEmpty) return null;
  return int.tryParse(after);
}

/// Optionally massage legacy ids into cleaner durable ids.
/// For now, drop a "butler_" prefix if present; lower-case everything.
String _durableId(String legacyId) {
  var id = legacyId.toLowerCase().trim();
  if (id.startsWith('butler_')) id = id.substring('butler_'.length);
  return id;
}
