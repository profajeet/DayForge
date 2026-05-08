import time
from ..db.connection import get_db


def toggle_habit(data: dict) -> dict:
    db = get_db()
    now = int(time.time() * 1000)
    db.execute("""
        INSERT INTO habit_completions(habit_key, completion_date, is_done)
        VALUES (?,?,?)
        ON CONFLICT(habit_key, completion_date) DO UPDATE SET is_done=excluded.is_done
    """, (data['habit_key'], data['date'], 1 if data.get('value') else 0))
    db.commit()
    return {'ok': True}


def get_habit_definitions(data: dict) -> list:
    db = get_db()
    rows = db.execute(
        "SELECT key, label, is_active, sort_order FROM habit_definitions WHERE is_active=1 ORDER BY sort_order"
    ).fetchall()
    return [dict(r) for r in rows]


def get_habit_completions(data: dict) -> dict:
    db = get_db()
    date = data['date']
    rows = db.execute(
        "SELECT habit_key, is_done FROM habit_completions WHERE completion_date=?",
        (date,)
    ).fetchall()
    return {r['habit_key']: bool(r['is_done']) for r in rows}
