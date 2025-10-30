import 'dart:async';
import 'package:firebase_storage/firebase_storage.dart';

class StorageUrls {
  static final _st = FirebaseStorage.instance;
  static final _memo = <String, Future<String>>{};

  static Future<String> resolve(String path, int version) {
    final key = '$path|$version';
    final ts = DateTime.now().millisecondsSinceEpoch ~/ 5000; // 5s buckets
    return _memo.putIfAbsent(key, () async {
      try {
        print('🟡 resolve→ $path v=$version');
        final raw = await _st.ref(path).getDownloadURL()
            .timeout(const Duration(seconds: 8));
        final sep = raw.contains('?') ? '&' : '?';
        final url = '$raw${sep}v=$version&ts=$ts';
        print('🟢 resolved: $url');
        return url;
      } on TimeoutException catch (e) {
        print('⛔ timeout for $path v=$version: $e');
        rethrow;
      } catch (e) {
        print('🔴 resolve FAILED for $path v=$version: $e');
        rethrow;
      }
    });
  }

  static void clearMemo() { _memo.clear(); print('🧹 StorageUrls memo cleared'); }
}
