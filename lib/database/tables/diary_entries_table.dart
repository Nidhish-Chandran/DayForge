import 'package:drift/drift.dart';

/// Encrypted personal diary notes table (added in schema version 5).
///
/// Stored exclusively inside DayForge's SQLCipher-encrypted SQLite database.
/// Never replicated to SharedPreferences, plaintext files, or remote services.
@DataClassName('DiaryEntryRow')
class DiaryEntries extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text().withLength(min: 1, max: 160)();
  TextColumn get content => text()();

  /// Optional mood storage value (e.g. `'happy'`, `'calm'`, `'grateful'`).
  TextColumn get mood => text().nullable()();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}
