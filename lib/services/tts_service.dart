// lib/services/tts_service.dart
// Text-to-Speech service — wraps flutter_tts for clear, accessible audio output.
// Exposes speak(), stop(), and a cooldown guard to prevent repeated announcements.

import 'package:flutter_tts/flutter_tts.dart';

class TtsService {
  final FlutterTts _tts = FlutterTts();

  // Tracks when the last "Bus is arriving" announcement was made.
  DateTime? _lastAnnouncementTime;

  // Cooldown duration to prevent repeated announcements (10 seconds).
  static const Duration _cooldown = Duration(seconds: 10);

  /// Initialise TTS engine with preferred settings.
  Future<void> init() async {
    await _tts.setLanguage('en-IN'); // Indian English — suits the use-case
    await _tts.setSpeechRate(0.45);  // Slightly slower for clarity
    await _tts.setVolume(1.0);
    await _tts.setPitch(1.0);

    // Ensure TTS engine is ready on Android
    await _tts.awaitSpeakCompletion(true);
  }

  /// Speak any arbitrary [text]. Does NOT apply the cooldown.
  /// Use for prompts, status messages, errors, etc.
  Future<void> speak(String text) async {
    await _tts.stop();
    await _tts.speak(text);
  }

  /// Announce bus arrival — applies a 10-second cooldown guard.
  /// Returns true if the announcement was made, false if suppressed.
  Future<bool> announceArrival() async {
    final now = DateTime.now();
    if (_lastAnnouncementTime != null &&
        now.difference(_lastAnnouncementTime!) < _cooldown) {
      // Still within cooldown window — suppress announcement.
      return false;
    }

    _lastAnnouncementTime = now;
    await speak('Bus is arriving');
    return true;
  }

  /// Stop any ongoing speech.
  Future<void> stop() async {
    await _tts.stop();
  }

  /// Release TTS resources.
  Future<void> dispose() async {
    await _tts.stop();
  }
}
