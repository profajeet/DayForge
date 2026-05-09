# DayForge — Flutter App

This directory contains the Flutter frontend for DayForge.

See the [root README](../README.md) for full project documentation, architecture details, and setup instructions.

## Quick start

```bash
flutter pub get
flutter run          # Android/iOS — DartBridge, no Python needed
flutter run -d macos # macOS — requires Python backend running
```

## Key directories

| Path | Contents |
|---|---|
| `lib/core/` | Router (go_router), theme (Material 3) |
| `lib/services/python_bridge/` | `PythonBridge` interface, `DartBridge` (mobile), `ProcessBridge` (desktop) |
| `lib/services/notification/` | `NotificationService` + boot provider |
| `lib/services/app_lock/` | Biometric lock provider |
| `lib/features/dashboard/` | Home screen, notification status panel, settings sheet |
| `lib/features/journal/` | Daily / Reflection / Todo tabs, history, export/import |
| `lib/features/time_tracker/` | Timer, entries list, reports |
| `lib/features/study/` | Spaced-repetition tracker |
| `lib/features/reminders/` | Custom repeating reminders |
| `lib/features/statistics/` | Charts and habit streaks |

## Building for release

```bash
# Android APK
flutter build apk --release

# Android App Bundle (for Play Store)
flutter build appbundle --release

# iOS (requires Xcode)
flutter build ios --release

# macOS
flutter build macos --release
```
