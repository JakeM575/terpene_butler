// lib/screens/concierge_ai_overlay_screen.dart
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:shared_preferences/shared_preferences.dart';

// analytics helper
import '../services/analytics.dart';

class ConciergeAiOverlayScreen extends StatefulWidget {
  final String effect; // e.g., "Relaxed", "Talkative"
  const ConciergeAiOverlayScreen({super.key, required this.effect});

  @override
  State<ConciergeAiOverlayScreen> createState() =>
      _ConciergeAiOverlayScreenState();
}

class _ConciergeAiOverlayScreenState extends State<ConciergeAiOverlayScreen> {
  // ---------- services ----------
  final FlutterTts _tts = FlutterTts();
  final AudioPlayer _player = AudioPlayer();

  // ---------- state ----------
  bool _loading = true;
  bool _speaking = false;
  bool _saving = false;
  bool _busy = false;

  String? _speechText;
  String? _transcript;
  String? _error;

  Timer? _speakTimeout;

  // ---------- timing & config ----------
  static const Duration _preRollDelay = Duration(milliseconds: 300);
  static const Duration _speakMaxWait = Duration(seconds: 9);

  // chime tuning
  static const Duration _chimeMinGap =
      Duration(milliseconds: 700); // adjust to taste
  static const String _chimeAsset = 'audio/chime.mp3';

  static const String _functionName = 'conciergeSuggest';

  // ---------- lifecycle ----------
  @override
  void initState() {
    super.initState();
    Analytics.i.conciergeOpen(widget.effect);
    _initTts();
    _startFlow();
  }

  @override
  void dispose() {
    _speakTimeout?.cancel();
    _player.dispose();
    _tts.stop();
    super.dispose();
  }

  // ---------- helpers ----------
  String _selectSpeechText(Map<String, dynamic> rec) {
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

  Future<Map<String, dynamic>> _fetchSuggestions({
    required String effect,
  }) async {
    final callable = FirebaseFunctions.instanceFor(region: 'us-central1')
        .httpsCallable(_functionName);

    final result = await callable.call(<String, dynamic>{'effect': effect});

    final Map<String, dynamic> data = (result.data is Map)
        ? Map<String, dynamic>.from(result.data as Map)
        : Map<String, dynamic>.from(jsonDecode(jsonEncode(result.data)));

    debugPrint('[conciergeSuggest] payload: ${jsonEncode(data)}');
    return data;
  }

  // ---------- TTS ----------
  Future<void> _initTts() async {
    try {
      // Simple category that avoids route thrash with other audio
      await _tts.setIosAudioCategory(
        IosTextToSpeechAudioCategory.playback,
        [
          IosTextToSpeechAudioCategoryOptions.mixWithOthers,
          IosTextToSpeechAudioCategoryOptions.duckOthers,
        ],
        IosTextToSpeechAudioMode.defaultMode,
      );
    } catch (_) {}

    // Ensure speak() completes before continuing (prevents overlap/races)
    try {
      await _tts.awaitSpeakCompletion(true);
    } catch (_) {}

    await _tts.setLanguage('en-GB');
    await _tts.setSpeechRate(0.48);
    await _tts.setPitch(1.0);
    try {
      await _tts.setVolume(1.0);
    } catch (_) {}

    // Lock Daniel (present on your device)
    try {
      await _tts.setVoice({'name': 'Daniel', 'locale': 'en-GB'});
    } catch (_) {}

    _tts.setStartHandler(() {
      if (!mounted) return;
      setState(() {
        _speaking = true;
        _error = null;
      });
    });
    _tts.setCompletionHandler(() {
      _cancelSpeakTimeout();
      if (!mounted) return;
      setState(() => _speaking = false);
    });
    _tts.setCancelHandler(() {
      _cancelSpeakTimeout();
      if (!mounted) return;
      setState(() => _speaking = false);
    });
    _tts.setContinueHandler(() {
      if (!mounted) return;
      setState(() => _speaking = true);
    });
    _tts.setErrorHandler((msg) {
      _cancelSpeakTimeout();
      if (!mounted) return;
      setState(() {
        _speaking = false;
        _error = msg;
      });
    });
  }

  Future<void> _playChimeSafe() async {
    try {
      await _player.play(AssetSource(_chimeAsset));
      await Future.delayed(_chimeMinGap); // ensure a minimum gap after chime
    } catch (_) {
      // If the chime fails to play, still honor the small pause
      await Future.delayed(_chimeMinGap);
    }
  }

  // ---------- speaking flow ----------
  Future<void> _speakWithRetry(String text) async {
    // Ensure chime/audio player isn’t holding the route
    try {
      await _player.stop();
    } catch (_) {}

    await _tts.stop();
    await Future.delayed(_preRollDelay);

    // First attempt
    await _speak(text);

    // Timeout → clean retry once
    _startSpeakTimeout(() async {
      _cancelSpeakTimeout();
      await _tts.stop();
      await Future.delayed(const Duration(milliseconds: 400));
      await _speak(text);

      _startSpeakTimeout(() {
        if (!mounted) return;
        setState(() {
          _error = 'Voice did not complete. Please try again.';
          _speaking = false;
        });
      });
    });
  }

  Future<void> _speak(String text) async {
    final t = text.trim();
    if (t.isEmpty) return;

    // Tiny gap helps reliability on iOS when reclaiming audio focus
    await Future.delayed(const Duration(milliseconds: 120));

    HapticFeedback.lightImpact();
    await _tts.speak(t); // awaitSpeakCompletion(true) makes this wait
    if (!mounted) return;
    setState(() => _speaking = true);
  }

  void _startSpeakTimeout(VoidCallback onTimeout) {
    _speakTimeout?.cancel();
    _speakTimeout = Timer(_speakMaxWait, onTimeout);
  }

  void _cancelSpeakTimeout() {
    _speakTimeout?.cancel();
    _speakTimeout = null;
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
      final rec = await _fetchSuggestions(effect: widget.effect);
      final toSpeak = _selectSpeechText(rec);
      if (toSpeak.isEmpty) {
        throw Exception('Empty concierge response (no speechText).');
      }

      // Chime + small gap before speaking
      await _playChimeSafe();

      if (!mounted) return;
      setState(() {
        _speechText = toSpeak;
        _transcript = (rec['transcript'] as String?)?.trim().isNotEmpty == true
            ? (rec['transcript'] as String).trim()
            : toSpeak;
        _loading = false;
      });

      Analytics.i.conciergeRecoShown(
        (rec['effectKey']?.toString() ?? widget.effect),
        ((rec['recommendations'] as List?)?.length ?? 0),
      );

      await _speakWithRetry(toSpeak);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _speaking = false;
        _error = e.toString();
      });
      Analytics.i.conciergeError('concierge_flow', e.toString());
    } finally {
      _busy = false;
    }
  }

  Future<void> _retry() async {
    if (_busy) return;
    _busy = true;
    HapticFeedback.selectionClick();

    setState(() {
      _loading = true;
      _error = null;
      _speaking = false;
      _speechText = null;
      _transcript = null;
    });

    try {
      await _startFlow();
    } finally {
      _busy = false;
    }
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
        'effect': widget.effect,
        'transcript': _transcript,
        'speechText': _speechText ?? _transcript,
      });

      await prefs.setString('concierge_suggestions', jsonEncode(suggestions));
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saved to your Concierge suggestions')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Save failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gold = const Color(0xFFC5A253);

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        leading: IconButton(
          onPressed: () {
            HapticFeedback.selectionClick();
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
            onPressed:
                (_transcript == null || _saving) ? null : _saveSuggestion,
            icon: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.bookmark_add_outlined, color: Colors.white),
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
                    border: Border.all(color: gold.withOpacity(0.35), width: 1),
                  ),
                  padding: const EdgeInsets.all(16),
                  child: _buildContent(gold, theme),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _loading
                          ? null
                          : () async {
                              if (_busy) return;
                              await _retry();
                            },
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
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: (_speechText == null || _speaking)
                          ? null
                          : () async {
                              if (_busy) return;
                              HapticFeedback.selectionClick();
                              await _speakWithRetry(_speechText!);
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
          Text('Your Butler Recommends',
              style: theme.textTheme.titleLarge?.copyWith(color: Colors.white)),
          const SizedBox(height: 8),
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
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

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
