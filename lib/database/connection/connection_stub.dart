import 'package:drift/drift.dart';

/// Web stub used only when running the UI preview via `lib/main_web_preview.dart`.
///
/// The production Android app opens persistent SQLite via `connection_native.dart`.
QueryExecutor openDatabaseConnection() {
  throw UnsupportedError(
    'Direct SQLite is not enabled on web. Run with lib/main_web_preview.dart '
    'for browser UI preview, or build for Android for SQLite persistence.',
  );
}
