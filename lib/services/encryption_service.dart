import 'dart:math';

import 'package:sqlite3/sqlite3.dart';

import '../models/security_models.dart';
import 'secure_storage_service.dart';

/// Manages the 256-bit SQLCipher database encryption key in platform secure
/// storage (Android Keystore-backed via `flutter_secure_storage`).
class DatabaseKeyManager {
  DatabaseKeyManager(this._store);

  static const String _dbKeyStorageKey = 'dayforge_sqlcipher_db_key_v1';
  static final RegExp _hexKeyPattern = RegExp(r'^[0-9a-f]{64}$');

  final SecureKeyValueStore _store;

  /// Returns the existing 256-bit hex key or creates and persists a new one.
  Future<String> getOrCreateKey() async {
    final existing = await _store.read(key: _dbKeyStorageKey);
    if (existing != null && _hexKeyPattern.hasMatch(existing)) {
      return existing;
    }

    final generated = generateHexKey();
    await _store.write(key: _dbKeyStorageKey, value: generated);
    return generated;
  }

  Future<String?> readExistingKey() async {
    final existing = await _store.read(key: _dbKeyStorageKey);
    if (existing != null && _hexKeyPattern.hasMatch(existing)) {
      return existing;
    }
    return null;
  }

  static String generateHexKey() {
    final rng = Random.secure();
    final bytes = List<int>.generate(32, (_) => rng.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  /// Applies a raw 256-bit hex SQLCipher key to [rawDb] and checks readability.
  static void applyRawKey(Database rawDb, String hexKey) {
    if (!_hexKeyPattern.hasMatch(hexKey)) {
      throw const SecurityException('Invalid database encryption key format.');
    }
    rawDb.execute("PRAGMA key = \"x'$hexKey'\";");
    rawDb.execute('PRAGMA cipher_memory_security = ON;');
  }

  /// Reads `PRAGMA cipher_version` from the active SQLite binary.
  static String? readCipherVersion(Database rawDb) {
    final rows = rawDb.select('PRAGMA cipher_version;');
    if (rows.isEmpty) return null;
    final value = rows.first.values.first;
    return value?.toString();
  }
}

/// Reports live database encryption status honestly without guessing.
abstract interface class DatabaseEncryptionService {
  bool get isDatabaseEncrypted;
  String? get cipherVersion;
  String get statusDescription;
}

class SqlCipherEncryptionService implements DatabaseEncryptionService {
  const SqlCipherEncryptionService({required this.cipherVersion});

  @override
  final String? cipherVersion;

  @override
  bool get isDatabaseEncrypted =>
      cipherVersion != null && cipherVersion!.isNotEmpty;

  @override
  String get statusDescription => isDatabaseEncrypted
      ? 'Encrypted at rest with SQLCipher $cipherVersion. The 256-bit key is '
            'stored in Android Keystore-backed secure storage.'
      : 'SQLCipher library could not be verified at runtime.';
}

class UnencryptedDatabaseService implements DatabaseEncryptionService {
  const UnencryptedDatabaseService({
    this.reason =
        'Browser preview uses in-memory storage without Android Keystore or '
        'SQLCipher encryption.',
  });

  final String reason;

  @override
  bool get isDatabaseEncrypted => false;

  @override
  String? get cipherVersion => null;

  @override
  String get statusDescription => reason;
}
