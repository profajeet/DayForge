import time
from ..db.connection import get_db


def save_reminder(data: dict) -> dict:
    db = get_db()
    now = int(time.time() * 1000)
    rid = data.get('id')

    if rid:
        db.execute("""
            UPDATE reminders SET title=?, message=?, interval_hours=?,
            is_enabled=?, start_time=?, end_time=?, updated_at=?
            WHERE id=?
        """, (data['title'], data.get('message'), data['interval_hours'],
              1 if data.get('is_enabled', True) else 0,
              data.get('start_time'), data.get('end_time'), now, rid))
    else:
        cur = db.execute("""
            INSERT INTO reminders(title, message, interval_hours, is_enabled,
            start_time, end_time, created_at, updated_at)
            VALUES (?,?,?,?,?,?,?,?)
        """, (data['title'], data.get('message'), data['interval_hours'],
              1 if data.get('is_enabled', True) else 0,
              data.get('start_time'), data.get('end_time'), now, now))
        rid = cur.lastrowid

    db.commit()
    return {'id': rid}


def delete_reminder(data: dict) -> dict:
    db = get_db()
    db.execute("DELETE FROM reminders WHERE id=?", (data['id'],))
    db.commit()
    return {'ok': True}


def list_reminders(data: dict) -> list:
    db = get_db()
    rows = db.execute(
        "SELECT * FROM reminders ORDER BY created_at DESC"
    ).fetchall()
    return [dict(r) for r in rows]
