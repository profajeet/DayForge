import sqlite3
import os

SCHEMA_VERSION = 1

DDL = """
PRAGMA journal_mode=WAL;
PRAGMA foreign_keys=ON;

CREATE TABLE IF NOT EXISTS schema_meta (
    key   TEXT PRIMARY KEY,
    value TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS journal_entries (
    id                  INTEGER PRIMARY KEY AUTOINCREMENT,
    entry_date          TEXT NOT NULL UNIQUE,
    day_of_week         TEXT,
    wake_time           TEXT,
    sleep_time          TEXT,
    energy_level        INTEGER,
    mental_state        TEXT,
    wins                TEXT,
    improvement         TEXT,
    tomorrow_plan       TEXT,
    blockers            TEXT,
    phd_hours_est       REAL,
    startup_hours_est   REAL,
    other_hours_est     REAL,
    capture_notes       TEXT,
    eod_phd_status      TEXT,
    eod_startup_status  TEXT,
    eod_filled          INTEGER DEFAULT 0,
    created_at          INTEGER NOT NULL,
    updated_at          INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS hourly_blocks (
    id           INTEGER PRIMARY KEY AUTOINCREMENT,
    journal_date TEXT NOT NULL,
    hour         INTEGER NOT NULL,
    plan_text    TEXT,
    actual_text  TEXT,
    UNIQUE(journal_date, hour),
    FOREIGN KEY(journal_date) REFERENCES journal_entries(entry_date) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS todo_items (
    id           INTEGER PRIMARY KEY AUTOINCREMENT,
    journal_date TEXT NOT NULL,
    priority     TEXT NOT NULL,
    text         TEXT NOT NULL,
    is_done      INTEGER DEFAULT 0,
    sort_order   INTEGER DEFAULT 0,
    FOREIGN KEY(journal_date) REFERENCES journal_entries(entry_date) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS habit_definitions (
    id         INTEGER PRIMARY KEY AUTOINCREMENT,
    key        TEXT NOT NULL UNIQUE,
    label      TEXT NOT NULL,
    is_active  INTEGER DEFAULT 1,
    sort_order INTEGER DEFAULT 0
);

CREATE TABLE IF NOT EXISTS habit_completions (
    id              INTEGER PRIMARY KEY AUTOINCREMENT,
    habit_key       TEXT NOT NULL,
    completion_date TEXT NOT NULL,
    is_done         INTEGER NOT NULL DEFAULT 0,
    UNIQUE(habit_key, completion_date)
);

CREATE TABLE IF NOT EXISTS reminders (
    id             INTEGER PRIMARY KEY AUTOINCREMENT,
    title          TEXT NOT NULL,
    message        TEXT,
    interval_hours REAL NOT NULL,
    is_enabled     INTEGER DEFAULT 1,
    start_time     TEXT,
    end_time       TEXT,
    last_triggered INTEGER,
    created_at     INTEGER NOT NULL,
    updated_at     INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS study_topics (
    id               INTEGER PRIMARY KEY AUTOINCREMENT,
    name             TEXT NOT NULL,
    description      TEXT,
    started_date     TEXT NOT NULL,
    is_active        INTEGER DEFAULT 1,
    custom_intervals TEXT,
    created_at       INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS topic_reviews (
    id             INTEGER PRIMARY KEY AUTOINCREMENT,
    topic_id       INTEGER NOT NULL,
    scheduled_date TEXT NOT NULL,
    review_stage   INTEGER NOT NULL,
    status         TEXT DEFAULT 'pending',
    completed_at   INTEGER,
    notes          TEXT,
    FOREIGN KEY(topic_id) REFERENCES study_topics(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS time_entries (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    task_name   TEXT NOT NULL,
    category    TEXT,
    start_time  INTEGER NOT NULL,
    end_time    INTEGER,
    duration_ms INTEGER DEFAULT 0,
    notes       TEXT,
    is_manual   INTEGER DEFAULT 0,
    created_at  INTEGER NOT NULL,
    updated_at  INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_time_entries_start ON time_entries(start_time);
CREATE INDEX IF NOT EXISTS idx_topic_reviews_date ON topic_reviews(scheduled_date, status);

CREATE TABLE IF NOT EXISTS app_settings (
    key        TEXT PRIMARY KEY,
    value      TEXT NOT NULL,
    updated_at INTEGER NOT NULL
);
"""

SEED_HABITS = [
    ('exercise', 'Exercise/Yoga', 0),
    ('meditation', 'Meditation', 1),
    ('reading', 'Reading (Books)', 2),
    ('learning', 'Learning (Additional)', 3),
    ('ignite_rd', 'IgniteRD', 4),
    ('sleep_8hr', '8hr Sleep', 5),
    ('no_social_media', 'No Social Media', 6),
]


def init_db(db_path: str) -> int:
    os.makedirs(os.path.dirname(db_path), exist_ok=True)
    conn = sqlite3.connect(db_path)
    try:
        conn.executescript(DDL)
        for key, label, order in SEED_HABITS:
            conn.execute(
                "INSERT OR IGNORE INTO habit_definitions(key, label, sort_order) VALUES (?,?,?)",
                (key, label, order),
            )
        conn.execute(
            "INSERT OR REPLACE INTO schema_meta(key, value) VALUES ('version', ?)",
            (str(SCHEMA_VERSION),),
        )
        conn.commit()
    finally:
        conn.close()
    return SCHEMA_VERSION
