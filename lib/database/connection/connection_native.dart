import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';

import '../../services/database_migration_service.dart';
import '../../services/encryption_service.dart';
import '../../services/secure_storage_service.dart';

/// Opens the persistent SQLCipher-encrypted SQLite database on native platforms
/// (Android). Automatically migrates any legacy plaintext `dayforge.sqlite`
/// safely via [DatabaseMigrationService].
LazyDatabase openDatabaseConnection() {
  return LazyDatabase(() async {
    final directory = await getApplicationDocumentsDirectory();
    final keyManager = DatabaseKeyManager(SecureStorageService());
    final hexKey = await keyManager.getOrCreateKey();

    final encryptedFile = await DatabaseMigrationService.prepareEncryptedDatabase(
      directory: directory,
      hexKey: hexKey,
    );

    return NativeDatabase.createInBackground(
      encryptedFile,
      setup: (rawDb) {
        DatabaseKeyManager.applyRawKey(rawDb, hexKey);
      },
    );
  });
}
