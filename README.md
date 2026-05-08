# DayForge

A cross-platform personal productivity app combining a structured daily journal, Clockify-style time tracker, spaced-repetition study reminders, custom alerts, and statistics — all in one place.

**Frontend:** Flutter (Android, iOS, macOS, Windows, Linux)  
**Backend:** Python invoked as a subprocess — no HTTP server, communication via stdin/stdout JSON

---

## Features

| Feature | Description |
|---|---|
| **Daily Journal** | 4-tab layout — Morning planning, hourly Schedule, Todo list (P1/P2/P3), Evening review |
| **Time Tracker** | Start/stop timer, manual entries, calendar view, reports, CSV/PDF/Excel export |
| **Study Tracker** | Spaced-repetition reminders at custom intervals (default 3 / 7 / 15 days) |
| **Reminders** | Custom repeating alerts with configurable interval and active time window |
| **Statistics** | Habit streaks, time distribution by category, study review history |
| **Google Drive Sync** | Optional encrypted backup to Drive `appDataFolder` — local data never deleted |

---

## Architecture

```
Flutter UI  ──────►  PythonBridge (abstract)
                           │
               ┌───────────┴────────────┐
               │                        │
          ProcessBridge            DartBridge
        (Desktop: macOS,        (Mobile: Android,
         Windows, Linux)              iOS)
               │
          stdin/stdout JSON
               │
          python_backend/
               │
           SQLite (WAL)
```

- **Desktop** — Flutter spawns `python3 python_backend/main.py` as a subprocess. All DB writes go through Python; Flutter reads via raw sqflite queries.  
- **Mobile** — Pure Dart fallback (`DartBridge`) reimplements all handlers using the native sqflite driver. No Python process involved.
- **Protocol** — Each request is one line of JSON written to stdin; response is one line of JSON on stdout. Python exits after each response.

### Request / Response format

```json
// Request
{ "command": "save_journal", "request_id": "uuid", "data": { ... } }

// Success
{ "status": "ok", "request_id": "uuid", "data": { ... } }

// Error
{ "status": "error", "request_id": "uuid", "error": { "code": "E_...", "message": "..." } }
```

---

## Project Structure

```
MyTracker/
├── python_backend/
│   ├── main.py                  # Subprocess entry point
│   ├── router.py                # Maps commands → handlers
│   ├── requirements.txt
│   ├── handlers/
│   │   ├── journal_handler.py
│   │   ├── habit_handler.py
│   │   ├── reminder_handler.py
│   │   ├── study_handler.py
│   │   ├── time_entry_handler.py
│   │   ├── stats_handler.py
│   │   └── export_handler.py
│   ├── db/
│   │   ├── connection.py        # SQLite singleton (WAL mode)
│   │   └── schema.py            # DDL + seed data + migrations
│   └── exporters/
│       ├── csv_exporter.py
│       ├── pdf_exporter.py      # reportlab
│       └── excel_exporter.py   # openpyxl
│
└── flutter_app/
    ├── pubspec.yaml
    └── lib/
        ├── main.dart
        ├── core/
        │   ├── router/          # go_router shell routes
        │   └── theme/           # Material3 light/dark theme
        ├── services/
        │   ├── python_bridge/   # ProcessBridge + DartBridge + locator
        │   ├── notification/    # flutter_local_notifications wrapper
        │   └── sync_service.dart
        └── features/
            ├── dashboard/
            ├── journal/
            ├── time_tracker/
            ├── study/
            ├── reminders/
            └── statistics/
```

---

## Getting Started

### Prerequisites

| Tool | Version |
|---|---|
| Flutter SDK | ≥ 3.x |
| Dart SDK | ≥ 3.x |
| Python | ≥ 3.10 |
| Android Studio | Latest (for emulator) |
| Xcode | ≥ 15 (macOS / iOS builds only) |

### 1. Clone the repository

```bash
git clone https://github.com/<your-username>/DayForge.git
cd DayForge
```

### 2. Python backend setup

```bash
cd python_backend
python3 -m venv .venv
source .venv/bin/activate        # Windows: .venv\Scripts\activate
pip install -r requirements.txt
```

Test the backend independently:

```bash
echo '{"command":"init_db","request_id":"1","data":{}}' | python3 -m python_backend.main
# Expected: {"status": "ok", "request_id": "1", "data": {"schema_version": 1}}
```

### 3. Flutter setup

```bash
cd flutter_app
flutter pub get
```

---

## Running

### Android (emulator)

```bash
# Launch emulator
flutter emulators --launch flutter_avd

# Run (DartBridge used automatically on mobile — no Python needed)
cd flutter_app
flutter run
```

### Android (physical device)

```bash
flutter build apk --release
# Install build/app/outputs/flutter-apk/app-release.apk on your device
```

### macOS (desktop — uses Python subprocess)

```bash
# Set the path to the Python backend script
export MYTRACKER_SCRIPT_PATH=$(pwd)/python_backend/main.py
export MYTRACKER_DB_PATH=$(pwd)/mytracker.db

cd flutter_app
flutter run -d macos
```

### Windows / Linux

```bash
export MYTRACKER_SCRIPT_PATH=/absolute/path/to/python_backend/main.py
export MYTRACKER_DB_PATH=/absolute/path/to/mytracker.db

cd flutter_app
flutter run -d windows   # or linux
```

---

## Environment Variables (Desktop only)

| Variable | Purpose |
|---|---|
| `MYTRACKER_SCRIPT_PATH` | Absolute path to `python_backend/main.py` |
| `MYTRACKER_DB_PATH` | Absolute path to the SQLite database file |
| `MYTRACKER_PYTHON_PATH` | Optional: path to a specific `python3` binary |

---

## Google Drive Sync (Optional)

Drive sync is entirely opt-in. The app works fully without a Google account.

To enable it:
1. Create a project in [Google Cloud Console](https://console.cloud.google.com/)
2. Enable the **Google Drive API**
3. Download `google-services.json` (Android) and `GoogleService-Info.plist` (iOS/macOS)
4. Place them at:
   - `flutter_app/android/app/google-services.json`
   - `flutter_app/ios/Runner/GoogleService-Info.plist`
5. Sign in from **Settings → Google Drive Sync** inside the app

Data is backed up to Drive's `appDataFolder` (hidden from the user's Drive file list). Local data is **never deleted or overwritten** by a sync pull.

---

## Tech Stack

**Flutter packages**

| Package | Purpose |
|---|---|
| `hooks_riverpod` | State management |
| `go_router` | Navigation with shell routes |
| `sqflite` / `sqflite_common_ffi` | SQLite (mobile / desktop) |
| `flutter_local_notifications` | Scheduled & repeating notifications |
| `fl_chart` | Bar, line, and pie charts |
| `table_calendar` | Calendar views |
| `google_sign_in` + `googleapis` | Drive API v3 |
| `shared_preferences` | Timer state persistence |

**Python packages**

| Package | Purpose |
|---|---|
| `reportlab` | PDF export |
| `openpyxl` | Excel export |
| `pyinstaller` | Bundle backend as a single binary |

---

## License

MIT — see [LICENSE](LICENSE).
