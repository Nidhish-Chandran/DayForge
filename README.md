
# DayForge 🚀

### Build Habits. Stay Focused. Make Every Day Count.

DayForge is an offline-first personal productivity application built using **Flutter and Dart**. It combines habit tracking, daily task management, focus sessions, and productivity analytics into a single application.

Designed with privacy and consistency in mind, DayForge provides local data storage, database encryption, biometric authentication, and encrypted backups without requiring cloud accounts or external servers.

## ✨ Features

### 📅 Habit Management
- Create and manage recurring habits.
- Configure daily, weekday, weekend, and custom schedules.
- Track completed, partially completed, skipped, and missed habits.
- Monitor daily progress and habit streaks.
- Maintain habit history and completion statistics.
- Set individual habit reminders.

### ✅ Daily Task Management
- Create, edit, and organize daily tasks.
- Set priorities, categories, and deadlines.
- Add subtasks and estimated durations.
- Track task completion status.
- Reschedule tasks without duplication.

### 📊 Productivity Analytics
- Daily, weekly, monthly, and custom date-range analytics.
- Habit and task completion statistics.
- Productivity trends and consistency tracking.
- Time-based insights.
- Monthly activity heatmaps.
- Interactive charts and visualizations.

### ⏱️ Focus Timer
- Pomodoro focus sessions.
- Customizable focus and break durations.
- Start, pause, resume, and reset functionality.
- Link sessions to habits or tasks.
- Persistent focus session history.

### 🔔 Smart Notifications
- Habit reminders.
- Task deadline notifications.
- Focus session notifications.
- Customizable notification preferences.
- Timezone-aware scheduling.

### 🔐 Privacy & Security
- Offline-first architecture.
- Encrypted local database using SQLCipher.
- PIN authentication with Argon2id hashing.
- Biometric authentication.
- Secure credential storage.
- AES-256-GCM encrypted backups.
- Backup restoration with integrity validation.

## 🛠️ Tech Stack

| Category | Technologies |
|---|---|
| Frontend | Flutter, Dart |
| State Management | Riverpod |
| Database | SQLite, Drift |
| Database Encryption | SQLCipher |
| Charts | fl_chart |
| Notifications | flutter_local_notifications |
| Authentication | local_auth |
| Secure Storage | flutter_secure_storage |
| Cryptography | Argon2id, AES-256-GCM |
| Code Generation | build_runner |

## 🏗️ Architecture

DayForge follows a layered architecture to maintain separation of concerns and simplify future development.

```text
Flutter UI
    |
Riverpod State Management
    |
Business Logic / Services
    |
Repository Layer
    |
Drift ORM
    |
SQLite + SQLCipher
    |
Encrypted Local Storage
```

## 🚀 Getting Started

### Prerequisites
- Flutter SDK
- Dart SDK
- Android Studio
- Android SDK

### Installation

**1. Clone the repository**

```bash
git clone https://github.com/Nidhish-Chandran/DayForge.git
cd DayForge
```

**2. Install dependencies**

```bash
flutter pub get
```

**3. Generate required code**

```bash
dart run build_runner build --delete-conflicting-outputs
```

**4. Run the application**

```bash
flutter run
```

**5. Run tests**

```bash
flutter test
```

**6. Build APK**

```bash
flutter build apk --release
```

## 📂 Project Structure

```text
lib/
├── core/
├── data/
│   ├── database/
│   ├── models/
│   └── repositories/
├── features/
│   ├── habits/
│   ├── tasks/
│   ├── insights/
│   ├── focus/
│   └── settings/
├── services/
├── providers/
└── main.dart

android/
test/
pubspec.yaml
```

## 📌 Development Status

DayForge is currently under active development.

- [x] Application foundation
- [x] Habit management
- [x] Daily task management
- [x] Productivity analytics
- [x] Focus timer
- [x] Local notifications
- [x] PIN and biometric authentication
- [x] Encrypted database integration
- [x] Encrypted backup and restore implementation
- [ ] Complete Android emulator verification
- [ ] Physical device testing
- [ ] Production release

**Note:** Android-specific security and runtime verification are still in progress.

## 🔮 Future Enhancements

- Advanced productivity insights.
- Improved accessibility and performance.
- Optional cross-device synchronization.
- Additional personalization features.

## 👨‍💻 Author

**Nidhish Chandran**

MCA Student | Software Developer

- GitHub: [Nidhish-Chandran](https://github.com/Nidhish-Chandran)
- LinkedIn: [Nidhish Chandran](https://www.linkedin.com/in/nidhish-chandran/)
- Portfolio: [Personal Portfolio](https://nidhish-chandran.github.io/Portfolio/)

---

<p align="center">
  **DayForge — Build better routines. Take control of your day.**
</p>
