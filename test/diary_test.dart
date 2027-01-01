import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sqlite;

import 'package:dayforge/app.dart';
import 'package:dayforge/database/app_database.dart';
import 'package:dayforge/models/diary_models.dart';
import 'package:dayforge/providers/dashboard_provider.dart';
import 'package:dayforge/providers/database_provider.dart';
import 'package:dayforge/providers/diary_providers.dart';
import 'package:dayforge/providers/security_provider.dart';
import 'package:dayforge/repositories/diary_repository.dart';
import 'package:dayforge/screens/diary_editor_screen.dart';
import 'package:dayforge/screens/diary_home_screen.dart';
import 'package:dayforge/services/encryption_service.dart';
import 'package:dayforge/services/offline_speech_service.dart';
import 'package:dayforge/services/pin_service.dart';
import 'package:dayforge/services/secure_storage_service.dart';
import 'package:dayforge/theme/app_theme.dart';

class _FakeOfflineSpeechService implements OfflineSpeechService {
  _FakeOfflineSpeechService({
    required this.availability,
  });

  OfflineSpeechAvailability availability;
  final StreamController<OfflineSpeechEvent> controller =
      StreamController<OfflineSpeechEvent>.broadcast();

  bool started = false;
  bool stopped = false;
  bool cancelled = false;

  @override
  Stream<OfflineSpeechEvent> get events => controller.stream;

  @override
  Future<OfflineSpeechAvailability> checkAvailability() async => availability;

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> startListening({String? languageTag}) async {
    started = true;
    controller.add(const OfflineSpeechListening());
  }

  @override
  Future<void> stopListening() async {
    stopped = true;
    controller.add(const OfflineSpeechStopped());
  }

  @override
  Future<void> cancel() async {
    cancelled = true;
  }

  Future<void> dispose() => controller.close();
}

Future<void> _disposeDb(WidgetTester tester, AppDatabase db) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.runAsync(db.close);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  final today = DateTime(2027, 1, 1);

  group('DiaryTitleGenerator & DiaryTextFormatter', () {
    test('derives clean local titles without AI and respects explicit title', () {
      expect(
        DiaryTitleGenerator.deriveTitle(
          title: '  Weekend Reflection  ',
          content: 'Ignored content here',
        ),
        'Weekend Reflection',
      );
      expect(
        DiaryTitleGenerator.deriveTitle(
          title: '',
          content: 'felt really peaceful walking near the lake today. More later.',
        ),
        'Felt really peaceful walking near the',
      );
      expect(
        DiaryTitleGenerator.deriveTitle(
          title: '',
          content: 'Grateful for family. Everything else felt lighter.',
        ),
        'Grateful for family',
      );
      expect(
        DiaryTitleGenerator.deriveTitle(title: '', content: '   '),
        'Untitled entry',
      );
    });

    test('appends dictated transcripts with natural spacing and capitalization', () {
      expect(
        DiaryTextFormatter.appendTranscript(
          existing: '',
          transcript: 'today was calm',
        ),
        'Today was calm',
      );
      expect(
        DiaryTextFormatter.appendTranscript(
          existing: 'Morning felt rushed.',
          transcript: 'afternoon felt much calmer',
        ),
        'Morning felt rushed. Afternoon felt much calmer',
      );
      expect(
        DiaryTextFormatter.appendTranscript(
          existing: 'Walking outside',
          transcript: 'helped clear my mind',
        ),
        'Walking outside helped clear my mind',
      );
    });
  });

  group('DiaryRepository CRUD, search & validation', () {
    late AppDatabase db;
    late DiaryRepository repo;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      repo = DiaryRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('creates, retrieves newest-first, edits updatedAt, and deletes', () async {
      final firstId = await repo.createEntry(
        const DiaryDraft(
          title: 'Morning page',
          content: 'Started the year with quiet coffee.',
          mood: DiaryMood.calm,
        ),
        now: DateTime(2027, 1, 1, 8, 0),
      );
      final secondId = await repo.createEntry(
        const DiaryDraft(
          title: '',
          content: 'Evening gratitude note after reading two chapters.',
          mood: DiaryMood.grateful,
        ),
        now: DateTime(2027, 1, 1, 20, 0),
      );

      final all = await repo.getAllEntries();
      expect(all.length, 2);
      expect(all.first.id, secondId);
      expect(all.first.title, 'Evening gratitude note after reading two');
      expect(all.first.mood, DiaryMood.grateful);
      expect(all.last.id, firstId);
      expect(all.last.mood, DiaryMood.calm);

      final edited = await repo.updateEntry(
        id: firstId,
        draft: const DiaryDraft(
          title: 'Morning page updated',
          content: 'Started the year with quiet coffee and a long walk.',
          mood: DiaryMood.happy,
        ),
        now: DateTime(2027, 1, 1, 9, 30),
      );
      expect(edited, isTrue);

      final refreshed = await repo.watchEntryById(firstId).first;
      expect(refreshed, isNotNull);
      expect(refreshed!.title, 'Morning page updated');
      expect(refreshed.mood, DiaryMood.happy);
      expect(refreshed.createdAt, DateTime(2027, 1, 1, 8, 0));
      expect(refreshed.updatedAt, DateTime(2027, 1, 1, 9, 30));
      expect(refreshed.isEdited, isTrue);

      final deleted = await repo.deleteEntry(secondId);
      expect(deleted, isTrue);
      final afterDelete = await repo.getAllEntries();
      expect(afterDelete.map((e) => e.id).toList(), [firstId]);
    });

    test('rejects completely empty entries on create and update', () async {
      expect(
        () => repo.createEntry(const DiaryDraft(title: '  ', content: '   ')),
        throwsArgumentError,
      );
      final id = await repo.createEntry(
        const DiaryDraft(title: 'Valid', content: 'Some thought'),
      );
      expect(
        () => repo.updateEntry(
          id: id,
          draft: const DiaryDraft(title: '', content: ''),
        ),
        throwsArgumentError,
      );
    });

    test('searches locally across title and content with wildcard escaping', () async {
      await repo.createEntry(
        const DiaryDraft(
          title: 'Rainy Walk',
          content: 'Listened to distant thunder and felt steady.',
        ),
      );
      await repo.createEntry(
        const DiaryDraft(
          title: 'Budget check',
          content: 'Saved 100% of the freelance bonus_payment.',
        ),
      );

      final byTitle = await repo.watchEntries(query: 'rainy').first;
      expect(byTitle.length, 1);
      expect(byTitle.first.title, 'Rainy Walk');

      final byContent = await repo.watchEntries(query: 'THUNDER').first;
      expect(byContent.length, 1);
      expect(byContent.first.title, 'Rainy Walk');

      final literalPercent = await repo.watchEntries(query: '100%').first;
      expect(literalPercent.length, 1);
      expect(literalPercent.first.title, 'Budget check');

      final literalUnderscore = await repo.watchEntries(query: 'bonus_p').first;
      expect(literalUnderscore.length, 1);
      expect(literalUnderscore.first.title, 'Budget check');

      final noMatch = await repo.watchEntries(query: 'nonexistent').first;
      expect(noMatch, isEmpty);
    });
  });

  group('Migration v4 -> v5 and SQLCipher encryption', () {
    test('upgrades a schema v4 database to v5 preserving existing records', () async {
      final tempDir = await Directory.systemTemp.createTemp('df_mig_v5_');
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });
      final dbPath = p.join(tempDir.path, 'legacy_v4.sqlite');

      // Build a minimal schema v4 SQLite file containing existing habits/tasks.
      final raw = sqlite.sqlite3.open(dbPath);
      raw.execute('''
        CREATE TABLE app_settings (
          key TEXT NOT NULL PRIMARY KEY,
          value TEXT NOT NULL,
          updated_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s','now') AS INTEGER))
        );
        CREATE TABLE categories (
          id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          scope TEXT NOT NULL,
          color_token TEXT,
          created_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s','now') AS INTEGER))
        );
        CREATE TABLE habits (
          id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          title TEXT NOT NULL,
          description TEXT NOT NULL DEFAULT '',
          category_id INTEGER REFERENCES categories(id) ON DELETE SET NULL,
          schedule_type TEXT NOT NULL,
          custom_weekdays TEXT NOT NULL DEFAULT '',
          target_duration_minutes INTEGER,
          is_paused INTEGER NOT NULL DEFAULT 0,
          is_archived INTEGER NOT NULL DEFAULT 0,
          start_date TEXT NOT NULL,
          end_date TEXT,
          reminder_hour INTEGER,
          reminder_minute INTEGER,
          reminder_enabled INTEGER NOT NULL DEFAULT 1,
          paused_at INTEGER,
          archived_at INTEGER,
          created_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s','now') AS INTEGER)),
          updated_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s','now') AS INTEGER))
        );
        CREATE TABLE habit_occurrences (
          id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          habit_id INTEGER NOT NULL REFERENCES habits(id) ON DELETE CASCADE,
          occurrence_date TEXT NOT NULL,
          status TEXT NOT NULL DEFAULT 'pending',
          actual_duration_minutes INTEGER,
          notes TEXT NOT NULL DEFAULT '',
          completed_at INTEGER,
          updated_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s','now') AS INTEGER))
        );
        CREATE TABLE habit_pause_intervals (
          id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          habit_id INTEGER NOT NULL REFERENCES habits(id) ON DELETE CASCADE,
          start_date TEXT NOT NULL,
          end_date TEXT,
          created_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s','now') AS INTEGER))
        );
        CREATE TABLE tasks (
          id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          title TEXT NOT NULL,
          description TEXT NOT NULL DEFAULT '',
          category_id INTEGER REFERENCES categories(id) ON DELETE SET NULL,
          scheduled_date TEXT NOT NULL,
          deadline INTEGER,
          reminder_minutes_before INTEGER,
          priority TEXT NOT NULL DEFAULT 'medium',
          status TEXT NOT NULL DEFAULT 'pending',
          estimated_duration_minutes INTEGER,
          completed_at INTEGER,
          created_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s','now') AS INTEGER)),
          updated_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s','now') AS INTEGER))
        );
        CREATE TABLE task_subtasks (
          id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          task_id INTEGER NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
          title TEXT NOT NULL,
          is_completed INTEGER NOT NULL DEFAULT 0,
          sort_order INTEGER NOT NULL DEFAULT 0,
          created_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s','now') AS INTEGER))
        );
        CREATE TABLE focus_sessions (
          id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          session_key TEXT NOT NULL UNIQUE,
          session_type TEXT NOT NULL DEFAULT 'focus',
          status TEXT NOT NULL DEFAULT 'running',
          start_timestamp INTEGER NOT NULL,
          end_timestamp INTEGER,
          planned_duration_minutes INTEGER,
          planned_duration_seconds INTEGER NOT NULL,
          actual_focused_seconds INTEGER NOT NULL DEFAULT 0,
          last_resumed_at INTEGER,
          accumulated_seconds INTEGER NOT NULL DEFAULT 0,
          linked_habit_id INTEGER REFERENCES habits(id) ON DELETE SET NULL,
          linked_task_id INTEGER REFERENCES tasks(id) ON DELETE SET NULL,
          notes TEXT NOT NULL DEFAULT '',
          created_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s','now') AS INTEGER))
        );
        INSERT INTO habits (title, schedule_type, start_date) VALUES ('Legacy Habit', 'daily', '2026-12-01');
        INSERT INTO tasks (title, scheduled_date) VALUES ('Legacy Task', '2026-12-23');
        PRAGMA user_version = 4;
      ''');
      raw.close();

      final migrated = AppDatabase(NativeDatabase(File(dbPath)));
      try {
        expect(migrated.schemaVersion, 5);
        final habitRows = await migrated.customSelect('SELECT title FROM habits').get();
        final taskRows = await migrated.customSelect('SELECT title FROM tasks').get();
        expect(habitRows.single.read<String>('title'), 'Legacy Habit');
        expect(taskRows.single.read<String>('title'), 'Legacy Task');

        final repo = DiaryRepository(migrated);
        final entryId = await repo.createEntry(
          const DiaryDraft(title: 'First v5 note', content: 'Migration preserved data.'),
        );
        expect(entryId, isPositive);
      } finally {
        await migrated.close();
      }
    });

    test('diary content is genuinely encrypted at rest under SQLCipher', () async {
      final tempDir = await Directory.systemTemp.createTemp('df_diary_enc_');
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });
      final dbFile = File(p.join(tempDir.path, 'diary_secret.sqlite'));
      final keyManager = DatabaseKeyManager(InMemorySecureKeyValueStore());
      final hexKey = await keyManager.getOrCreateKey();
      const secretPhrase = 'ULTRA_PRIVATE_DIARY_TOKEN_98765';

      final db = AppDatabase(
        NativeDatabase(
          dbFile,
          setup: (raw) => DatabaseKeyManager.applyRawKey(raw, hexKey),
        ),
      );
      await DiaryRepository(db).createEntry(
        const DiaryDraft(title: 'Secret Night', content: secretPhrase),
      );
      await db.close();

      // Raw encrypted file bytes must NOT contain the diary plaintext.
      final rawBytes = await dbFile.readAsBytes();
      final decodedLatin1 = latin1.decode(rawBytes);
      expect(decodedLatin1.contains(secretPhrase), isFalse);
      expect(decodedLatin1.contains('Secret Night'), isFalse);

      // Reopening with correct key reads the diary entry cleanly.
      final reopened = AppDatabase(
        NativeDatabase(
          dbFile,
          setup: (raw) => DatabaseKeyManager.applyRawKey(raw, hexKey),
        ),
      );
      final entries = await DiaryRepository(reopened).getAllEntries();
      expect(entries.single.content, secretPhrase);
      await reopened.close();

      // Wrong key must fail safely.
      final wrongKey = '0' * 64;
      final wrongDb = AppDatabase(
        NativeDatabase(
          dbFile,
          setup: (raw) => DatabaseKeyManager.applyRawKey(raw, wrongKey),
        ),
      );
      await expectLater(
        () => DiaryRepository(wrongDb).getAllEntries(),
        throwsA(anything),
      );
      await wrongDb.close();
    });
  });

  group('Diary UI, offline voice dictation & lock gate', () {
    for (final mode in [ThemeMode.dark, ThemeMode.light]) {
      testWidgets(
        'DiaryHomeScreen empty state renders cleanly in ${mode.name} theme',
        (tester) async {
          final db = AppDatabase(NativeDatabase.memory());
          final speech = _FakeOfflineSpeechService(
            availability: const OfflineSpeechAvailability(
              status: OfflineSpeechStatus.unsupportedAndroid,
              message:
                  'Guaranteed offline speech recognition requires Android 12.',
            ),
          );

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                appDatabaseProvider.overrideWithValue(db),
                currentDateProvider.overrideWithValue(today),
                offlineSpeechServiceProvider.overrideWithValue(speech),
                secureStorageServiceProvider.overrideWithValue(
                  InMemorySecureKeyValueStore(),
                ),
              ],
              child: MaterialApp(
                theme: AppTheme.light(),
                darkTheme: AppTheme.dark(),
                themeMode: mode,
                home: const DiaryHomeScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('My Diary'), findsOneWidget);
          expect(find.text('Your diary is empty'), findsOneWidget);
          expect(find.text('Write first entry'), findsOneWidget);
          expect(find.text('New entry'), findsOneWidget);
          expect(tester.takeException(), isNull);

          await _disposeDb(tester, db);
          await speech.dispose();
        },
      );
    }

    testWidgets(
      'DiaryEditorScreen disables mic with explanation when offline STT unavailable',
      (tester) async {
        final db = AppDatabase(NativeDatabase.memory());
        final speech = _FakeOfflineSpeechService(
          availability: const OfflineSpeechAvailability(
            status: OfflineSpeechStatus.noOnDeviceService,
            message: 'No on-device offline speech engine available.',
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              currentDateProvider.overrideWithValue(today),
              offlineSpeechServiceProvider.overrideWithValue(speech),
              secureStorageServiceProvider.overrideWithValue(
                InMemorySecureKeyValueStore(),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              darkTheme: AppTheme.dark(),
              themeMode: ThemeMode.dark,
              home: const DiaryEditorScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('No on-device offline speech engine available.'),
          findsOneWidget,
        );
        final dictateButton = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Dictate'),
        );
        expect(dictateButton.onPressed, isNull);

        await _disposeDb(tester, db);
        await speech.dispose();
      },
    );

    testWidgets(
      'DiaryEditorScreen accepts offline speech transcripts and handles errors',
      (tester) async {
        final db = AppDatabase(NativeDatabase.memory());
        final speech = _FakeOfflineSpeechService(
          availability: const OfflineSpeechAvailability(
            status: OfflineSpeechStatus.available,
            message: 'Ready',
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              currentDateProvider.overrideWithValue(today),
              offlineSpeechServiceProvider.overrideWithValue(speech),
              secureStorageServiceProvider.overrideWithValue(
                InMemorySecureKeyValueStore(),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              darkTheme: AppTheme.dark(),
              themeMode: ThemeMode.dark,
              home: const DiaryEditorScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Dictate'));
        await tester.pumpAndSettle();
        expect(speech.started, isTrue);

        speech.controller.add(
          const OfflineSpeechTranscript(text: 'quiet evening', isFinal: false),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('quiet evening'),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('quiet evening'), findsOneWidget);

        speech.controller.add(
          const OfflineSpeechTranscript(
            text: 'quiet evening with warm tea',
            isFinal: true,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Quiet evening with warm tea'), findsOneWidget);

        speech.controller.add(
          const OfflineSpeechErrorEvent(
            OfflineSpeechFailure(
              code: 'offline_model_missing',
              message: 'Offline speech language model is missing.',
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Offline speech language model is missing.'),
          -150,
          scrollable: find.byType(Scrollable).first,
        );
        expect(
          find.text('Offline speech language model is missing.'),
          findsOneWidget,
        );

        // Saving persists dictated content locally.
        await tester.tap(find.text('Save'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        final saved = await tester.runAsync(
          () => DiaryRepository(db).getAllEntries(),
        );
        expect(saved!.single.content, 'Quiet evening with warm tea');

        await _disposeDb(tester, db);
        await speech.dispose();
      },
    );

    testWidgets(
      'AppLockGate prevents accessing My Diary before PIN unlock',
      (tester) async {
        final db = AppDatabase(NativeDatabase.memory());
        final store = InMemorySecureKeyValueStore();
        await tester.runAsync(
          () => PinService(
            store,
            memoryKiB: 1024,
            iterations: 1,
            parallelism: 1,
          ).setPin('2468'),
        );
        await DiaryRepository(db).createEntry(
          const DiaryDraft(
            title: 'Hidden Entry',
            content: 'Private diary reflection',
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              currentDateProvider.overrideWithValue(today),
              secureStorageServiceProvider.overrideWithValue(store),
              pinServiceProvider.overrideWithValue(
                PinService(
                  store,
                  memoryKiB: 1024,
                  iterations: 1,
                  parallelism: 1,
                ),
              ),
            ],
            child: const DayForgeApp(),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 150)),
        );
        await tester.pumpAndSettle();

        expect(find.text('DayForge Locked'), findsOneWidget);
        expect(find.text('My Diary'), findsNothing);
        expect(find.text('Hidden Entry'), findsNothing);

        await _disposeDb(tester, db);
      },
    );

    testWidgets(
      'DiaryHomeScreen calendar sheet filters entries by selected date',
      (tester) async {
        final db = AppDatabase(NativeDatabase.memory());
        final repo = DiaryRepository(db);
        await repo.createEntry(
          const DiaryDraft(title: 'Day One Note', content: 'First day thought'),
          now: DateTime(2027, 1, 1, 9, 0),
        );
        await repo.createEntry(
          const DiaryDraft(title: 'Day Two Note', content: 'Second day thought'),
          now: DateTime(2027, 1, 2, 10, 0),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              currentDateProvider.overrideWithValue(today),
              secureStorageServiceProvider.overrideWithValue(
                InMemorySecureKeyValueStore(),
              ),
              offlineSpeechServiceProvider.overrideWithValue(
                _FakeOfflineSpeechService(
                  availability: const OfflineSpeechAvailability(
                    status: OfflineSpeechStatus.unsupportedPlatform,
                    message: 'Unavailable',
                  ),
                ),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              darkTheme: AppTheme.dark(),
              themeMode: ThemeMode.dark,
              home: const DiaryHomeScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Day One Note'), findsOneWidget);
        expect(find.text('Day Two Note'), findsOneWidget);

        await tester.tap(find.byTooltip('Calendar navigation'));
        await tester.pumpAndSettle();
        expect(find.text('Jump to date'), findsOneWidget);

        await tester.tap(find.text('1').last);
        await tester.pumpAndSettle();
        expect(find.text('Day One Note'), findsOneWidget);
        expect(find.text('Day Two Note'), findsNothing);

        await _disposeDb(tester, db);
      },
    );
  });
}
