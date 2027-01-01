import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../models/diary_models.dart';

/// Encrypted local repository for personal diary entries.
///
/// Privacy rules:
/// - Queries execute strictly against the local SQLCipher-encrypted database.
/// - Entry titles, content, and search queries are never logged.
/// - Deletions execute immediate `DELETE` statements on the database row.
class DiaryRepository {
  DiaryRepository(this._database);

  final AppDatabase _database;

  /// Watches all diary entries in reverse chronological order, optionally
  /// filtered locally by [query] against both title and content.
  Stream<List<DiaryEntry>> watchEntries({String query = ''}) {
    final trimmed = query.trim().toLowerCase();
    if (trimmed.isEmpty) {
      final select = _database.select(_database.diaryEntries)
        ..orderBy([
          (t) => OrderingTerm.desc(t.createdAt),
          (t) => OrderingTerm.desc(t.id),
        ]);
      return select.watch().map((rows) => rows.map(_mapRow).toList());
    }

    final pattern = '%${_escapeLikePattern(trimmed)}%';
    return _database
        .customSelect(
          'SELECT id, title, content, mood, created_at, updated_at '
          'FROM diary_entries '
          "WHERE LOWER(title) LIKE ? ESCAPE '\\' "
          "OR LOWER(content) LIKE ? ESCAPE '\\' "
          'ORDER BY created_at DESC, id DESC',
          variables: [Variable<String>(pattern), Variable<String>(pattern)],
          readsFrom: {_database.diaryEntries},
        )
        .watch()
        .map(
          (rows) => rows.map((row) {
            final mapped = _database.diaryEntries.map(row.data);
            return _mapRow(mapped);
          }).toList(),
        );
  }

  /// Watches a single diary entry by [id].
  Stream<DiaryEntry?> watchEntryById(int id) {
    final query = _database.select(_database.diaryEntries)
      ..where((t) => t.id.equals(id));
    return query.watchSingleOrNull().map((row) => row == null ? null : _mapRow(row));
  }

  /// Fetches all entries (newest first) for tests or offline checks.
  Future<List<DiaryEntry>> getAllEntries() async {
    final rows = await (_database.select(_database.diaryEntries)
          ..orderBy([
            (t) => OrderingTerm.desc(t.createdAt),
            (t) => OrderingTerm.desc(t.id),
          ]))
        .get();
    return rows.map(_mapRow).toList();
  }

  /// Creates a new personal diary entry and returns its database ID.
  Future<int> createEntry(DiaryDraft draft, {DateTime? now}) async {
    final content = draft.content.trimRight();
    final explicitTitle = draft.title.trim();
    if (explicitTitle.isEmpty && content.trim().isEmpty) {
      throw ArgumentError('Write a few words or add a title before saving.');
    }

    final title = DiaryTitleGenerator.deriveTitle(
      title: explicitTitle,
      content: content,
    );
    final timestamp = now ?? DateTime.now();

    return _database.into(_database.diaryEntries).insert(
      DiaryEntriesCompanion.insert(
        title: title,
        content: content,
        mood: Value(draft.mood?.storageValue),
        createdAt: Value(timestamp),
        updatedAt: Value(timestamp),
      ),
    );
  }

  /// Updates an existing diary entry and refreshes its `updatedAt` timestamp.
  Future<bool> updateEntry({
    required int id,
    required DiaryDraft draft,
    DateTime? now,
  }) async {
    final content = draft.content.trimRight();
    final explicitTitle = draft.title.trim();
    if (explicitTitle.isEmpty && content.trim().isEmpty) {
      throw ArgumentError('A diary entry cannot be completely empty.');
    }

    final title = DiaryTitleGenerator.deriveTitle(
      title: explicitTitle,
      content: content,
    );
    final timestamp = now ?? DateTime.now();

    final affected = await (_database.update(_database.diaryEntries)
          ..where((t) => t.id.equals(id)))
        .write(
      DiaryEntriesCompanion(
        title: Value(title),
        content: Value(content),
        mood: Value(draft.mood?.storageValue),
        updatedAt: Value(timestamp),
      ),
    );
    return affected > 0;
  }

  /// Permanently removes a diary entry from the encrypted database.
  Future<bool> deleteEntry(int id) async {
    final deleted = await (_database.delete(_database.diaryEntries)
          ..where((t) => t.id.equals(id)))
        .go();
    return deleted > 0;
  }

  static String _escapeLikePattern(String input) {
    return input
        .replaceAll('\\', '\\\\')
        .replaceAll('%', '\\%')
        .replaceAll('_', '\\_');
  }

  DiaryEntry _mapRow(DiaryEntryRow row) {
    return DiaryEntry(
      id: row.id,
      title: row.title,
      content: row.content,
      mood: DiaryMood.fromStorage(row.mood),
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
    );
  }
}
