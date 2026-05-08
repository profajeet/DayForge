import time
from ..db.connection import get_db


def start_time_entry(data: dict) -> dict:
    db = get_db()
    now = int(time.time() * 1000)
    start = data.get('start_time', now)
    cur = db.execute("""
        INSERT INTO time_entries(task_name, category, start_time, created_at, updated_at)
        VALUES (?,?,?,?,?)
    """, (data['task_name'], data.get('category'), start, now, now))
    db.commit()
    return {'id': cur.lastrowid}


def stop_time_entry(data: dict) -> dict:
    db = get_db()
    now = int(time.time() * 1000)
    end = data.get('end_time', now)
    row = db.execute("SELECT start_time FROM time_entries WHERE id=?", (data['id'],)).fetchone()
    if not row:
        raise ValueError(f"Time entry {data['id']} not found")
    duration = end - row['start_time']
    db.execute("""
        UPDATE time_entries SET end_time=?, duration_ms=?, updated_at=? WHERE id=?
    """, (end, duration, now, data['id']))
    db.commit()
    return {'duration_ms': duration}


def save_manual_entry(data: dict) -> dict:
    db = get_db()
    now = int(time.time() * 1000)
    eid = data.get('id')
    start = data['start_time']
    end = data['end_time']
    duration = end - start

    if eid:
        db.execute("""
            UPDATE time_entries SET task_name=?, category=?, start_time=?,
            end_time=?, duration_ms=?, notes=?, updated_at=? WHERE id=?
        """, (data['task_name'], data.get('category'), start, end, duration,
              data.get('notes'), now, eid))
    else:
        cur = db.execute("""
            INSERT INTO time_entries(task_name, category, start_time, end_time,
            duration_ms, notes, is_manual, created_at, updated_at)
            VALUES (?,?,?,?,?,?,1,?,?)
        """, (data['task_name'], data.get('category'), start, end, duration,
              data.get('notes'), now, now))
        eid = cur.lastrowid

    db.commit()
    return {'id': eid}


def delete_time_entry(data: dict) -> dict:
    db = get_db()
    db.execute("DELETE FROM time_entries WHERE id=?", (data['id'],))
    db.commit()
    return {'ok': True}


def get_time_entries(data: dict) -> list:
    db = get_db()
    date_from = data.get('date_from')
    date_to = data.get('date_to')
    category = data.get('category')

    # Convert ISO date strings to epoch ms boundaries
    def date_to_ms(d: str, end_of_day=False) -> int:
        from datetime import datetime
        dt = datetime.fromisoformat(d)
        if end_of_day:
            dt = dt.replace(hour=23, minute=59, second=59)
        return int(dt.timestamp() * 1000)

    params = []
    clauses = []
    if date_from:
        clauses.append("start_time >= ?")
        params.append(date_to_ms(date_from))
    if date_to:
        clauses.append("start_time <= ?")
        params.append(date_to_ms(date_to, end_of_day=True))
    if category:
        clauses.append("category = ?")
        params.append(category)

    where = ("WHERE " + " AND ".join(clauses)) if clauses else ""
    rows = db.execute(
        f"SELECT * FROM time_entries {where} ORDER BY start_time DESC",
        params
    ).fetchall()
    return [dict(r) for r in rows]
