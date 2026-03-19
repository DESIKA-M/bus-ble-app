// lib/services/speech_service.dart
import 'package:speech_to_text/speech_to_text.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_recognition_error.dart';

typedef OnResultCallback = void Function(String recognisedText);
typedef OnErrorCallback = void Function(String error);
typedef OnListeningStateCallback = void Function(bool isListening);

class SpeechService {
  final SpeechToText _stt = SpeechToText();
  bool _isInitialised = false;

  OnResultCallback? onResult;
  OnErrorCallback? onError;
  OnListeningStateCallback? onListeningState;

  Future<bool> init() async {
    try {
      _isInitialised = await _stt.initialize(
        onError: (SpeechRecognitionError error) {
          if (error.errorMsg != 'error_speech_timeout' &&
              error.errorMsg != 'error_no_match') {
            onError?.call(error.errorMsg);
          }
        },
        onStatus: (String status) {
          onListeningState?.call(status == 'listening');
        },
        debugLogging: false,
        finalTimeout: const Duration(seconds: 5),
      );
    } catch (e) {
      _isInitialised = false;
    }
    return _isInitialised;
  }

  Future<void> startListening() async {
    if (!_isInitialised) {
      final ok = await init();
      if (!ok) {
        onError?.call('Speech recognizer not available on this device');
        return;
      }
    }

    if (_stt.isListening) {
      await _stt.stop();
      await Future.delayed(const Duration(milliseconds: 300));
    }

    // Pick best available English locale
    final locales = await _stt.locales();
    String localeId = 'en_US';
    for (final locale in locales) {
      if (locale.localeId.startsWith('en_IN')) {
        localeId = locale.localeId;
        break;
      } else if (locale.localeId.startsWith('en_')) {
        localeId = locale.localeId;
      }
    }

    try {
      await _stt.listen(
        onResult: (SpeechRecognitionResult result) {
          if (result.finalResult && result.recognizedWords.isNotEmpty) {
            final text = result.recognizedWords.trim().toUpperCase();
            onResult?.call(text);
          }
        },
        listenFor: const Duration(seconds: 10),
        pauseFor: const Duration(seconds: 3),
        partialResults: false,
        localeId: localeId,
        cancelOnError: false,
      );
    } catch (e) {
      onError?.call('Listen error: $e');
    }
  }

  Future<void> stopListening() async {
    if (_stt.isListening) await _stt.stop();
  }

  bool get isListening => _stt.isListening;
  bool get isAvailable => _isInitialised;
}