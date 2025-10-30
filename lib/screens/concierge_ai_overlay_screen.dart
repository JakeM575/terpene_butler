// lib/screens/concierge_ai_overlay_screen.dart
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/analytics.dart';
import '../services/concierge_service.dart'; // ⬅️ use the pinned service

// Share stack
import 'package:terpene_butler/services/share_card_service.dart';
import 'package:terpene_butler/widgets/share_card.dart';
import '../utils/share_helpers.dart';
import 'package:terpene_butler/models/strain_data.dart';

class ConciergeAiOverlayScreen extends StatefulWidget {
  final String effect; // e.g., "Hungry", "Euphoric"
  final List<Map<String, dynamic>>? favorites;
  final List<Map<String, dynamic>>? recent;
  final List<String>? topTerpenes;

  const ConciergeAiOverlayScreen({
    super.key,
    required this.effect,
    this.favorites,
    this.recent,
    this.topTerpenes,
  });

  @override
  State<ConciergeAiOverlayScreen> createState() =>
      _ConciergeAiOverlayScreenState();
}

class _ConciergeAiOverlayScreenState extends State<ConciergeAiOverlayScreen>
    with WidgetsBindingObserver {
  // ---------- services ----------
  final FlutterTts _tts = FlutterTts();
  final AudioPlayer _player = AudioPlayer();

  // ---------- state ----------
  bool _loading = true;
  bool _speaking = false;
  bool _saving = false;
  bool _busy = false;
  bool _ttsReady = false; // lazy TTS gate

  String? _speechText; // what we show and speak
  String? _transcript; // persisted text
  String? _error;

  Timer? _speakTimeout;

  // ---------- timing & config ----------
  static const Duration _speakMaxWait = Duration(seconds: 9);
  static const Duration _chimeMinGap = Duration(milliseconds: 700);
  static const String _chimeAsset = 'audio/chime.mp3';

  // normalized effect for this screen
  late String _effect;

  // Track the top recommendation so we can offer "Prepare Tasting Card"
  String? _topRecoName;
  Map<String, dynamic>? _topReco;

  // ---------- Butler personality / memory ----------
  final List<String> _introWithFlavor = const [
    'Good {tod}. As you favor {flavors} notes and seek {effect}, the Butler recommends.',
    'Good {tod}. Given your taste for {flavors} and a {effect} experience, may I suggest.',
    'Good {tod}. To complement {flavors} nuances with {effect}, I would be delighted to propose.',
  ];

  final List<String> _introNoFlavor = const [
    'Good {tod}. Based on feeling {effect}, your Butler recommends.',
    'Good {tod}. For an evening of {effect}, I would be delighted to suggest.',
    'Good {tod}. Given your preference for feeling {effect}, may I recommend.',
    'Good {tod}. To complement a {effect} experience, the Butler proposes.',
    'Good {tod}. Your refined palate seeking {effect} may enjoy.',
  ];

  // User memory caches
  List<String> _favStrainNames = [];
  Map<String, double> _ratings = {}; // sid -> 0..5
  Set<String> _lowRatedSids = {};
  List<String> _recentNotes = [];
  List<String> _flavorPrefs = [];

  // ---------- lifecycle ----------
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // Normalize effect & analytics (non-blocking)
    _effect = _titleCase(widget.effect.trim());
    try {
      Analytics.i.conciergeOpen(_effect);
    } catch (_) {}

    // Show UI immediately; do work in background
    _startFlow();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _speakTimeout?.cancel();
    _player.dispose();
    _tts.stop();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _cancelSpeakTimeout();
      _tts.stop();
      _player.stop();
    }
  }

  // ---------- style/voice/text helpers ----------
  String _timeOfDayToken() {
    final h = DateTime.now().hour;
    if (h >= 5 && h < 12) return 'morning';
    if (h >= 12 && h < 17) return 'afternoon';
    if (h >= 17 && h < 23) return 'evening';
    return 'late night';
  }

  String _titleCase(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1).toLowerCase();

  String _butlerTitleCase(String s) {
    if (s.isEmpty) return s;
    final small = {'and', 'or', 'for', 'the', 'of', 'a', 'to', 'in', 'on'};
    final parts = s.trim().split(RegExp(r'\s+'));
    return parts.asMap().entries.map((e) {
      final i = e.key;
      final w = e.value.toLowerCase();
      if (i > 0 && small.contains(w)) return w;
      return w[0].toUpperCase() + w.substring(1);
    }).join(' ');
  }

  String _normalizeWhitespace(String s) => s
      .replaceAll('\u00A0', ' ')
      .replaceAll(RegExp(r'[ \t]+'), ' ')
      .replaceAll(RegExp(r'\s+\n'), '\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();

  String _ensureSentencePeriod(String s) {
    if (s.isEmpty) return s;
    final t = s.trimRight();
    if (RegExp(r'[.!?…]$').hasMatch(t)) return t;
    if (t.endsWith(':')) return '${t.substring(0, t.length - 1)}.';
    return '$t.';
  }

  List<String> _splitSentences(String text) {
    final t = _normalizeWhitespace(text);
    final chunks = t.split(RegExp(r'(?<=[.!?])\s+'));
    return chunks.where((c) => c.trim().isNotEmpty).toList();
  }

  // ---------- composition helpers ----------
  Future<String> _buildIntro(String effect, List<String> flavors) async {
    final prefs = await SharedPreferences.getInstance();
    final last = prefs.getInt('butler_intro_ix') ?? -1;
    final next = (last + 1) % 7;
    await prefs.setInt('butler_intro_ix', next);

    final tod = _timeOfDayToken();
    final effectTc = _titleCase(effect);
    final hasFlavor = flavors.isNotEmpty;
    final flavorText = _flavorSummary(flavors);
    final templates = hasFlavor ? _introWithFlavor : _introNoFlavor;
    final ix = next % templates.length;

    return _ensureSentencePeriod(
      templates[ix]
          .replaceAll('{tod}', tod)
          .replaceAll('{effect}', effectTc)
          .replaceAll('{flavors}', flavorText),
    );
  }

  String _flavorSummary(List<String> flavors) {
    final f = flavors.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (f.isEmpty) return '';
    if (f.length == 1) return f.first.toLowerCase();
    if (f.length == 2) return '${f[0].toLowerCase()} & ${f[1].toLowerCase()}';
    final head = f.take(f.length - 1).map((s) => s.toLowerCase()).join(', ');
    return '$head, and ${f.last.toLowerCase()}';
  }

  String _selectSpeechText(Map<String, dynamic> rec) {
    final recos = (rec['recommendations'] as List?)
        ?.whereType<dynamic>()
        .map((e) => e is Map ? (e['name'] ?? '').toString() : e.toString())
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (recos != null && recos.isNotEmpty) return recos.join(', ');

    final candidates = [
      rec['speechText'],
      rec['speech'],
      rec['tts'],
      rec['transcript'],
      rec['content'],
      rec['message'],
      rec['text'],
    ];

    return candidates
        .whereType<String>()
        .map((s) => s.trim())
        .firstWhere((s) => s.isNotEmpty, orElse: () => '');
  }

  String _cleanBody(String s) {
    var t = s.trim();
    t = t.replaceFirst(
        RegExp(r'^Based on feeling\s+.+?,\s*your Butler recommends[:.]?\s*',
            caseSensitive: false),
        '');
    t = t.replaceFirst(
        RegExp(r'^Your Butler Recommends[:.]?\s*', caseSensitive: false), '');
    t = t.replaceFirst(RegExp(r'^[\s:\-–—]+'), '').trim();
    return t;
  }

  String _sanitizeForTts(String s) {
    var t = s;
    t = t.replaceAll('•', '');
    t = t.replaceAll('—', ', ');
    t = t.replaceAll('–', ', ');
    t = t.replaceAll(':', '. ');
    t = t.replaceAll(RegExp(r'\n{2,}'), '. ');
    t = t.replaceAll('\n', ' ');
    t = t.replaceAll(RegExp(r'\s+'), ' ').trim();
    t = t.replaceAll(RegExp(r'\.\s*\.'), '.');
    return t;
  }

  // ---- canonical names & diversity controls ----
  String _canonicalName(String n) {
    var s = n.toLowerCase().trim();
    s = s.replaceAll(RegExp(r'\(.*?\)|\[.*?\]'), ' ');
    s = s.replaceAll(RegExp(r'[–—\-•]+'), ' ');
    s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    const alias = {
      'og kush': ['ogk', 'og-kush'],
      'girl scout cookies': ['gsc'],
      'gorilla glue': ['gg4', 'gorilla glue #4'],
    };
    for (final e in alias.entries) {
      if (s == e.key) return s;
      if (e.value.any((a) => s == a)) return e.key;
    }
    return s;
  }

  String _butlerNoteFor(String name) {
    final n = _canonicalName(name);
    const notes = {
      'jack herer': 'bright citrus; clear-headed focus',
      'girl scout cookies': 'sweet dough + earth; calm euphoria',
      'wedding cake': 'vanilla frosting; relaxing body ease',
      'blue dream': 'berry haze; balanced uplift',
      'og kush': 'pine + fuel; steady unwind',
      'granddaddy purple': 'grape + floral; deeply relaxing',
      'sour diesel': 'lemon-diesel; energetic clarity',
      'gelato': 'dessert sweet; smooth, content mood',
      'super lemon haze': 'zesty lemon; lively focus',
      'white widow': 'peppery pine; social clarity',
      'durban poison': 'anise + citrus; crisp daytime focus',
      'gg4': 'earth + fuel; heavy, gluey melt',
      'runtz': 'fruit candy; silky, happy ease',
      'ice cream cake': 'vanilla cream; plush, dreamy ease',
      'zkittlez': 'tropical candy; soft, happy mood',
    };
    if (notes.containsKey(n)) return notes[n]!;
    if (n.contains('haze')) return 'citrus haze; uplifted focus';
    if (n.contains('kush')) return 'pine + spice; grounding calm';
    if (n.contains('cookies')) return 'sweet dough; mellow euphoria';
    if (n.contains('cake')) return 'vanilla sweet; soothing ease';
    if (n.contains('diesel')) return 'fuel + lemon; alert energy';
    if (n.contains('purple') || n.contains('grape')) {
      return 'grape-tinged; evening unwind';
    }
    return 'balanced profile; well-mannered finish';
  }

  String _butlerNoteForReco(Map m) {
    final name = (m['name'] ?? '').toString();
    final terps =
        (m['terpenes'] as List?)?.map((e) => e.toString().toLowerCase()).toList() ??
            const <String>[];
    final flavor = (m['flavor'] ?? '').toString().toLowerCase();
    if (flavor.contains('citrus')) return 'zesty citrus; lively clarity';
    if (flavor.contains('berry')) return 'ripe berry; smooth uplift';
    if (flavor.contains('earth')) return 'earth + spice; grounded ease';
    if (terps.any((t) => t.contains('limonene'))) return 'citrus-forward; bright focus';
    if (terps.any((t) => t.contains('myrcene'))) return 'herbal calm; evening-friendly';
    return _butlerNoteFor(name);
  }

  String _formatRecoBulletsFromMaps(List<Map> recos) => recos
      .where((m) => (m['name'] ?? '').toString().trim().isNotEmpty)
      .take(2)
      .map((m) {
        final name = (m['name'] ?? '').toString();
        return '• ${_butlerTitleCase(name)} — ${_butlerNoteForReco(m)}.';
      }).join('\n');

  String _composeButlerMessage({
    required String intro,
    required String bodyRaw,
    String? bulletList,
    String? contextLine,
  }) {
    final introClean = _ensureSentencePeriod(_normalizeWhitespace(intro));
    final ctx = (contextLine != null && contextLine.trim().isNotEmpty)
        ? '\n\n${_ensureSentencePeriod(contextLine)}'
        : '';
    final bodyClean = _ensureSentencePeriod(_normalizeWhitespace(_cleanBody(bodyRaw)));
    final core = (bulletList != null && bulletList.trim().isNotEmpty) ? bulletList : bodyClean;
    final closer = (bulletList != null && bulletList.trim().isNotEmpty)
        ? '\n\nShall I prepare a tasting card for one of these?'
        : '';
    final out = _normalizeWhitespace('$introClean$ctx\n\n$core$closer');
    return out.length > 1200 ? '${out.substring(0, 1180)}…' : out;
  }

  // ---------- memory helpers ----------
  Future<Map<String, DateTime>> _loadRecentRecoTimes() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('concierge_recent_recos');
    if (raw == null || raw.isEmpty) return {};
    try {
      final m = Map<String, dynamic>.from(jsonDecode(raw));
      return m.map((k, v) => MapEntry(
          k,
          DateTime.tryParse(v.toString()) ??
              DateTime.fromMillisecondsSinceEpoch(0)));
    } catch (_) {
      return {};
    }
  }

  Future<void> _saveRecentRecoTimes(Iterable<String> names) async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now().toIso8601String();
    final existing = await _loadRecentRecoTimes();
    for (final n in names) {
      existing[_cooldownKey(n)] = DateTime.parse(now);
    }
    final entries = existing.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final pruned = Map.fromEntries(entries.take(30));
    await prefs.setString('concierge_recent_recos',
        jsonEncode(pruned.map((k, v) => MapEntry(k, v.toIso8601String()))));
  }

  Future<void> _loadMemory() async {
    if ((widget.favorites ?? []).isNotEmpty) {
      _favStrainNames = widget.favorites!
          .map((m) => (m['name'] ?? '').toString())
          .where((s) => s.isNotEmpty)
          .toList();
    }
    if ((widget.topTerpenes ?? []).isNotEmpty) {
      _flavorPrefs = widget.topTerpenes!;
    }

    final prefs = await SharedPreferences.getInstance();

    if (_favStrainNames.isEmpty) {
      final favRaw = prefs.getString('favorites');
      if (favRaw?.isNotEmpty == true) {
        try {
          final list = (jsonDecode(favRaw!) as List)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          _favStrainNames = list
              .map((m) => (m['name'] ?? '').toString())
              .where((s) => s.isNotEmpty)
              .toList();
        } catch (_) {}
      }
    }

    final ratingRaw = prefs.getString('strain_ratings');
    _ratings = {};
    _lowRatedSids = {};
    if (ratingRaw?.isNotEmpty == true) {
      try {
        final map = Map<String, dynamic>.from(jsonDecode(ratingRaw!) as Map);
        map.forEach((sid, v) {
          final num? n = v is num ? v : num.tryParse(v.toString());
          if (n != null) {
            final r = n.toDouble();
            _ratings[sid] = r;
            if (r < 3.0) _lowRatedSids.add(sid);
          }
        });
      } catch (_) {}
    }

    final notesRaw = prefs.getString('concierge_suggestions');
    _recentNotes = [];
    if (notesRaw?.isNotEmpty == true) {
      try {
        final list = (jsonDecode(notesRaw!) as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _recentNotes = list
            .map((m) => (m['transcript'] ?? '').toString())
            .where((s) => s.isNotEmpty)
            .take(2)
            .toList();
      } catch (_) {}
    }

    if (_flavorPrefs.isEmpty) {
      _flavorPrefs = prefs.getStringList('selected_flavors') ?? [];
    }
  }

  String _buildContextLine() {
    final parts = <String>[];
    if (_lowRatedSids.isNotEmpty) {
      parts.add('I will avoid strains similar to those you rated low.');
    }
    return parts.isEmpty ? '' : parts.join(' ');
  }
  
  // Key used for recent-reco cooldown tracking
  String _cooldownKey(String name) => _canonicalName(name);
  
  // ── Relevance / diversification helpers (paste inside the State class) ─────────────────

  double _cooldownPenalty(String name, Map<String, DateTime> seen) {
    final key = _canonicalName(name);
    final last = seen[key];
    if (last == null) return 1.0;
    final days = DateTime.now().difference(last).inDays;
    if (days <= 2) return 0.0;   // suppress very recent
    if (days <= 5) return 0.35;  // heavy down-weight
    if (days <= 9) return 0.60;  // moderate down-weight
    return 0.85;                  // light down-weight
  }

  double _nameSimilarity(String a, String b) {
    String canon(String s) {
      s = s.toLowerCase().trim();
      s = s.replaceAll(RegExp(r'\(.*?\)|\[.*?\]'), ' ');
      s = s.replaceAll(RegExp(r'[^\w]+'), ' ');
      s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
      return s;
    }

    final A = canon(a), B = canon(b);
    if (A.isEmpty && B.isEmpty) return 1.0;
    if (A == B) return 1.0;
    if (A.length < 3 || B.length < 3) {
      if (A == B) return 1.0;
      if (A.startsWith(B) || B.startsWith(A)) return 0.8;
      return 0.0;
    }

    Set<String> shingles(String s) {
      final set = <String>{};
      for (int i = 0; i <= s.length - 3; i++) {
        set.add(s.substring(i, i + 3));
      }
      return set;
    }

    final sA = shingles(A), sB = shingles(B);
    if (sA.isEmpty && sB.isEmpty) return 1.0;
    final inter = sA.intersection(sB).length.toDouble();
    final uni = sA.union(sB).length.toDouble();
    return (uni == 0) ? 0.0 : inter / uni;
  }

  List<T> _mmrSelect<T>({
    required List<T> items,
    required double Function(T) relevance,
    required String Function(T) nameOf,
    int k = 6,
    double lambda = 0.6,
  }) {
    final selected = <T>[];
    final pool = List<T>.from(items);

    while (selected.length < k && pool.isNotEmpty) {
      T? best;
      double bestScore = double.negativeInfinity;

      for (final cand in pool) {
        final rel = relevance(cand);

        double maxSim = 0.0;
        for (final s in selected) {
          final sim = _nameSimilarity(nameOf(cand), nameOf(s));
          if (sim > maxSim) maxSim = sim;
        }

        final mmr = lambda * rel - (1 - lambda) * maxSim;
        if (mmr > bestScore) {
          best = cand;
          bestScore = mmr;
        }
      }

      if (best == null) break;
      selected.add(best);
      pool.remove(best);
    }

    return selected;
  }

  List<T> _softDailyShuffle<T>(List<T> xs, {int head = 3}) {
    if (xs.length <= 1 || head <= 0) return xs;
    head = head.clamp(1, xs.length) as int; // or .toInt()
    final seed = DateTime.now().toIso8601String().substring(0, 10).hashCode;
    final rng = Random(seed);
    final prefix = List<T>.from(xs.take(head))..shuffle(rng);
    return [...prefix, ...xs.skip(head)];
  }

  // ---------- main flow ----------
  Future<void> _startFlow() async {
    if (_busy) return;
    _busy = true;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      // Guard: effect must be present
      if (_effect.trim().isEmpty) {
        setState(() {
          _loading = false;
          _error = 'Pick an effect to start.';
        });
        return;
      }

      // Load memory but don’t block longer than 5s
      try {
        await _loadMemory().timeout(const Duration(seconds: 5));
      } on TimeoutException {}

      // Concierge fetch (via service, 40s timeout + retry)
      Map<String, dynamic> rec =
          await ConciergeService.instance.suggest(
        effect: _effect,
        flavors: _flavorPrefs, // maps to 'flavors' in CF
        favNames: _favStrainNames.take(3).toList(),
        avoidSids: _lowRatedSids.toList(),
        limit: 6,
        // timeout: default (40s) inside service
      );

      // ---- Handle results / errors gracefully ----
      final ok = rec['ok'] == true;
      final List recosDyn =
          (rec['recommendations'] is List) ? rec['recommendations'] as List : const [];

      if (!ok) {
        final code = (rec['code'] ?? rec['effectKey'] ?? 'error').toString();
        final msg = (rec['message'] ?? 'There was a problem fetching your Butler recommendation.').toString();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Concierge error: $code')),
          );
        }
        // keep a friendly display string in the transcript
        rec = {
          'recommendations': const [],
          'speechText': msg,
          'transcript': msg,
          'effectKey': code,
        };
      }

      // Build recommendation list + bullets
      final recListRaw = recosDyn.where((e) => e != null).toList();

      String? bullets;
      _topRecoName = null;
      _topReco = null;

      List<Map<String, dynamic>> maps;
      if (recListRaw.isNotEmpty && recListRaw.first is Map) {
        maps = recListRaw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } else {
        maps = recListRaw.map((e) => {'name': e.toString()}).toList();
      }

      // de-dupe by canonical name
      final seenNames = <String>{};
      maps = [
        for (final m in maps)
          if (((m['name'] ?? '').toString().trim()).isNotEmpty)
            () {
              final canon = _canonicalName(m['name'].toString());
              if (seenNames.add(canon)) return {...m, 'name': canon};
              return null;
            }(),
      ].whereType<Map<String, dynamic>>().toList();

      final recentTimes = await _loadRecentRecoTimes();

      const globalDownweight = {'blue dream': 0.6, 'og kush': 0.65};

      double rel(Map<String, dynamic> m) {
        final base = (m['score'] is num) ? (m['score'] as num).toDouble() : 1.0;
        final name = (m['name'] ?? '').toString();
        final cd = _cooldownPenalty(name, recentTimes);
        final gw = globalDownweight[_canonicalName(name)] ?? 1.0;
        return base * cd * gw;
      }

      final diversified = _mmrSelect<Map<String, dynamic>>(
        items: maps,
        relevance: rel,
        nameOf: (m) => (m['name'] ?? '').toString(),
        k: 6,
        lambda: 0.6,
      );

      final seenFinal = <String>{};
      final finalList = <Map<String, dynamic>>[];
      for (final m in diversified) {
        final key = _canonicalName(m['name']?.toString() ?? '');
        if (key.isEmpty || !seenFinal.add(key)) continue;
        finalList.add(m);
        if (finalList.length >= 6) break;
      }

      final shuffled = _softDailyShuffle(finalList, head: 3);

      if (shuffled.isNotEmpty) {
        _topRecoName = (shuffled.first['name'] ?? '').toString().trim();
        _topReco = Map<String, dynamic>.from(shuffled.first);
        bullets = _formatRecoBulletsFromMaps(shuffled.take(2).toList());
      }

      await _saveRecentRecoTimes(
          shuffled.take(5).map((m) => (m['name'] ?? '').toString()));

      // Compose Butler speech / display text
      final raw = _selectSpeechText(rec);
      final body = raw.isEmpty ? 'Here are my recommendations.' : raw;
      final intro = await _buildIntro(_effect, _flavorPrefs);
      final contextLine = _buildContextLine();

      // If nothing returned, show a graceful empty-state instead of error
      final displayBody =
          (shuffled.isEmpty && ok) ? 'No strains matched today for $_effect.' : body;

      final display = _composeButlerMessage(
        intro: intro,
        bodyRaw: displayBody,
        bulletList: bullets,
        contextLine: contextLine,
      );

      if (!mounted) return;
      setState(() {
        _speechText = display;
        _transcript = display;
        _loading = false; // spinner OFF
      });

      try {
        Analytics.i.conciergeRecoShown(_effect, recListRaw.length);
      } catch (_) {}

      await _speakPaced(_sanitizeForTts(display));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _speaking = false;
        _error = e.toString();
      });
      try {
        Analytics.i.conciergeError('concierge_flow', e.toString());
      } catch (_) {}
    } finally {
      _busy = false;
    }
  }

  Future<void> _retry() async {
    if (_busy) return;
    HapticFeedback.selectionClick();
    setState(() {
      _loading = true;
      _error = null;
      _speaking = false;
      _speechText = null;
      _transcript = null;
    });
    await _startFlow();
  }

  Future<void> _saveSuggestion() async {
    if (_saving || _transcript == null || _transcript!.trim().isEmpty) return;
    setState(() => _saving = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('concierge_suggestions');
      final List<Map<String, dynamic>> suggestions = raw == null
          ? <Map<String, dynamic>>[]
          : (jsonDecode(raw) as List)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();

      suggestions.insert(0, {
        'timestamp': DateTime.now().toIso8601String(),
        'effect': _effect,
        'flavorPrefs': _flavorPrefs,
        'transcript': _transcript,
        'speechText': _speechText ?? _transcript,
      });

      await prefs.setString('concierge_suggestions', jsonEncode(suggestions));
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saved to your Concierge suggestions')),
      );
      try {
        Analytics.i.logEvent('concierge_save_success', {'effect': _effect});
      } catch (_) {}
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Save failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Map<String, dynamic> _hydrateByName(String name) {
    final n = name.trim().toLowerCase();
    for (final s in strainData) {
      final sn = (s['name'] ?? '').toString().trim().toLowerCase();
      if (sn == n) return Map<String, dynamic>.from(s);
    }
    return {
      'name': name,
      'type': 'Unknown Type',
      'image': '',
      'hasImage': false,
      'description': 'A refined selection recommended by The Terpene Butler.',
      'terpenes': const <String>[],
      'effects': <String>[_effect],
      'budshotUrl': '',
    };
  }

  // ---------- TTS + chime helpers ----------
  Future<void> _ensureTts() async {
    if (_ttsReady) return;
    try {
      await _tts.setIosAudioCategory(
        IosTextToSpeechAudioCategory.playback,
        [
          IosTextToSpeechAudioCategoryOptions.mixWithOthers,
          IosTextToSpeechAudioCategoryOptions.duckOthers,
        ],
        IosTextToSpeechAudioMode.defaultMode,
      );
    } catch (_) {}
    try { await _tts.awaitSpeakCompletion(true); } catch (_) {}
    await _tts.setLanguage('en-GB');
    await _tts.setSpeechRate(0.48);
    await _tts.setPitch(1.0);
    _ttsReady = true;
  }

  Future<void> _playChimeSafe() async {
    try {
      await _player.stop();
      await _player.setReleaseMode(ReleaseMode.stop);
      await _player.setVolume(1.0);
      await _player.play(AssetSource(_chimeAsset));
      await Future.delayed(_chimeMinGap);
      HapticFeedback.lightImpact();
    } catch (_) {
      await Future.delayed(_chimeMinGap);
    }
  }

  void _cancelSpeakTimeout() {
    _speakTimeout?.cancel();
    _speakTimeout = null;
  }

  Future<void> _speakPaced(String text) async {
    await _ensureTts(); // Lazy init TTS
    final sentences = _splitSentences(text).take(8).toList();
    if (sentences.isEmpty) return;
    if (mounted) setState(() => _speaking = true);
    await _playChimeSafe();
    for (final s in sentences) {
      await _tts.stop();
      await Future.delayed(const Duration(milliseconds: 120));
      await _tts.speak(s);
      if (!mounted) return;
      await Future.delayed(const Duration(milliseconds: 80));
    }
    if (mounted) setState(() => _speaking = false);
  }

  // ---------- Share card helpers ----------
  String _slugify(String input) => input
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'_+'), '_')
      .replaceAll(RegExp(r'^_|_$'), '');
  String _bust(String url, {String? v}) {
    if (url.isEmpty || v == null || v.isEmpty) return url;
    return url.contains('?') ? '$url&v=$v' : '$url?v=$v';
  }
  bool _looksLikeUrl(String s) =>
      RegExp(r'^\s*https?://', caseSensitive: false).hasMatch(s);

  String? _imageUrlFromReco(Map<String, dynamic>? m) {
    if (m == null) return null;
    const keys = ['imageUrl', 'image', 'budshot', 'photoUrl', 'photo', 'img'];
    for (final k in keys) {
      final v = (m[k] ?? '').toString().trim();
      if (_looksLikeUrl(v)) {
        return v.startsWith('http://')
            ? v.replaceFirst('http://', 'https://')
            : v;
      }
    }
    return null;
  }

  Future<String?> _fetchImageUrlByName(String name) async {
    try {
      final fs = FirebaseFirestore.instance;
      final q1 = await fs
          .collection('strains')
          .where('name', isEqualTo: name)
          .limit(1)
          .get();
      if (q1.docs.isNotEmpty) {
        final d = q1.docs.first.data();
        const cands = ['imageUrl', 'image', 'budshot', 'photoUrl', 'photo', 'img'];
        for (final k in cands) {
          final v = (d[k] ?? '').toString().trim();
          if (_looksLikeUrl(v)) return v;
        }
        final gs = (d['budshotUrl'] ?? '').toString().trim();
        if (gs.startsWith('gs://')) {
          try {
            return await FirebaseStorage.instance
                .refFromURL(gs)
                .getDownloadURL()
                .timeout(const Duration(seconds: 5));
          } catch (_) {}
        }
      }
    } catch (_) {}
    return null;
  }

  Future<String?> _budshotHttpsForName({
    required String name,
    String? budshotUrlOrGs,
  }) async {
    if (budshotUrlOrGs != null && budshotUrlOrGs.startsWith('http')) {
      return budshotUrlOrGs;
    }
    if (budshotUrlOrGs != null && budshotUrlOrGs.startsWith('gs://')) {
      try {
        return await FirebaseStorage.instance
            .refFromURL(budshotUrlOrGs)
            .getDownloadURL()
            .timeout(const Duration(seconds: 5));
      } catch (_) {/* fall through */}
    }
    final slug = _slugify(name);
    final gs =
        'gs://terpene-butler.firebasestorage.app/strains/budshots/$slug.png';
    try {
      return await FirebaseStorage.instance
          .refFromURL(gs)
          .getDownloadURL()
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      return null;
    }
  }

  String _formatStrainDisplayName(String name) {
    final raw = name.trim();

    final ak = RegExp(r'\bak[\s-]?(\d{2})\b', caseSensitive: false);
    final akMatch = ak.firstMatch(raw);
    if (akMatch != null) return 'AK-${akMatch.group(1)}';

    final initials = {'OG', 'GDP', 'GSC'};
    final words = raw.split(RegExp(r'\s+')).map((w) {
      final upper = w.toUpperCase();
      if (initials.contains(upper)) return upper;
      return _butlerTitleCase(w);
    }).toList();

    return words.join(' ');
  }

  // ---------- Share: build & export tasting card ----------
  Future<void> _prepareTastingCard() async {
    if (_busy) return;
    final name = _topRecoName?.trim();
    if (name == null || name.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No recommendation available.')),
        );
      }
      return;
    }

    setState(() => _busy = true);
    HapticFeedback.mediumImpact();

    try {
      final rich = _hydrateByName(name);
      final String strainName = (rich['name'] ?? 'Unnamed Strain').toString();
      final displayName = _formatStrainDisplayName(strainName);

      String? url = _imageUrlFromReco(_topReco);

      final localImage = (rich['image'] ?? '').toString().trim();
      if (url == null && _looksLikeUrl(localImage)) {
        url = localImage;
      }

      if (url == null || url.isEmpty) {
        final budshotFromDoc = (rich['budshotUrl'] as String?)?.trim();
        url = await _budshotHttpsForName(
          name: strainName,
          budshotUrlOrGs: (budshotFromDoc?.isNotEmpty == true) ? budshotFromDoc : null,
        );
      }

      if (url == null || url.isEmpty) {
        url = await _fetchImageUrlByName(strainName);
      }

      String? artVersion;
      try {
        final v = FirebaseRemoteConfig.instance.getString('artVersion').trim();
        artVersion = v.isNotEmpty ? v : null;
      } catch (_) {}

      String? finalUrl = (url ?? '').trim();
      if (finalUrl.isNotEmpty && artVersion != null) {
        finalUrl = _bust(finalUrl, v: artVersion);
      }

      final List<String> terps =
          List<String>.from(rich['terpenes'] ?? const <String>[]);
      final String dominant = (() {
        if (terps.isEmpty) return 'Premium';
        const known = {
          'caryophyllene','myrcene','limonene','pinene',
          'linalool','humulene','terpinolene','ocimene'
        };
        for (final t in terps) {
          final k = t.toLowerCase().trim();
          if (known.contains(k)) return k;
        }
        return terps.first.toLowerCase().trim();
      })();

      final imageProvider = await budshotProviderFor(
        context: context,
        strainName: strainName,
        budshotUrlOrGs: finalUrl ?? (rich['budshotUrl'] as String?),
        slugify: _slugify,
      );

      if (imageProvider != null) {
        try {
          await precacheImage(imageProvider, context)
              .timeout(const Duration(seconds: 3));
        } catch (_) {}
      }

      final String notes = (terps.isNotEmpty)
          ? 'Tasting notes: ${terps.take(3).map((e) => _butlerTitleCase(e)).join(', ')}'
          : 'Luxury cannabis, personally selected.';

      final Widget tastingCard = ShareCard(
        title: displayName,
        subtitle: _butlerTitleCase(dominant),
        tastingNotes: notes,
        backgroundImage: imageProvider,
        monogramAsset: null,
      );

      final slug = displayName
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
          .replaceAll(RegExp(r'-+'), '-')
          .replaceAll(RegExp(r'^-|-$'), '');

      await ShareCardService.shareNetworkCard(
        context: context,
        card: tastingCard,
        fileName: 'ttb_$slug.png',
        text:
            'Recommended by The Terpene Butler™ — Luxury Cannabis, Personally Selected.',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error preparing tasting card: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gold = const Color(0xFFC5A253);

    return WillPopScope(
      onWillPop: () async {
        _cancelSpeakTimeout();
        await _tts.stop();
        await _player.stop();
        return true;
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          elevation: 0,
          leading: IconButton(
            onPressed: () async {
              HapticFeedback.selectionClick();
              _cancelSpeakTimeout();
              await _tts.stop();
              await _player.stop();
              if (!mounted) return;
              Navigator.of(context).pop();
            },
            icon: const Icon(Icons.close, color: Colors.white),
          ),
          title: Text(
            'Concierge',
            style: theme.textTheme.titleLarge?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
          actions: [
            TextButton.icon(
              onPressed: (_transcript == null || _saving || _busy)
                  ? null
                  : _saveSuggestion,
              icon: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.bookmark_add_outlined,
                      color: Colors.white),
              label: Text(
                _saving ? 'Saving…' : 'Save',
                style: const TextStyle(color: Colors.white),
              ),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: _speaking
                            ? gold
                            : (_loading
                                ? Colors.white54
                                : (_error == null
                                    ? Colors.greenAccent
                                    : Colors.redAccent)),
                        shape: BoxShape.circle,
                        boxShadow: [
                          if (_speaking)
                            BoxShadow(
                              color: gold.withOpacity(0.6),
                              blurRadius: 12,
                              spreadRadius: 2,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      _loading
                          ? 'Preparing your recommendation…'
                          : _speaking
                              ? 'Speaking'
                              : (_error != null ? 'Issue' : 'Ready'),
                      style: theme.textTheme.bodyLarge
                          ?.copyWith(color: Colors.white70),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF111111),
                      borderRadius: BorderRadius.circular(16),
                      border:
                          Border.all(color: gold.withOpacity(0.35), width: 1),
                    ),
                    padding: const EdgeInsets.all(16),
                    child: _buildContent(gold, theme),
                  ),
                ),
                if (_topRecoName != null) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _busy ? null : _prepareTastingCard,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: gold,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.style),
                      label: Text(
                        'Prepare Tasting Card for ${_butlerTitleCase(_topRecoName!)}',
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed: (_loading || _busy) ? null : _retry,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1C1C1C),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          side: BorderSide(color: gold.withOpacity(0.4)),
                        ),
                        child: const Text('Try Again'),
                      ),
                    ),
                    const SizedBox(height: 12, width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: (_speechText == null || _speaking || _busy)
                            ? null
                            : () async {
                                HapticFeedback.selectionClick();
                                await _speakPaced(_speechText!);
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: gold,
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(_speaking ? 'Speaking…' : 'Play Again'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(Color gold, ThemeData theme) {
    if (_loading) return const _LoadingPane();
    if (_error != null) {
      return _ErrorPane(message: _error!, gold: gold);
    }

    final text = (_transcript ?? _speechText ?? '').trim();
    if (text.isEmpty) {
      return _ErrorPane(
        message: 'No recommendation text received.',
        gold: gold,
      );
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            text,
            style: theme.textTheme.bodyLarge
                ?.copyWith(color: Colors.white70, height: 1.35),
          ),
          const SizedBox(height: 16),
          if (_speaking)
            Row(
              children: [
                const _VoicePulse(),
                const SizedBox(width: 8),
                Text('Speaking…',
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: Colors.white60)),
              ],
            ),
        ],
      ),
    );
  }
}

// ---------- helper panes ----------
class _LoadingPane extends StatelessWidget {
  const _LoadingPane();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 56,
            height: 56,
            child: CircularProgressIndicator(strokeWidth: 3),
          ),
          SizedBox(height: 16),
          Text('Summoning The Terpene Butler…',
              style: TextStyle(color: Colors.white70)),
        ],
      ),
    );
  }
}

class _ErrorPane extends StatelessWidget {
  final String message;
  final Color gold;
  const _ErrorPane({required this.message, required this.gold});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF151515),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: gold.withOpacity(0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, color: gold),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: Colors.white70, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

class _VoicePulse extends StatefulWidget {
  const _VoicePulse();

  @override
  State<_VoicePulse> createState() => _VoicePulseState();
}

class _VoicePulseState extends State<_VoicePulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
        ..repeat(reverse: true);
  late final Animation<double> _a =
      Tween<double>(begin: 0.6, end: 1.0).animate(_c);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gold = const Color(0xFFC5A253);
    return ScaleTransition(
      scale: _a,
      child: Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          color: gold,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: gold.withOpacity(0.55),
              blurRadius: 12,
              spreadRadius: 2,
            )
          ],
        ),
      ),
    );
  }
}
