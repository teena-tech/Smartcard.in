import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Executive Voice I/O Engine with On-Device STT detection, automatic Cloud STT fallback,
/// snappy 1500ms end-of-speech pause tuning, partial-transcript rescue, normalized RMS stream,
/// and reactive TTS speaking state.
class VoiceIoService {
  final SpeechToText _stt = SpeechToText();
  final FlutterTts _tts = FlutterTts();

  final Set<String> _localesRequiringCloudFallback = <String>{};

  final StreamController<double> _rmsController = StreamController<double>.broadcast();
  final StreamController<bool> _speakingController = StreamController<bool>.broadcast();
  final StreamController<bool> _onDeviceController = StreamController<bool>.broadcast();

  bool _sttInitialized = false;
  bool _isListening = false;
  bool _isSpeaking = false;
  bool _onDeviceSttActive = false;
  bool _finalDeliveredForSession = false;
  bool _retryingCloudForSession = false;
  bool _disposed = false;

  String _activeLocaleId = 'en-IN';
  String _lastPartialTranscript = '';

  void Function(String partialText, bool isFinal)? _activeOnResult;
  void Function(double normalizedLevel)? _activeOnSoundLevel;
  void Function(String message)? _activeOnError;
  VoidCallback? _onSpeakCompleted;

  bool get isListening => _isListening;
  bool get isSpeaking => _isSpeaking;
  bool get onDeviceSttActive => _onDeviceSttActive;

  /// Normalized RMS audio amplitude stream (`0.0..1.0`) for smooth 24-bar waveform painting.
  Stream<double> get rmsLevelStream => _rmsController.stream;

  /// Reactive TTS speaking state stream.
  Stream<bool> get isSpeakingStream => _speakingController.stream;

  /// Reactive Local/On-Device STT vs Cloud STT indicator stream.
  Stream<bool> get onDeviceSttStream => _onDeviceController.stream;

  bool get _supportsLocalSttPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  void _emitRms(double value) {
    if (!_disposed && !_rmsController.isClosed) {
      _rmsController.add(value.clamp(0.0, 1.0));
    }
  }

  void _setSpeaking(bool speaking) {
    if (_isSpeaking == speaking) return;
    _isSpeaking = speaking;
    if (!_disposed && !_speakingController.isClosed) {
      _speakingController.add(speaking);
    }
  }

  void _setOnDeviceActive(bool active) {
    if (_onDeviceSttActive == active) return;
    _onDeviceSttActive = active;
    if (!_disposed && !_onDeviceController.isClosed) {
      _onDeviceController.add(active);
    }
  }

  double _normalizeSoundLevel(double rawLevel) {
    // iOS AVAudioEngine often reports dB in [-50, 0]; Android SpeechRecognizer reports [-2, 10+].
    if (rawLevel < -4.0) {
      return ((rawLevel + 50.0) / 50.0).clamp(0.05, 1.0);
    }
    return ((rawLevel + 2.0) / 14.0).clamp(0.05, 1.0);
  }

  Future<bool> ensureSttReady() async {
    if (kIsWeb) return false;
    if (_sttInitialized) return true;
    try {
      _sttInitialized = await _stt.initialize(
        onStatus: _handleSttStatus,
        onError: _handleSttError,
      );
      if (_sttInitialized && _supportsLocalSttPlatform) {
        _setOnDeviceActive(!_localesRequiringCloudFallback.contains(_activeLocaleId));
      }
      return _sttInitialized;
    } catch (e) {
      debugPrint('VoiceIoService STT init failed: $e');
      return false;
    }
  }

  void _handleSttStatus(String status) {
    if (status == 'listening') {
      _isListening = true;
      return;
    }
    if (status == 'done' || status == 'notListening') {
      _isListening = false;
      _emitRms(0.0);

      // Rescue strong partial transcript if engine finished without firing finalResult.
      if (!_finalDeliveredForSession && !_retryingCloudForSession) {
        final rescued = _lastPartialTranscript.trim();
        if (rescued.length >= 2) {
          _finalDeliveredForSession = true;
          _lastPartialTranscript = '';
          _activeOnResult?.call(rescued, true);
        }
      }
    }
  }

  void _handleSttError(SpeechRecognitionError err) {
    final msg = err.errorMsg.toLowerCase();
    _isListening = false;
    _emitRms(0.0);
    debugPrint('VoiceIoService STT error (onDevice=$_onDeviceSttActive): ${err.errorMsg}');

    // 1. Automatic seamless fallback from On-Device STT to Cloud STT if offline language pack is missing.
    final isOfflinePackIssue = _onDeviceSttActive &&
        !_retryingCloudForSession &&
        (msg.contains('language') ||
            msg.contains('client') ||
            msg.contains('server') ||
            msg.contains('offline') ||
            msg.contains('not_available') ||
            msg.contains('recognizer_busy'));

    if (isOfflinePackIssue) {
      _localesRequiringCloudFallback.add(_activeLocaleId);
      _retryingCloudForSession = true;
      _setOnDeviceActive(false);
      Future.microtask(() async {
        await _listenWithMode(localeId: _activeLocaleId, useOnDevice: false);
      });
      return;
    }

    // 2. Partial-transcript rescue on timeout / no_match (>= 2 chars captured).
    final rescued = _lastPartialTranscript.trim();
    final isTimeoutOrNoMatch = msg.contains('timeout') || msg.contains('no_match');
    if (isTimeoutOrNoMatch && !_finalDeliveredForSession && rescued.length >= 2) {
      _finalDeliveredForSession = true;
      _lastPartialTranscript = '';
      _activeOnResult?.call(rescued, true);
      return;
    }

    // 3. Friendly error mapping.
    if (_finalDeliveredForSession) return;
    String friendly;
    if (msg.contains('permission')) {
      friendly = 'Microphone permission is required for voice commands.';
    } else if (msg.contains('audio')) {
      friendly = 'Audio recording issue. Please check microphone permissions.';
    } else if (msg.contains('no_match')) {
      friendly = 'Didn\'t catch that clearly. Tap the mic to try again.';
    } else if (msg.contains('timeout')) {
      friendly = 'Listening paused. Tap the mic when ready.';
    } else if (msg.contains('network')) {
      friendly = 'Network error during speech recognition. Please try again.';
    } else {
      friendly = 'Voice input paused. Tap the mic or type below.';
    }
    _activeOnError?.call(friendly);
  }

  Future<bool> startListening({
    required String localeId,
    required void Function(String partialText, bool isFinal) onResult,
    void Function(double normalizedLevel)? onSoundLevel,
    void Function(String message)? onError,
  }) async {
    await stopSpeaking();
    _activeLocaleId = localeId;
    _activeOnResult = onResult;
    _activeOnSoundLevel = onSoundLevel;
    _activeOnError = onError;
    _lastPartialTranscript = '';
    _finalDeliveredForSession = false;
    _retryingCloudForSession = false;

    final ready = await ensureSttReady();
    if (!ready) return false;

    final preferOnDevice =
        _supportsLocalSttPlatform && !_localesRequiringCloudFallback.contains(localeId);
    return _listenWithMode(localeId: localeId, useOnDevice: preferOnDevice);
  }

  Future<bool> _listenWithMode({
    required String localeId,
    required bool useOnDevice,
  }) async {
    try {
      _setOnDeviceActive(useOnDevice);
      _isListening = true;
      await _stt.listen(
        listenOptions: SpeechListenOptions(
          localeId: localeId,
          partialResults: true,
          cancelOnError: false,
          onDevice: useOnDevice,
          listenMode: ListenMode.confirmation,
          pauseFor: const Duration(milliseconds: 1500),
          listenFor: const Duration(seconds: 30),
        ),
        onSoundLevelChange: (rawLevel) {
          final normalized = _normalizeSoundLevel(rawLevel);
          _emitRms(normalized);
          _activeOnSoundLevel?.call(normalized);
        },
        onResult: (result) {
          final words = result.recognizedWords.trim();
          if (words.isNotEmpty) {
            _lastPartialTranscript = words;
          }
          if (result.finalResult) {
            _isListening = false;
            _emitRms(0.0);
            if (!_finalDeliveredForSession) {
              _finalDeliveredForSession = true;
              final best = words.isNotEmpty ? words : _lastPartialTranscript.trim();
              _lastPartialTranscript = '';
              _activeOnResult?.call(best, true);
            }
          } else {
            _activeOnResult?.call(result.recognizedWords, false);
          }
        },
      );
      _retryingCloudForSession = false;
      return true;
    } catch (e) {
      debugPrint('VoiceIoService _listenWithMode(onDevice=$useOnDevice) failed: $e');
      if (useOnDevice && !_retryingCloudForSession) {
        _localesRequiringCloudFallback.add(localeId);
        _retryingCloudForSession = true;
        _setOnDeviceActive(false);
        return _listenWithMode(localeId: localeId, useOnDevice: false);
      }
      _isListening = false;
      _emitRms(0.0);
      _activeOnError?.call('Unable to start microphone right now. You can type below.');
      return false;
    }
  }

  Future<void> stopListening() async {
    _isListening = false;
    _emitRms(0.0);
    if (_stt.isListening) {
      try {
        await _stt.stop();
      } catch (_) {}
    }
  }

  Future<void> speak({
    required String text,
    required String languageCode,
    double speechRate = 1.0,
    VoidCallback? onCompleted,
  }) async {
    if (text.trim().isEmpty) {
      onCompleted?.call();
      return;
    }
    try {
      await _tts.stop();
      final res = await _tts.setLanguage(languageCode);
      // Graceful fallback to en-IN if Indian TTS pack isn't installed on device.
      if (res == 0 && languageCode.toLowerCase() != 'en-in') {
        await _tts.setLanguage('en-IN');
      }
      // flutter_tts rate is 0.0..1.0 on Android (0.5 is normal 1.0x speech).
      final normalizedRate = (speechRate * 0.5).clamp(0.25, 0.85);
      await _tts.setSpeechRate(normalizedRate);
      await _tts.setPitch(1.0);
      _onSpeakCompleted = onCompleted;

      _tts.setStartHandler(() {
        _setSpeaking(true);
      });
      _tts.setCompletionHandler(() {
        _setSpeaking(false);
        final cb = _onSpeakCompleted;
        _onSpeakCompleted = null;
        cb?.call();
      });
      _tts.setCancelHandler(() {
        _setSpeaking(false);
        _onSpeakCompleted = null;
      });
      _tts.setErrorHandler((_) {
        _setSpeaking(false);
        _onSpeakCompleted = null;
      });

      _setSpeaking(true);
      await _tts.speak(text);
    } catch (e) {
      _setSpeaking(false);
      _onSpeakCompleted = null;
      debugPrint('VoiceIoService TTS error: $e');
    }
  }

  Future<void> stopSpeaking() async {
    _onSpeakCompleted = null;
    _setSpeaking(false);
    try {
      await _tts.stop();
    } catch (_) {}
  }

  Future<void> dispose() async {
    _disposed = true;
    await stopListening();
    await stopSpeaking();
    await _rmsController.close();
    await _speakingController.close();
    await _onDeviceController.close();
  }
}
