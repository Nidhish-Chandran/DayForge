# DayForge

### Your life, organized.

Offline-first personal productivity Android application built with **Flutter and Dart**, combining two strictly separate systems:

1. **Recurring habits** (stored once, with individual per-date completion records).
2. **One-time, date-specific tasks** (no automatic repetition).

No accounts, remote APIs, or cloud services are required.

## Download DayForge APK

> **Testing Build — Not a Production Release:** This build is a debug APK generated for Android testing from branch `feature/dayforge-ui-ux-redesign`. Do not treat it as a Play Store production release.

- **Direct APK Download:** [Download `app-debug.apk` (218.05 MB)](https://github.com/Nidhish-Chandran/DayForge/releases/download/v1.0.0-ui-redesign-test/app-debug.apk)
- **Release Notes:** [DayForge `v1.0.0-ui-redesign-test` (Pre-release)](https://github.com/Nidhish-Chandran/DayForge/releases/tag/v1.0.0-ui-redesign-test)
- **Current Build:** `v1.0.0+1` (Database Schema `v5`)
- **Branch / Commit:** `feature/dayforge-ui-ux-redesign` (`0288238`)
- **Build Artifact:** `app-debug.apk` (`218.05 MB`, unstripped debug build)
- **SHA-256:** `32289149A4583EE99EDDA306FD4D397B9818BF38B0FD358D119590DDFD524EA3`

### Android Installation Instructions

1. Tap [Download `app-debug.apk`](https://github.com/Nidhish-Chandran/DayForge/releases/download/v1.0.0-ui-redesign-test/app-debug.apk) on your Android device (or visit the [release page](https://github.com/Nidhish-Chandran/DayForge/releases/tag/v1.0.0-ui-redesign-test)).
2. Tap the downloaded APK file to start installation.
3. If prompted, allow your browser or file manager to **install apps from unknown sources** (Settings → Security / Install unknown apps).
4. Complete the installation and launch **DayForge** (requires Android 7.0 / API 24+; on-device offline diary dictation requires Android 12 / API 31+ with an installed offline speech pack).
5. Because this is a debug testing build, verify the SHA-256 checksum if sharing externally, and avoid relying on it for irreplaceable data without keeping an encrypted `.dfbk` backup.

## Features & Implemented Milestones

### Habit Management (Schema v2)
- Create, edit, archive, pause/resume (no backfill), and delete recurring habits (confirmation dialog, cascade policy).
- Daily, weekday, weekend, and custom weekday schedules.
- Track pending, completed, partial (with actual minutes), skipped, and missed occurrences.
- Streak calculations from scheduled, non-paused dates only, plus calendar history.
- Individual habit reminder scheduling.

### Daily Task Management (Schema v3)
- One-time tasks with category, assigned date, optional deadline/time, priority (`Low`, `Medium`, `High`, `Urgent`), estimated duration, and subtasks checklist.
- Status lifecycle (`Pending`, `In Progress`, `Completed`, `Cancelled`), reopen, and reschedule without duplication.
- Home dashboard integration for pending, completed, overdue, and estimated workload.

### Productivity Analytics & Insights
- Date-range presets (`Last 7 days`, `Last 30 days`, `This month`, `Last 3 months`, `This year`) and custom range.
- Combined overview, deterministic `"Your Insights"`, 10 `fl_chart` visualizations (habits, tasks, focus timer), and a 12-month Activity Heatmap.
- Strict separation of manually logged habit time vs. focus-timer time (no double-counting).

### Focus Timer & Smart Notifications (Schema v4)
- Pomodoro and custom focus/break durations reconstructed from wall-clock timestamps.
- Link focus sessions to habits or tasks without auto-completing them; persistent history.
- Timezone-aware local reminders (`flutter_local_notifications` v23 + `timezone`, `inexactAllowWhileIdle`) with idempotent reconciliation and Android permission status controls.
- **Notification privacy:** Android's `flutter_local_notifications` persists scheduled alerts in plaintext inside `shared_prefs/scheduled_notifications.xml` so reminders survive reboot without unlocking SQLCipher. Enable **Hide sensitive content in alerts** in Settings → Notifications (enabled automatically when turning on PIN lock) to store and display generic reminder titles and bodies instead of habit or task names.

### Security, App Lock & Encrypted Backup (Phase 6)
- **Database schema version:** `5` (upgraded from `4` with `diary_entries`).
- **SQLCipher Database Encryption:**
  - Enabled natively via `sqlite3 3.9.3` Dart build hooks (`hooks.user_defines.sqlite3.source: sqlcipher` in `pubspec.yaml`), bundling `libsqlcipher.so` for Android (`arm64-v8a`, `armeabi-v7a`, `x86_64`) and Windows (`x64`, `arm64`).
  - 256-bit random key stored in Android Keystore-backed `flutter_secure_storage`.
  - Safe migration (`DatabaseMigrationService`) via `sqlcipher_export` to a temp file, verifying `PRAGMA integrity_check`, `PRAGMA foreign_key_check`, `user_version`, and exact row counts before swap.
  - Runtime encryption status queried directly via `PRAGMA cipher_version`.
- **Application PIN Lock (`PinService`):**
  - 4–8 digit numeric PIN hashed with **Argon2id** (`19 MiB` memory, `2` iterations, `parallelism: 1`, unique 16-byte salt) and constant-time comparison.
  - Persisted failed-attempt throttling (`5th: 30s`, `6th: 60s`, `7th: 120s`, `8th+: 300s`).
  - `AppLockGate` unmounts protected UI while locked and auto-locks on background timeout (`Immediately`, `30s`, `1m`, `5m`, `15m`).
  - Android `MainActivity.kt` sets `FLAG_SECURE` to protect app-switcher previews and block screenshots.
  - No insecure PIN-reset bypass; forgotten PIN requires clearing app data and restoring from an encrypted backup.
- **Biometric Unlock (`BiometricService`):**
  - Requires PIN protection first; uses `local_auth` with `biometricOnly: true`, enrollment-change detection, and PIN fallback.
- **Encrypted Manual Backup & Restore (`DayForgeBackupService`):**
  - Versioned binary `.dfbk` format: `DFBK` magic + `uint32be` metadata length + JSON metadata (**AES-256-GCM AAD**) + ciphertext + 16-byte GCM tag.
  - **Argon2id** KDF (unique 16-byte salt) + **AES-256-GCM** (unique 12-byte nonce).
  - Never stores backup passwords; restore validates header, schema version, GCM tag, SQLite integrity, foreign keys, and keeps a safety copy until verified swap completes.
- **Browser Preview Limitations:** `lib/main_web_preview.dart` uses in-memory storage and does not provide Android Keystore or SQLCipher encryption.

### Personal Diary (Schema v5)
- **Dedicated offline journal (`My Diary`):** Accessible from the Home dashboard AppBar and quick-action card inside the existing `AppLockGate` protection boundary.
- **Text-based entries:** Create, view, edit (updates `updatedAt`), delete with confirmation, attach optional mood tags, and search locally across titles and contents (case-insensitive SQL `LIKE` with wildcard escaping).
- **Local automatic titling:** When the title field is left blank, a deterministic local text helper derives a short title from the first meaningful words (no AI or remote APIs).
- **Unsaved changes guard:** Prevents accidental loss of edits when navigating away; reading view omits unnecessary share/export shortcuts to prevent accidental leakage.
- **Encrypted storage & backup:** All diary entries live inside the existing SQLCipher-encrypted database (`diary_entries` table with descending timestamp indexes), never in SharedPreferences or plaintext files, and are included automatically in `.dfbk` encrypted manual backups. Diary titles, bodies, transcripts, and search queries are never logged.
- **Strictly offline voice-to-text dictation (Android):**
  - Uses a native Kotlin bridge (`OfflineSpeechBridge.kt`) backed exclusively by Android’s **`SpeechRecognizer.createOnDeviceSpeechRecognizer`** (Android 12 / API 31+).
  - **Never falls back to network/cloud transcription:** If on-device recognition is unavailable or no offline language model is installed, voice dictation is disabled with an honest explanation and manual typing remains available.
  - Audio is never recorded to disk or uploaded; live transcripts can be reviewed and edited before saving.
- **Android device limitations for offline voice dictation:**
  - Requires **Android 12 (API 31) or newer** and an installed on-device recognition service (for example, Android System Intelligence / Google Speech Services with an offline language pack downloaded for your locale).
  - Older Android versions (API 24–30), minimal OEM ROMs, emulators without offline speech packs, or unsupported locales will report offline dictation as unavailable.
  - Microphone permission (`RECORD_AUDIO`) is requested only when the user taps Dictate, using bounded auto-lock suspension so the OS permission prompt does not lock the app prematurely.

## Tech Stack

| Category | Technologies |
|---|---|
| Frontend | Flutter, Dart, Material 3 |
| State Management | Riverpod |
| Database | SQLite, Drift, SQLCipher (`sqlite3` build hooks) |
| Charts | `fl_chart` |
| Notifications | `flutter_local_notifications`, `timezone` |
| Authentication | `local_auth` |
| Secure Storage | `flutter_secure_storage` (Android Keystore) |
| Cryptography | Argon2id, AES-256-GCM |
| Code Generation | `build_runner` |

## Architecture & Project Structure

```text
Flutter UI (screens/ & widgets/)
    |
Riverpod Providers (providers/)
    |
Business Logic & Security Services (services/)
    |
Repository Layer (repositories/)
    |
Drift ORM (database/)
    |
SQLite + SQLCipher (encrypted on Android)
```

```text
lib/
├── database/
├── models/
├── navigation/
├── providers/
├── repositories/
├── screens/
├── services/
├── theme/
├── widgets/
├── app.dart
├── main.dart
└── main_web_preview.dart

android/
test/
web/
pubspec.yaml
```

## Getting Started

```bash
git clone https://github.com/Nidhish-Chandran/DayForge.git
cd DayForge

flutter pub get
dart run build_runner build
flutter analyze
flutter test --reporter expanded

# Run on connected Android device or emulator
flutter run

# Build debug APK
flutter build apk --debug

# Optional browser preview (in-memory only, no encryption)
flutter run -d web-server --web-port=8080 -t lib/main_web_preview.dart
```

For production release builds, copy `android/key.properties.example` to `android/key.properties` (gitignored) and provide all four required keys along with an existing keystore file. Release builds fail explicitly if valid signing configuration is missing and never fall back to debug signing. Debug builds do not require production signing credentials. Never commit real signing keys or passwords.

## Development & Verification Status

- [x] Phase 1: Application foundation
- [x] Phase 2: Habit management
- [x] Phase 3: Daily task management
- [x] Phase 4: Insights & analytics
- [x] Phase 5: Notifications & focus timer
- [x] Phase 6: Security, app lock & encrypted backup
- [x] Android emulator debug build & security audit (`Medium_Phone_API_37.0`)
- [x] Android pre-release hardening (privacy-safe alerts, bounded SAF auto-lock suspension, UI status consistency, strict release signing guard)
- [x] Secure offline Personal Diary (schema v5, encrypted storage, local search, strictly on-device Android speech bridge)
- [ ] Physical Android device testing (fingerprint hardware, on-device offline speech packs, Doze/OEM battery policies, reboot persistence)
- [ ] Release signing & production APK

## Author

**Nidhish Chandran** — MCA Student | Software Developer

- GitHub: [Nidhish-Chandran](https://github.com/Nidhish-Chandran)
- LinkedIn: [Nidhish Chandran](https://www.linkedin.com/in/nidhish-chandran/)
- Portfolio: [Personal Portfolio](https://nidhish-chandran.github.io/Portfolio/)
