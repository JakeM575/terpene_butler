import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:terpene_butler/firebase_options.dart';

/// ONE-TIME MIGRATION:
/// - Reads Storage: cards/<key>_front|back.(jpg|png)
/// - Updates Firestore collection 'cards' where doc id == <key>
/// - Sets frontPath/backPath and bumps version
/// - Removes legacy frontUrl/backUrl so the app never touches broken URLs
Future<void> main() async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  final fs = FirebaseFirestore.instance;
  final st = FirebaseStorage.instance;

  // Build an index from storage files
  final Map<String, Map<String, String>> byKey = {};
  final root = st.ref('cards');
  final listing = await root.listAll();
  final files = [...listing.items];
  for (final p in listing.prefixes) {
    final sub = await p.listAll();
    files.addAll(sub.items);
  }

  for (final ref in files) {
    final name = ref.name; // e.g., linalool_front.jpg
    final dot = name.lastIndexOf('.');
    final base = (dot > 0) ? name.substring(0, dot) : name; // linalool_front
    final us = base.lastIndexOf('_');
    if (us <= 0) continue;
    final key  = base.substring(0, us).toLowerCase().trim();  // linalool
    final side = base.substring(us + 1).toLowerCase().trim(); // front|back
    if (side != 'front' && side != 'back') continue;

    final map = byKey.putIfAbsent(key, () => {});
    map['${side}Path'] = 'cards/$name';
  }

  // Update Firestore docs
  final col = fs.collection('cards');
  final snap = await col.get();
  int updated = 0, skipped = 0;

  for (final d in snap.docs) {
    final idKey = d.id.toLowerCase().trim();
    final found = byKey[idKey];
    if (found == null) { skipped++; continue; }

    final data = d.data();
    final curVer = (data['version'] is int) ? (data['version'] as int) : 0;

    final update = <String, Object?>{
      if (found['frontPath'] != null) 'frontPath': found['frontPath'],
      if (found['backPath']  != null) 'backPath':  found['backPath'],
      'version': curVer + 1, // bump version to bust caches
      'updatedAt': FieldValue.serverTimestamp(),
      // Kill old URL fields so they don’t break the app
      'frontUrl': FieldValue.delete(),
      'backUrl': FieldValue.delete(),
    };

    await d.reference.set(update, SetOptions(merge: true));
    print('Updated ${d.id} -> ${update['frontPath']} / ${update['backPath']}');
    updated++;
  }

  print('Done. Updated=$updated Skipped=$skipped Files=${files.length}');
}
