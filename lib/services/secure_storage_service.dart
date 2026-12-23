import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Abstraction for Keystore-backed key-value storage so PIN, key-management,
/// and biometric services are cleanly unit-testable.
abstract interface class SecureKeyValueStore {
  Future<void> write({required String key, required String value});
  Future<String?> read({required String key});
  Future<void> delete({required String key});
}

/// Wrapper around platform-encrypted key-value storage (`flutter_secure_storage`).
///
/// Used on Android to protect the SQLCipher database key, salted Argon2id PIN
/// verifier, throttling state, and biometric preferences.
class SecureStorageService implements SecureKeyValueStore {
  SecureStorageService([FlutterSecureStorage? storage])
    : _storage = storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions.defaultOptions,
          );

  final FlutterSecureStorage _storage;

  @override
  Future<void> write({required String key, required String value}) {
    return _storage.write(key: key, value: value);
  }

  @override
  Future<String?> read({required String key}) {
    return _storage.read(key: key);
  }

  @override
  Future<void> delete({required String key}) {
    return _storage.delete(key: key);
  }
}

/// In-memory store strictly for automated tests and non-persistent browser preview.
class InMemorySecureKeyValueStore implements SecureKeyValueStore {
  final Map<String, String> _data = {};

  @override
  Future<void> write({required String key, required String value}) async {
    _data[key] = value;
  }

  @override
  Future<String?> read({required String key}) async => _data[key];

  @override
  Future<void> delete({required String key}) async {
    _data.remove(key);
  }
}
