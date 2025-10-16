import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:terpene_butler/firebase_options.dart';

Future<void> main() async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  final fs = FirebaseFirestore.instance;

  final legacy = fs.collection('card_catalog');
  final durable = fs.collection('cards');

  final snap = await legacy.get();
  stdout.writeln('🔎 Found ${snap.docs.length} docs in card_catalog\n');

  int wrote = 0, skipped = 0;

  for (final d in snap.docs) {
    final idLegacy = d.id;
    final m = d.data();

    final meta = (m['meta'] ?? {}) as Map<String, dynamic>;
    final art = (m['art'] ?? {}) as Map<String, dynamic>;

    final name = (meta['name'] ?? idLegacy).toString();
    final rarity = (meta['rarity'] ?? 'regular').toString();
    final enabled = m['enabled'] == true;
    final dropStatus = (m['drop_status'] ?? 'teaser').toString();
    final edition = (m['edition'] ?? '').toString();

    final legacyFrontUrl = (art['front_url'] ?? '').toString();
    final legacyBackUrl = (art['back_url'] ?? '').toString();

    final frontPath = _pathFromLegacyUrl(legacyFrontUrl);
    final backPath = _pathFromLegacyUrl(legacyBackUrl);

    final totalSupply = _parseEditionTotal(edition);
    final idNew = _normalizeId(idLegacy);

    stdout.writeln('— legacy id=$idLegacy → new id=$idNew');
    stdout.writeln(
        '  name="$name" rarity="$rarity" enabled=$enabled drop="$dropStatus" edition="$edition"');
    stdout.writeln(
        '  frontUrl=${legacyFrontUrl.isEmpty ? "(empty)" : legacyFrontUrl}');
    stdout.writeln(
        '  backUrl =${legacyBackUrl.isEmpty ? "(empty)" : legacyBackUrl}');
    stdout.writeln('  → frontPath="$frontPath" backPath="$backPath"\n');

    // Hard guardrails so nothing half-baked lands in `cards`
    if (frontPath.isEmpty || backPath.isEmpty) {
      stdout.writeln(
          '❌ SKIP $idLegacy: missing front/back path (URL could not be parsed).');
      skipped++;
      continue;
    }

    final data = <String, Object?>{
      'name': name,
      'rarity': rarity.toLowerCase().trim(),
      'enabled': enabled,
      'drop_status': dropStatus,
      if (totalSupply != null) 'totalSupply': totalSupply,
      'frontPath': frontPath,
      'backPath': backPath,
      'version': 1,
      'updatedAt': FieldValue.serverTimestamp(),
    };

    await durable.doc(idNew).set(data, SetOptions(merge: true));
    wrote++;
    stdout.writeln('✅ WROTE cards/$idNew\n');
  }

  stdout.writeln('Done. wrote=$wrote  skipped=$skipped');
}

String _pathFromLegacyUrl(String url) {
  if (url.isEmpty) return '';
  final parts = url.split('/o/');
  if (parts.length < 2) return '';
  final encoded = parts[1].split('?').first; // e.g., cards%2Flinalool_front.jpg
  return Uri.decodeComponent(encoded); // → cards/linalool_front.jpg
}

int? _parseEditionTotal(String edition) {
  if (edition.isEmpty) return null;
  final slash = edition.lastIndexOf('/');
  if (slash < 0) return null;
  final after = edition.substring(slash + 1).replaceAll(RegExp(r'[^0-9]'), '');
  return int.tryParse(after);
}

String _normalizeId(String legacyId) {
  var s = legacyId.toLowerCase().trim();
  if (s.startsWith('butler_')) s = s.substring('butler_'.length);
  return s;
}
