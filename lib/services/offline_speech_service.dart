import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Honest availability status for strictly on-device offline speech recognition.
enum OfflineSpeechStatus {
  available,
  permissionRequired,
  unsupportedAndroid,
  noOnDeviceService,
  unsupportedPlatform,
}

/// Snapshot returned by [OfflineSpeechService.checkAvailability].
class OfflineSpeechAvailability {
  const OfflineSpeechAvailability({
    required this.status,
    required this.message,
  });

  final OfflineSpeechStatus status;
  final String message;

  bool get canUseVoiceInput =>
      status == OfflineSpeechStatus.available ||
      status == OfflineSpeechStatus.permissionRequired;

  bool get needsPermission => status == OfflineSpeechStatus.permissionRequired;
}

/// Structured error emitted during offline speech recognition.
/// Never contains recognized diary text.
class OfflineSpeechFailure {
  const OfflineSpeechFailure({
    required this.code,
    required this.message,
  });

  final String code;
  final String message;
}

/// Event streamed by the native on-device speech bridge.
sealed class OfflineSpeechEvent {
  const OfflineSpeechEvent();
}

final class OfflineSpeechListening extends OfflineSpeechEvent {
  const OfflineSpeechListening();
}

final class OfflineSpeechProcessing extends OfflineSpeechEvent {
  const OfflineSpeechProcessing();
}

final class OfflineSpeechTranscript extends OfflineSpeechEvent {
  const OfflineSpeechTranscript({
    required this.text,
    required this.isFinal,
  });

  final String text;
  final bool isFinal;
}

final class OfflineSpeechErrorEvent extends OfflineSpeechEvent {
  const OfflineSpeechErrorEvent(this.failure);

  final OfflineSpeechFailure failure;
}

final class OfflineSpeechStopped extends OfflineSpeechEvent {
  const OfflineSpeechStopped();
}

/// Contract for strictly on-device offline speech-to-text dictation.
///
/// Implementations must NEVER fall back to network/cloud transcription.
abstract interface class OfflineSpeechService {
  Stream<OfflineSpeechEvent> get events;

  Future<OfflineSpeechAvailability> checkAvailability();

  Future<bool> requestPermission();

  Future<void> startListening({String? languageTag});

  Future<void> stopListening();

  Future<void> cancel();
}

/// Android implementation backed by `SpeechRecognizer.createOnDeviceSpeechRecognizer`
/// (Android 12 / API 31+) via `OfflineSpeechBridge.kt`.
class AndroidOfflineSpeechService implements OfflineSpeechService {
  AndroidOfflineSpeechService({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
  }) : _methodChannel =
           methodChannel ?? const MethodChannel(_methodChannelName),
       _eventChannel = eventChannel ?? const EventChannel(_eventChannelName);

  static const _methodChannelName = 'com.dayforge.dayforge/offline_speech';
  static const _eventChannelName =
      'com.dayforge.dayforge/offline_speech_events';

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;
  Stream<OfflineSpeechEvent>? _cachedStream;

  @override
  Stream<OfflineSpeechEvent> get events {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return const Stream<OfflineSpeechEvent>.empty();
    }
    return _cachedStream ??= _eventChannel
        .receiveBroadcastStream()
        .map(_decodeEvent)
        .where((event) => event != null)
        .cast<OfflineSpeechEvent>();
  }

  @override
  Future<OfflineSpeechAvailability> checkAvailability() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return const OfflineSpeechAvailability(
        status: OfflineSpeechStatus.unsupportedPlatform,
        message:
            'Offline on-device voice dictation is only available on supported '
            'Android devices. You can type your diary entry manually.',
      );
    }

    try {
      final result = await _methodChannel.invokeMapMethod<String, dynamic>(
        'checkAvailability',
      );
      final status = result?['status'] as String?;
      return switch (status) {
        'available' => const OfflineSpeechAvailability(
          status: OfflineSpeechStatus.available,
          message:
              'On-device offline speech recognition is ready. Audio is never '
              'saved or uploaded.',
        ),
        'permission_required' => const OfflineSpeechAvailability(
          status: OfflineSpeechStatus.permissionRequired,
          message:
              'Allow microphone access to dictate offline on this device. Audio '
              'is never saved or sent to external servers.',
        ),
        'unsupported_android' => const OfflineSpeechAvailability(
          status: OfflineSpeechStatus.unsupportedAndroid,
          message:
              'Guaranteed offline speech recognition requires Android 12 '
              '(API 31) or newer. DayForge will not fall back to cloud '
              'transcription — type your entry manually.',
        ),
        _ => const OfflineSpeechAvailability(
          status: OfflineSpeechStatus.noOnDeviceService,
          message:
              'No on-device offline speech engine is available on this device. '
              'DayForge will not use cloud transcription — install an offline '
              'speech pack in Android settings or type manually.',
        ),
      };
    } catch (_) {
      return const OfflineSpeechAvailability(
        status: OfflineSpeechStatus.noOnDeviceService,
        message:
            'Offline speech recognition could not be verified on this device. '
            'Voice input is disabled to protect your privacy.',
      );
    }
  }

  @override
  Future<bool> requestPermission() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return false;
    }
    try {
      final granted = await _methodChannel.invokeMethod<bool>(
        'requestPermission',
      );
      return granted ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> startListening({String? languageTag}) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      throw const OfflineSpeechException(
        'Offline voice dictation is unavailable on this platform.',
      );
    }
    try {
      await _methodChannel.invokeMethod<void>(
        'startListening',
        <String, dynamic>{'languageTag': ?languageTag},
      );
    } on PlatformException catch (error) {
      throw OfflineSpeechException(
        _userFacingMessage(error.code),
      );
    }
  }

  @override
  Future<void> stopListening() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _methodChannel.invokeMethod<void>('stopListening');
    } catch (_) {
      // Ignore teardown races.
    }
  }

  @override
  Future<void> cancel() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _methodChannel.invokeMethod<void>('cancel');
    } catch (_) {
      // Ignore teardown races.
    }
  }

  OfflineSpeechEvent? _decodeEvent(dynamic raw) {
    if (raw is! Map) return null;
    final type = raw['type'] as String?;
    return switch (type) {
      'listening' => const OfflineSpeechListening(),
      'processing' => const OfflineSpeechProcessing(),
      'stopped' => const OfflineSpeechStopped(),
      'result' => OfflineSpeechTranscript(
        text: (raw['text'] as String?) ?? '',
        isFinal: (raw['isFinal'] as bool?) ?? false,
      ),
      'error' => () {
        final code = (raw['code'] as String?) ?? 'recognition_failed';
        return OfflineSpeechErrorEvent(
          OfflineSpeechFailure(
            code: code,
            message: _userFacingMessage(code),
          ),
        );
      }(),
      _ => null,
    };
  }

  static String _userFacingMessage(String code) {
    return switch (code) {
      'unsupported_android' =>
        'Guaranteed offline speech recognition requires Android 12 or newer.',
      'no_on_device_service' =>
        'No offline on-device speech engine is available. DayForge will not '
            'use cloud transcription.',
      'permission_denied' =>
        'Microphone permission is required to use offline voice dictation.',
      'offline_model_missing' =>
        'Offline speech language model is missing. Download your language in '
            'Android Voice Input settings or type your entry manually.',
      'language_not_supported' =>
        'Your device language is not supported by the installed offline speech '
            'engine.',
      'no_match' => 'No speech was recognized. Tap the mic to try again.',
      'speech_timeout' => 'No speech detected. Tap the mic to try again.',
      'busy' => 'The speech engine is busy. Wait a moment and try again.',
      'audio_error' => 'Could not access the microphone. Check audio settings.',
      _ => 'Offline voice recognition failed. You can keep typing manually.',
    };
  }
}

/// Safe fallback implementation for non-Android previews (e.g. web preview).
class UnsupportedOfflineSpeechService implements OfflineSpeechService {
  const UnsupportedOfflineSpeechService();

  @override
  Stream<OfflineSpeechEvent> get events =>
      const Stream<OfflineSpeechEvent>.empty();

  @override
  Future<OfflineSpeechAvailability> checkAvailability() async {
    return const OfflineSpeechAvailability(
      status: OfflineSpeechStatus.unsupportedPlatform,
      message:
          'Offline on-device voice dictation is unavailable in this preview. '
          'Type your diary entry manually.',
    );
  }

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<void> startListening({String? languageTag}) async {
    throw const OfflineSpeechException(
      'Offline voice dictation is unavailable in this preview.',
    );
  }

  @override
  Future<void> stopListening() async {}

  @override
  Future<void> cancel() async {}
}

class OfflineSpeechException implements Exception {
  const OfflineSpeechException(this.message);

  final String message;

  @override
  String toString() => message;
}
