import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

class VoiceIoService {
  final SpeechToText _stt = SpeechToText();
  final FlutterTts _tts = FlutterTts();

  bool _sttInitialized = false;
  bool _isListening = false;
  bool _isSpeaking = false;

  bool get isListening => _isListening;
  bool get isSpeaking => _isSpeaking;

  Future<bool> ensureSttReady() async {
    if (kIsWeb) return false;
    if (_sttInitialized) return true;
    try {
      _sttInitialized = await _stt.initialize(
        onStatus: (status) {
          if (status == 'done' || status == 'notListening') {
            _isListening = false;
          }
        },
        onError: (err) {
          _isListening = false;
          debugPrint('VoiceIoService STT error: ${err.errorMsg}');
        },
      );
      return _sttInitialized;
    } catch (e) {
      debugPrint('VoiceIoService STT init failed: $e');
      return false;
    }
  }

  Future<bool> startListening({
    required String localeId,
    required void Function(String partialText, bool isFinal) onResult,
    void Function(double level)? onSoundLevel,
  }) async {
    await stopSpeaking();
    final ready = await ensureSttReady();
    if (!ready) return false;

    _isListening = true;
    await _stt.listen(
      listenOptions: SpeechListenOptions(
        localeId: localeId,
        partialResults: true,
        cancelOnError: true,
        listenMode: ListenMode.confirmation,
      ),
      onSoundLevelChange: onSoundLevel,
      onResult: (result) {
        onResult(result.recognizedWords, result.finalResult);
        if (result.finalResult) {
          _isListening = false;
        }
      },
    );
    return true;
  }

  Future<void> stopListening() async {
    _isListening = false;
    if (_stt.isListening) {
      await _stt.stop();
    }
  }

  Future<void> speak({
    required String text,
    required String languageCode,
    double speechRate = 1.0,
    VoidCallback? onCompleted,
  }) async {
    if (text.trim().isEmpty) return;
    try {
      await _tts.stop();
      await _tts.setLanguage(languageCode);
      // flutter_tts rate is 0.0..1.0 on Android (0.5 is normal speech)
      final normalizedRate = (speechRate * 0.5).clamp(0.25, 0.85);
      await _tts.setSpeechRate(normalizedRate);
      await _tts.setPitch(1.0);
      _tts.setCompletionHandler(() {
        _isSpeaking = false;
        onCompleted?.call();
      });
      _isSpeaking = true;
      await _tts.speak(text);
    } catch (e) {
      _isSpeaking = false;
      debugPrint('VoiceIoService TTS error: $e');
    }
  }

  Future<void> stopSpeaking() async {
    _isSpeaking = false;
    try {
      await _tts.stop();
    } catch (_) {}
  }

  Future<void> dispose() async {
    await stopListening();
    await stopSpeaking();
  }
}
