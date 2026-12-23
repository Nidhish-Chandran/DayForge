import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../models/security_models.dart';
import 'encryption_service.dart';

/// Safely migrates an existing plaintext DayForge SQLite file to a verified
/// SQLCipher-encrypted database file.
///
/// Guarantees:
/// - Never overwrites or deletes the plaintext file until the encrypted file
///   passes `PRAGMA integrity_check`, `PRAGMA foreign_key_check`, and exact
///   per-table row-count verification.
/// - Cleans up stale `.tmp` files left by interrupted migrations.
class DatabaseMigrationService {
  DatabaseMigrationService._();

  static const String legacyPlaintextName = 'dayforge.sqlite';
  static const String encryptedFileName = 'dayforge_encrypted.sqlite';

  static final List<int> _sqliteMagic = 'SQLite format 3\u0000'.codeUnits;

  static Future<bool> hasPlaintextHeader(File file) async {
    if (!await file.exists()) return false;
    final length = await file.length();
    if (length < _sqliteMagic.length) return false;
    final raf = await file.open();
    try {
      final header = await raf.read(_sqliteMagic.length);
      if (header.length != _sqliteMagic.length) return false;
      for (var i = 0; i < _sqliteMagic.length; i++) {
        if (header[i] != _sqliteMagic[i]) return false;
      }
      return true;
    } finally {
      await raf.close();
    }
  }

  /// Prepares and returns the verified encrypted database [File] inside [directory].
  static Future<File> prepareEncryptedDatabase({
    required Directory directory,
    required String hexKey,
  }) async {
    final encryptedFile = File(p.join(directory.path, encryptedFileName));
    final legacyFile = File(p.join(directory.path, legacyPlaintextName));
    final tempFile = File(p.join(directory.path, '$encryptedFileName.tmp'));

    // Clean up any partial migration output left behind by a crash.
    if (await tempFile.exists()) {
      await tempFile.delete();
    }

    if (await encryptedFile.exists()) {
      // Verify the encrypted file is actually encrypted and readable with key.
      _verifyReadableWithKey(encryptedFile, hexKey);
      // If a legacy plaintext copy was left after a crash right before delete,
      // remove it only after confirming the encrypted copy is valid.
      if (await legacyFile.exists()) {
        await legacyFile.delete();
      }
      return encryptedFile;
    }

    if (await legacyFile.exists() && await hasPlaintextHeader(legacyFile)) {
      await migratePlaintextToEncrypted(
        plaintextFile: legacyFile,
        encryptedFile: encryptedFile,
        hexKey: hexKey,
        deleteSourceAfterVerify: true,
      );
      return encryptedFile;
    }

    return encryptedFile;
  }

  /// Exports [plaintextFile] into a verified SQLCipher file at [encryptedFile].
  static Future<void> migratePlaintextToEncrypted({
    required File plaintextFile,
    required File encryptedFile,
    required String hexKey,
    bool deleteSourceAfterVerify = false,
  }) async {
    final tempFile = File('${encryptedFile.path}.tmp');
    if (await tempFile.exists()) {
      await tempFile.delete();
    }

    final expectedCounts = <String, int>{};
    int sourceUserVersion = 0;

    final sourceDb = sqlite3.open(plaintextFile.path);
    try {
      final cipherVersion = DatabaseKeyManager.readCipherVersion(sourceDb);
      if (cipherVersion == null || cipherVersion.isEmpty) {
        throw const SecurityException(
          'SQLCipher is unavailable in the active SQLite build.',
        );
      }

      sourceUserVersion =
          sourceDb.select('PRAGMA user_version;').first.values.first as int? ??
          0;
      final tables = sourceDb.select(
        "SELECT name FROM sqlite_master "
        "WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name;",
      );
      for (final row in tables) {
        final name = row['name'] as String;
        final escapedName = name.replaceAll('"', '""');
        final count = sourceDb
            .select('SELECT COUNT(*) AS c FROM "$escapedName";')
            .first['c'] as int;
        expectedCounts[name] = count;
      }

      final escapedTempPath = tempFile.path.replaceAll("'", "''");
      sourceDb.execute(
        "ATTACH DATABASE '$escapedTempPath' AS encrypted KEY \"x'$hexKey'\";",
      );
      try {
        sourceDb.execute("SELECT sqlcipher_export('encrypted');");
        sourceDb.execute('PRAGMA encrypted.user_version = $sourceUserVersion;');
      } finally {
        sourceDb.execute('DETACH DATABASE encrypted;');
      }
    } catch (error) {
      if (await tempFile.exists()) {
        await tempFile.delete();
      }
      if (error is SecurityException) rethrow;
      throw SecurityException('Database encryption migration failed: $error');
    } finally {
      sourceDb.close();
    }

    // Verify encrypted temp file independently before promoting it.
    try {
      _verifyEncryptedIntegrityAndCounts(
        file: tempFile,
        hexKey: hexKey,
        expectedCounts: expectedCounts,
        expectedUserVersion: sourceUserVersion,
      );
      if (await encryptedFile.exists()) {
        await encryptedFile.delete();
      }
      await tempFile.rename(encryptedFile.path);
      _verifyReadableWithKey(encryptedFile, hexKey);
      if (deleteSourceAfterVerify && await plaintextFile.exists()) {
        await plaintextFile.delete();
      }
    } catch (error) {
      if (await tempFile.exists()) {
        await tempFile.delete();
      }
      if (error is SecurityException) rethrow;
      throw SecurityException('Encrypted database verification failed: $error');
    }
  }

  /// Exports a SQLCipher-encrypted file into a temporary plaintext snapshot
  /// file for backup encryption. Caller MUST delete [outputPlaintextFile] right
  /// after encrypting its bytes in memory.
  static void exportEncryptedToPlaintext({
    required File encryptedFile,
    required String hexKey,
    required File outputPlaintextFile,
  }) {
    if (outputPlaintextFile.existsSync()) {
      outputPlaintextFile.deleteSync();
    }
    final db = sqlite3.open(encryptedFile.path);
    try {
      DatabaseKeyManager.applyRawKey(db, hexKey);
      final userVersion =
          db.select('PRAGMA user_version;').first.values.first as int? ?? 0;
      final escapedOut = outputPlaintextFile.path.replaceAll("'", "''");
      db.execute("ATTACH DATABASE '$escapedOut' AS plaintext KEY '';");
      try {
        db.execute("SELECT sqlcipher_export('plaintext');");
        db.execute('PRAGMA plaintext.user_version = $userVersion;');
      } finally {
        db.execute('DETACH DATABASE plaintext;');
      }
    } finally {
      db.close();
    }
  }

  static void _verifyReadableWithKey(File file, String hexKey) {
    final db = sqlite3.open(file.path);
    try {
      DatabaseKeyManager.applyRawKey(db, hexKey);
      final integrity = db.select('PRAGMA integrity_check;');
      if (integrity.isEmpty || integrity.first.values.first != 'ok') {
        throw const SecurityException('Encrypted database integrity check failed.');
      }
    } catch (error) {
      if (error is SecurityException) rethrow;
      throw const SecurityException(
        'Unable to unlock encrypted database with stored key.',
      );
    } finally {
      db.close();
    }
  }

  static void _verifyEncryptedIntegrityAndCounts({
    required File file,
    required String hexKey,
    required Map<String, int> expectedCounts,
    required int expectedUserVersion,
  }) {
    if (hasPlaintextHeaderSync(file)) {
      throw const SecurityException(
        'Migration output unexpectedly contains a plaintext SQLite header.',
      );
    }

    final db = sqlite3.open(file.path);
    try {
      DatabaseKeyManager.applyRawKey(db, hexKey);
      final integrity = db.select('PRAGMA integrity_check;');
      if (integrity.isEmpty || integrity.first.values.first != 'ok') {
        throw const SecurityException('Encrypted DB integrity check failed.');
      }

      db.execute('PRAGMA foreign_keys = ON;');
      final fkViolations = db.select('PRAGMA foreign_key_check;');
      if (fkViolations.isNotEmpty) {
        throw const SecurityException('Encrypted DB foreign-key check failed.');
      }

      final actualVersion =
          db.select('PRAGMA user_version;').first.values.first as int? ?? 0;
      if (actualVersion != expectedUserVersion) {
        throw SecurityException(
          'Encrypted DB schema version mismatch: expected $expectedUserVersion, '
          'got $actualVersion.',
        );
      }

      for (final entry in expectedCounts.entries) {
        final escapedName = entry.key.replaceAll('"', '""');
        final actualCount = db
            .select('SELECT COUNT(*) AS c FROM "$escapedName";')
            .first['c'] as int;
        if (actualCount != entry.value) {
          throw SecurityException(
            'Row count mismatch on table "${entry.key}": expected '
            '${entry.value}, got $actualCount.',
          );
        }
      }
    } finally {
      db.close();
    }
  }

  static bool hasPlaintextHeaderSync(File file) {
    if (!file.existsSync()) return false;
    final raf = file.openSync();
    try {
      final header = raf.readSync(_sqliteMagic.length);
      if (header.length != _sqliteMagic.length) return false;
      for (var i = 0; i < _sqliteMagic.length; i++) {
        if (header[i] != _sqliteMagic[i]) return false;
      }
      return true;
    } finally {
      raf.closeSync();
    }
  }
}
