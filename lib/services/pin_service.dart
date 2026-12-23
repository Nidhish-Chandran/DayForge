import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

import '../models/security_models.dart';
import 'secure_storage_service.dart';

/// Application PIN lock service using **Argon2id** (RFC 9106) with unique random
/// per-PIN salts, constant-time hash comparison, and persisted failed-attempt
/// throttling.
///
/// Recovery policy: DayForge intentionally provides NO insecure PIN-reset
/// shortcut. If a user forgets their PIN, they must clear app storage /
/// reinstall and restore from an encrypted manual backup.
class PinService {
  PinService(
    this._store, {
    this.memoryKiB = 19456,
    this.iterations = 2,
    this.parallelism = 1,
  });

  static const String _verifierKey = 'dayforge_pin_verifier_v1';
  static const String _failedAttemptsKey = 'dayforge_pin_failed_attempts';
  static const String _lockedUntilKey = 'dayforge_pin_locked_until_ms';

  static const int minPinLength = 4;
  static const int maxPinLength = 8;

  final SecureKeyValueStore _store;
  final int memoryKiB;
  final int iterations;
  final int parallelism;

  static final RegExp _numericPattern = RegExp(r'^\d+$');

  String? validatePinFormat(String pin) {
    if (pin.length < minPinLength || pin.length > maxPinLength) {
      return 'PIN must be between $minPinLength and $maxPinLength digits.';
    }
    if (!_numericPattern.hasMatch(pin)) {
      return 'PIN must contain digits only.';
    }
    return null;
  }

  Future<bool> isPinEnabled() async {
    final raw = await _store.read(key: _verifierKey);
    return raw != null && raw.isNotEmpty;
  }

  Future<void> setPin(String pin) async {
    final error = validatePinFormat(pin);
    if (error != null) {
      throw SecurityException(error);
    }

    final salt = _randomBytes(16);
    final hash = await _deriveHash(
      pin: pin,
      salt: salt,
      memoryKiB: memoryKiB,
      iterations: iterations,
      parallelism: parallelism,
    );

    final payload = jsonEncode({
      'version': 1,
      'algorithm': 'argon2id',
      'memoryKiB': memoryKiB,
      'iterations': iterations,
      'parallelism': parallelism,
      'saltB64': base64Encode(salt),
      'hashB64': base64Encode(hash),
    });

    await _store.write(key: _verifierKey, value: payload);
    await _resetThrottling();
  }

  Future<DateTime?> getLockedUntil({DateTime? nowOverride}) async {
    final raw = await _store.read(key: _lockedUntilKey);
    if (raw == null) return null;
    final millis = int.tryParse(raw);
    if (millis == null) return null;
    final lockedUntil = DateTime.fromMillisecondsSinceEpoch(millis);
    final now = nowOverride ?? DateTime.now();
    return lockedUntil.isAfter(now) ? lockedUntil : null;
  }

  Future<int> getFailedAttempts() async {
    final raw = await _store.read(key: _failedAttemptsKey);
    return int.tryParse(raw ?? '') ?? 0;
  }

  Future<PinVerificationResult> verifyPin(
    String pin, {
    DateTime? nowOverride,
  }) async {
    final now = nowOverride ?? DateTime.now();
    final currentLockout = await getLockedUntil(nowOverride: now);
    if (currentLockout != null) {
      final attempts = await getFailedAttempts();
      final waitSeconds = currentLockout.difference(now).inSeconds.clamp(1, 3600);
      return PinVerificationResult(
        success: false,
        failedAttempts: attempts,
        lockedUntil: currentLockout,
        message: 'Too many failed attempts. Try again in ${waitSeconds}s.',
      );
    }

    final raw = await _store.read(key: _verifierKey);
    if (raw == null || raw.isEmpty) {
      return const PinVerificationResult(
        success: false,
        failedAttempts: 0,
        message: 'PIN protection is not enabled.',
      );
    }

    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final salt = base64Decode(decoded['saltB64'] as String);
    final expectedHash = base64Decode(decoded['hashB64'] as String);
    final memoryKiB = decoded['memoryKiB'] as int? ?? this.memoryKiB;
    final iterations = decoded['iterations'] as int? ?? this.iterations;
    final parallelism = decoded['parallelism'] as int? ?? this.parallelism;

    final candidateHash = await _deriveHash(
      pin: pin,
      salt: salt,
      memoryKiB: memoryKiB,
      iterations: iterations,
      parallelism: parallelism,
    );

    if (_constantTimeEquals(candidateHash, expectedHash)) {
      await _resetThrottling();
      return const PinVerificationResult(
        success: true,
        failedAttempts: 0,
      );
    }

    final nextAttempts = (await getFailedAttempts()) + 1;
    await _store.write(key: _failedAttemptsKey, value: '$nextAttempts');

    final lockoutDuration = _lockoutDurationForAttempts(nextAttempts);
    DateTime? lockedUntil;
    String message;
    if (lockoutDuration > Duration.zero) {
      lockedUntil = now.add(lockoutDuration);
      await _store.write(
        key: _lockedUntilKey,
        value: '${lockedUntil.millisecondsSinceEpoch}',
      );
      message =
          'Incorrect PIN. Locked for ${lockoutDuration.inSeconds} seconds.';
    } else {
      final remaining = 5 - nextAttempts;
      message = 'Incorrect PIN. $remaining attempt(s) before temporary lockout.';
    }

    return PinVerificationResult(
      success: false,
      failedAttempts: nextAttempts,
      lockedUntil: lockedUntil,
      message: message,
    );
  }

  Future<PinVerificationResult> changePin({
    required String currentPin,
    required String newPin,
    DateTime? nowOverride,
  }) async {
    final check = await verifyPin(currentPin, nowOverride: nowOverride);
    if (!check.success) return check;
    await setPin(newPin);
    return const PinVerificationResult(success: true, failedAttempts: 0);
  }

  Future<PinVerificationResult> disablePin({
    required String currentPin,
    DateTime? nowOverride,
  }) async {
    final check = await verifyPin(currentPin, nowOverride: nowOverride);
    if (!check.success) return check;
    await _store.delete(key: _verifierKey);
    await _resetThrottling();
    return const PinVerificationResult(success: true, failedAttempts: 0);
  }

  Future<void> _resetThrottling() async {
    await _store.delete(key: _failedAttemptsKey);
    await _store.delete(key: _lockedUntilKey);
  }

  Duration _lockoutDurationForAttempts(int attempts) {
    if (attempts < 5) return Duration.zero;
    if (attempts == 5) return const Duration(seconds: 30);
    if (attempts == 6) return const Duration(seconds: 60);
    if (attempts == 7) return const Duration(seconds: 120);
    return const Duration(seconds: 300);
  }

  Future<List<int>> _deriveHash({
    required String pin,
    required List<int> salt,
    required int memoryKiB,
    required int iterations,
    required int parallelism,
  }) async {
    final algorithm = Argon2id(
      memory: memoryKiB,
      iterations: iterations,
      parallelism: parallelism,
      hashLength: 32,
    );
    final key = await algorithm.deriveKeyFromPassword(
      password: pin,
      nonce: salt,
    );
    return key.extractBytes();
  }

  List<int> _randomBytes(int length) {
    final rng = Random.secure();
    return List<int>.generate(length, (_) => rng.nextInt(256));
  }

  bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
