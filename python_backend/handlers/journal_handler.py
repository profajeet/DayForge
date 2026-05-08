import time
from ..db.connection import get_db


def save_journal(data: dict) -> dict:
    db = get_db()
    now = int(time.time() * 1000)
    entry_date = data['entry_date']

    db.execute("""
        INSERT INTO journal_entries (
            entry_date, day_of_week, wake_time, sleep_time,
            energy_level, mental_state, wins, improvement,
            tomorrow_plan, blockers, phd_hours_est, startup_hours_est,
            other_hours_est, capture_notes, eod_phd_status,
            eod_startup_status, eod_filled, created_at, updated_at
        ) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
        ON CONFLICT(entry_date) DO UPDATE SET
            day_of_week=excluded.day_of_week,
            wake_time=excluded.wake_time,
            sleep_time=excluded.sleep_time,
            energy_level=excluded.energy_level,
            mental_state=excluded.mental_state,
            wins=excluded.wins,
            improvement=excluded.improvement,
            tomorrow_plan=excluded.tomorrow_plan,
            blockers=excluded.blockers,
            phd_hours_est=excluded.phd_hours_est,
            startup_hours_est=excluded.startup_hours_est,
            other_hours_est=excluded.other_hours_est,
            capture_notes=excluded.capture_notes,
            eod_phd_status=excluded.eod_phd_status,
            eod_startup_status=excluded.eod_startup_status,
            eod_filled=excluded.eod_filled,
            updated_at=excluded.updated_at
    """, (
        entry_date,
        data.get('day_of_week'),
        data.get('wake_time'),
        data.get('sleep_time'),
        data.get('energy_level'),
        data.get('mental_state'),
        data.get('wins'),
        data.get('improvement'),
        data.get('tomorrow_plan'),
        data.get('blockers'),
        data.get('phd_hours_est'),
        data.get('startup_hours_est'),
        data.get('other_hours_est'),
        data.get('capture_notes'),
        data.get('eod_phd_status'),
        data.get('eod_startup_status'),
        1 if data.get('eod_filled') else 0,
        now, now,
    ))

    # Upsert hourly blocks
    for block in data.get('hourly_blocks', []):
        db.execute("""
            INSERT INTO hourly_blocks(journal_date, hour, plan_text, actual_text)
            VALUES (?,?,?,?)
            ON CONFLICT(journal_date, hour) DO UPDATE SET
                plan_text=excluded.plan_text,
                actual_text=excluded.actual_text
        """, (entry_date, block['hour'], block.get('plan_text'), block.get('actual_text')))

    # Replace todo items: delete old, insert new
    db.execute("DELETE FROM todo_items WHERE journal_date=?", (entry_date,))
    for i, item in enumerate(data.get('todo_items', [])):
        db.execute("""
            INSERT INTO todo_items(journal_date, priority, text, is_done, sort_order)
            VALUES (?,?,?,?,?)
        """, (entry_date, item.get('priority', 'p3'), item['text'],
              1 if item.get('is_done') else 0, i))

    db.commit()
    return {'entry_date': entry_date}


def get_journal(data: dict) -> dict:
    db = get_db()
    entry_date = data['date']

    row = db.execute(
        "SELECT * FROM journal_entries WHERE entry_date=?", (entry_date,)
    ).fetchone()
    if not row:
        return {}

    result = dict(row)

    blocks = db.execute(
        "SELECT hour, plan_text, actual_text FROM hourly_blocks WHERE journal_date=? ORDER BY hour",
        (entry_date,)
    ).fetchall()
    result['hourly_blocks'] = [dict(b) for b in blocks]

    todos = db.execute(
        "SELECT priority, text, is_done, sort_order FROM todo_items WHERE journal_date=? ORDER BY sort_order",
        (entry_date,)
    ).fetchall()
    result['todo_items'] = [dict(t) for t in todos]

    habits = db.execute(
        "SELECT habit_key, is_done FROM habit_completions WHERE completion_date=?",
        (entry_date,)
    ).fetchall()
    result['habit_completions'] = {h['habit_key']: bool(h['is_done']) for h in habits}

    return result


def get_journal_list(data: dict) -> list:
    db = get_db()
    year = data.get('year')
    month = data.get('month')

    if year and month:
        pattern = f"{year}-{str(month).zfill(2)}-%"
        rows = db.execute(
            "SELECT entry_date, eod_filled FROM journal_entries WHERE entry_date LIKE ? ORDER BY entry_date DESC",
            (pattern,)
        ).fetchall()
    else:
        rows = db.execute(
            "SELECT entry_date, eod_filled FROM journal_entries ORDER BY entry_date DESC LIMIT 60"
        ).fetchall()

    return [{'entry_date': r['entry_date'], 'has_eod': bool(r['eod_filled'])} for r in rows]
