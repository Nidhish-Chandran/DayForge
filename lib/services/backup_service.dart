import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../models/security_models.dart';
import 'database_migration_service.dart';
import 'encryption_service.dart';

/// Metadata stored in the authenticated header of a DayForge `.dfbk` backup.
class BackupMetadata {
  const BackupMetadata({
    required this.formatVersion,
    required this.appVersion,
    required this.schemaVersion,
    required this.createdAtIso,
    required this.kdf,
    required this.kdfMemoryKiB,
    required this.kdfIterations,
    required this.kdfParallelism,
    required this.cipher,
    required this.saltB64,
    required this.nonceB64,
  });

  final int formatVersion;
  final String appVersion;
  final int schemaVersion;
  final String createdAtIso;
  final String kdf;
  final int kdfMemoryKiB;
  final int kdfIterations;
  final int kdfParallelism;
  final String cipher;
  final String saltB64;
  final String nonceB64;

  Map<String, dynamic> toJson() => {
    'formatVersion': formatVersion,
    'appVersion': appVersion,
    'schemaVersion': schemaVersion,
    'createdAt': createdAtIso,
    'kdf': kdf,
    'kdfMemoryKiB': kdfMemoryKiB,
    'kdfIterations': kdfIterations,
    'kdfParallelism': kdfParallelism,
    'cipher': cipher,
    'saltB64': saltB64,
    'nonceB64': nonceB64,
  };

  static BackupMetadata fromJson(Map<String, dynamic> json) {
    return BackupMetadata(
      formatVersion: json['formatVersion'] as int,
      appVersion: json['appVersion'] as String,
      schemaVersion: json['schemaVersion'] as int,
      createdAtIso: json['createdAt'] as String,
      kdf: json['kdf'] as String,
      kdfMemoryKiB: json['kdfMemoryKiB'] as int,
      kdfIterations: json['kdfIterations'] as int,
      kdfParallelism: json['kdfParallelism'] as int,
      cipher: json['cipher'] as String,
      saltB64: json['saltB64'] as String,
      nonceB64: json['nonceB64'] as String,
    );
  }
}

/// Decrypted backup bundle awaiting validation and safe restore.
class DecryptedBackupPayload {
  const DecryptedBackupPayload({
    required this.metadata,
    required this.sqliteBytes,
  });

  final BackupMetadata metadata;
  final Uint8List sqliteBytes;
}

/// Contract for encrypted manual backup and restoration.
abstract interface class EncryptedBackupService {
  bool get isImplemented;

  Future<Uint8List> createEncryptedBackupBytes({
    required Uint8List plaintextSqliteBytes,
    required String password,
    required int schemaVersion,
    String appVersion,
  });

  Future<DecryptedBackupPayload> decryptAndVerifyBackup({
    required Uint8List backupBytes,
    required String password,
    required int maxSupportedSchemaVersion,
  });

  Future<Uint8List> exportEncryptedBackupFromFile({
    required File encryptedDbFile,
    required String dbHexKey,
    required Directory tempDirectory,
    required String password,
    required int schemaVersion,
  });

  Future<BackupMetadata> restoreEncryptedBackupIntoFile({
    required Uint8List backupBytes,
    required String password,
    required File activeEncryptedDbFile,
    required String dbHexKey,
    required Directory tempDirectory,
    required int maxSupportedSchemaVersion,
  });
}

/// Authenticated encrypted backup format (`DFBK`):
/// - Bytes 0..3: ASCII magic `DFBK`
/// - Bytes 4..7: big-endian uint32 metadata length
/// - Metadata JSON bytes (passed as AES-256-GCM AAD)
/// - Remaining bytes: ciphertext || 16-byte GCM authentication tag
///
/// Uses **Argon2id** (unique random 16-byte salt) + **AES-256-GCM** (unique
/// random 12-byte nonce). Passwords are never stored or logged.
class DayForgeBackupService implements EncryptedBackupService {
  const DayForgeBackupService({
    this.memoryKiB = 19456,
    this.iterations = 2,
    this.parallelism = 1,
  });

  static const int currentFormatVersion = 1;
  static const int minPasswordLength = 6;
  static const List<int> magicBytes = [0x44, 0x46, 0x42, 0x4B]; // 'DFBK'
  static const int _gcmTagLength = 16;

  final int memoryKiB;
  final int iterations;
  final int parallelism;

  @override
  bool get isImplemented => true;

  @override
  Future<Uint8List> createEncryptedBackupBytes({
    required Uint8List plaintextSqliteBytes,
    required String password,
    required int schemaVersion,
    String appVersion = '1.0.0',
  }) async {
    if (password.length < minPasswordLength) {
      throw const SecurityException(
        'Backup password must be at least $minPasswordLength characters.',
      );
    }

    final salt = _randomBytes(16);
    final nonce = _randomBytes(12);
    final metadata = BackupMetadata(
      formatVersion: currentFormatVersion,
      appVersion: appVersion,
      schemaVersion: schemaVersion,
      createdAtIso: DateTime.now().toUtc().toIso8601String(),
      kdf: 'argon2id',
      kdfMemoryKiB: memoryKiB,
      kdfIterations: iterations,
      kdfParallelism: parallelism,
      cipher: 'aes-256-gcm',
      saltB64: base64Encode(salt),
      nonceB64: base64Encode(nonce),
    );
    final metadataBytes = utf8.encode(jsonEncode(metadata.toJson()));

    final key = await _deriveKey(
      password: password,
      salt: salt,
      memoryKiB: memoryKiB,
      iterations: iterations,
      parallelism: parallelism,
    );

    final aesGcm = AesGcm.with256bits();
    final secretBox = await aesGcm.encrypt(
      plaintextSqliteBytes,
      secretKey: key,
      nonce: nonce,
      aad: metadataBytes,
    );

    final builder = BytesBuilder(copy: false);
    builder.add(magicBytes);
    final lengthBytes = ByteData(4)..setUint32(0, metadataBytes.length, Endian.big);
    builder.add(lengthBytes.buffer.asUint8List());
    builder.add(metadataBytes);
    builder.add(secretBox.cipherText);
    builder.add(secretBox.mac.bytes);
    return builder.takeBytes();
  }

  @override
  Future<DecryptedBackupPayload> decryptAndVerifyBackup({
    required Uint8List backupBytes,
    required String password,
    required int maxSupportedSchemaVersion,
  }) async {
    if (backupBytes.length < 8 + _gcmTagLength) {
      throw const SecurityException('Invalid or truncated backup file.');
    }
    for (var i = 0; i < magicBytes.length; i++) {
      if (backupBytes[i] != magicBytes[i]) {
        throw const SecurityException('Unrecognized backup file format.');
      }
    }

    final lengthData = ByteData.sublistView(backupBytes, 4, 8);
    final metadataLength = lengthData.getUint32(0, Endian.big);
    final metadataEnd = 8 + metadataLength;
    if (metadataLength == 0 ||
        metadataEnd + _gcmTagLength > backupBytes.length) {
      throw const SecurityException('Corrupted backup metadata header.');
    }

    final metadataBytes = backupBytes.sublist(8, metadataEnd);
    final BackupMetadata metadata;
    try {
      final decoded = jsonDecode(utf8.decode(metadataBytes));
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Metadata must be a JSON object.');
      }
      metadata = BackupMetadata.fromJson(decoded);
    } catch (_) {
      throw const SecurityException('Corrupted backup metadata.');
    }

    if (metadata.formatVersion != currentFormatVersion) {
      throw SecurityException(
        'Unsupported backup format version: ${metadata.formatVersion}.',
      );
    }
    if (metadata.kdf != 'argon2id' || metadata.cipher != 'aes-256-gcm') {
      throw const SecurityException('Unsupported backup encryption algorithm.');
    }
    if (metadata.schemaVersion > maxSupportedSchemaVersion) {
      throw SecurityException(
        'Backup schema version (${metadata.schemaVersion}) is newer than this '
        'app supports ($maxSupportedSchemaVersion).',
      );
    }

    final salt = base64Decode(metadata.saltB64);
    final nonce = base64Decode(metadata.nonceB64);
    final payloadWithTag = backupBytes.sublist(metadataEnd);
    final cipherText = payloadWithTag.sublist(
      0,
      payloadWithTag.length - _gcmTagLength,
    );
    final macBytes = payloadWithTag.sublist(
      payloadWithTag.length - _gcmTagLength,
    );

    final key = await _deriveKey(
      password: password,
      salt: salt,
      memoryKiB: metadata.kdfMemoryKiB,
      iterations: metadata.kdfIterations,
      parallelism: metadata.kdfParallelism,
    );

    try {
      final aesGcm = AesGcm.with256bits();
      final clearBytes = await aesGcm.decrypt(
        SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes)),
        secretKey: key,
        aad: metadataBytes,
      );
      return DecryptedBackupPayload(
        metadata: metadata,
        sqliteBytes: Uint8List.fromList(clearBytes),
      );
    } on SecretBoxAuthenticationError {
      throw const SecurityException(
        'Incorrect backup password or corrupted backup file.',
      );
    }
  }

  @override
  Future<Uint8List> exportEncryptedBackupFromFile({
    required File encryptedDbFile,
    required String dbHexKey,
    required Directory tempDirectory,
    required String password,
    required int schemaVersion,
  }) async {
    final tempPlain = File(
      p.join(
        tempDirectory.path,
        'df_export_${DateTime.now().microsecondsSinceEpoch}.tmp',
      ),
    );
    try {
      DatabaseMigrationService.exportEncryptedToPlaintext(
        encryptedFile: encryptedDbFile,
        hexKey: dbHexKey,
        outputPlaintextFile: tempPlain,
      );
      final bytes = await tempPlain.readAsBytes();
      return await createEncryptedBackupBytes(
        plaintextSqliteBytes: bytes,
        password: password,
        schemaVersion: schemaVersion,
      );
    } finally {
      if (await tempPlain.exists()) {
        await tempPlain.delete();
      }
    }
  }

  @override
  Future<BackupMetadata> restoreEncryptedBackupIntoFile({
    required Uint8List backupBytes,
    required String password,
    required File activeEncryptedDbFile,
    required String dbHexKey,
    required Directory tempDirectory,
    required int maxSupportedSchemaVersion,
  }) async {
    final decrypted = await decryptAndVerifyBackup(
      backupBytes: backupBytes,
      password: password,
      maxSupportedSchemaVersion: maxSupportedSchemaVersion,
    );

    final stamp = DateTime.now().microsecondsSinceEpoch;
    final tempPlain = File(p.join(tempDirectory.path, 'df_restore_$stamp.tmp'));
    final tempEncrypted = File('${activeEncryptedDbFile.path}.restore_tmp');
    final safetyCopy = File('${activeEncryptedDbFile.path}.pre_restore');

    try {
      await tempPlain.writeAsBytes(decrypted.sqliteBytes, flush: true);
      _validateRestoredPlaintextDatabase(tempPlain);

      // Re-encrypt into a verified temp SQLCipher file before touching live DB.
      await DatabaseMigrationService.migratePlaintextToEncrypted(
        plaintextFile: tempPlain,
        encryptedFile: tempEncrypted,
        hexKey: dbHexKey,
        deleteSourceAfterVerify: false,
      );

      if (await safetyCopy.exists()) {
        await safetyCopy.delete();
      }
      if (await activeEncryptedDbFile.exists()) {
        await activeEncryptedDbFile.copy(safetyCopy.path);
      }

      if (await activeEncryptedDbFile.exists()) {
        await activeEncryptedDbFile.delete();
      }
      await tempEncrypted.rename(activeEncryptedDbFile.path);

      // Confirm final file unlocks cleanly with stored key.
      final verifyDb = sqlite3.open(activeEncryptedDbFile.path);
      try {
        DatabaseKeyManager.applyRawKey(verifyDb, dbHexKey);
        final check = verifyDb.select('PRAGMA integrity_check;');
        if (check.isEmpty || check.first.values.first != 'ok') {
          throw const SecurityException('Restored DB integrity check failed.');
        }
      } finally {
        verifyDb.close();
      }

      if (await safetyCopy.exists()) {
        await safetyCopy.delete();
      }

      return decrypted.metadata;
    } catch (error) {
      // Restore safety copy if live DB swap failed midway.
      if (await safetyCopy.exists() && !await activeEncryptedDbFile.exists()) {
        await safetyCopy.copy(activeEncryptedDbFile.path);
      }
      if (error is SecurityException) rethrow;
      throw SecurityException('Restore failed safely; existing data kept: $error');
    } finally {
      if (await tempPlain.exists()) {
        await tempPlain.delete();
      }
      if (await tempEncrypted.exists()) {
        await tempEncrypted.delete();
      }
    }
  }

  void _validateRestoredPlaintextDatabase(File file) {
    final db = sqlite3.open(file.path);
    try {
      final integrity = db.select('PRAGMA integrity_check;');
      if (integrity.isEmpty || integrity.first.values.first != 'ok') {
        throw const SecurityException('Backup SQLite integrity check failed.');
      }
      db.execute('PRAGMA foreign_keys = ON;');
      final fkIssues = db.select('PRAGMA foreign_key_check;');
      if (fkIssues.isNotEmpty) {
        throw const SecurityException(
          'Backup contains foreign-key integrity errors.',
        );
      }
      final tables = db
          .select("SELECT name FROM sqlite_master WHERE type='table';")
          .map((r) => r['name'] as String)
          .toSet();
      const requiredTables = {'app_settings', 'habits', 'tasks'};
      if (!requiredTables.every(tables.contains)) {
        throw const SecurityException(
          'Backup does not contain required DayForge tables.',
        );
      }
    } finally {
      db.close();
    }
  }

  Future<SecretKey> _deriveKey({
    required String password,
    required List<int> salt,
    required int memoryKiB,
    required int iterations,
    required int parallelism,
  }) {
    final argon2 = Argon2id(
      memory: memoryKiB,
      iterations: iterations,
      parallelism: parallelism,
      hashLength: 32,
    );
    return argon2.deriveKeyFromPassword(password: password, nonce: salt);
  }

  List<int> _randomBytes(int length) {
    final rng = Random.secure();
    return List<int>.generate(length, (_) => rng.nextInt(256));
  }
}

/// Honest fallback used solely in the browser preview entrypoint.
class UnsupportedWebBackupService implements EncryptedBackupService {
  const UnsupportedWebBackupService();

  @override
  bool get isImplemented => false;

  @override
  Future<Uint8List> createEncryptedBackupBytes({
    required Uint8List plaintextSqliteBytes,
    required String password,
    required int schemaVersion,
    String appVersion = '1.0.0',
  }) => throw const SecurityException(
    'Encrypted SQLite backup is not supported in browser preview.',
  );

  @override
  Future<DecryptedBackupPayload> decryptAndVerifyBackup({
    required Uint8List backupBytes,
    required String password,
    required int maxSupportedSchemaVersion,
  }) => throw const SecurityException(
    'Encrypted backup restore is not supported in browser preview.',
  );

  @override
  Future<Uint8List> exportEncryptedBackupFromFile({
    required File encryptedDbFile,
    required String dbHexKey,
    required Directory tempDirectory,
    required String password,
    required int schemaVersion,
  }) => throw const SecurityException(
    'Encrypted SQLite backup is not supported in browser preview.',
  );

  @override
  Future<BackupMetadata> restoreEncryptedBackupIntoFile({
    required Uint8List backupBytes,
    required String password,
    required File activeEncryptedDbFile,
    required String dbHexKey,
    required Directory tempDirectory,
    required int maxSupportedSchemaVersion,
  }) => throw const SecurityException(
    'Encrypted backup restore is not supported in browser preview.',
  );
}
