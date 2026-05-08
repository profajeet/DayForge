import time
import json
from datetime import date, timedelta
from ..db.connection import get_db

DEFAULT_INTERVALS = [3, 7, 15]


def add_study_topic(data: dict) -> dict:
    db = get_db()
    now = int(time.time() * 1000)
    intervals = data.get('custom_intervals', DEFAULT_INTERVALS)
    started = data.get('started_date', date.today().isoformat())

    cur = db.execute("""
        INSERT INTO study_topics(name, description, started_date, custom_intervals, created_at)
        VALUES (?,?,?,?,?)
    """, (data['name'], data.get('description'), started,
          json.dumps(intervals), now))
    topic_id = cur.lastrowid

    start_date = date.fromisoformat(started)
    review_dates = []
    for stage, days in enumerate(intervals, start=1):
        scheduled = (start_date + timedelta(days=days)).isoformat()
        db.execute("""
            INSERT INTO topic_reviews(topic_id, scheduled_date, review_stage)
            VALUES (?,?,?)
        """, (topic_id, scheduled, stage))
        review_dates.append(scheduled)

    db.commit()
    return {'id': topic_id, 'review_dates': review_dates}


def mark_review(data: dict) -> dict:
    db = get_db()
    now = int(time.time() * 1000)
    action = data['action']   # 'done' | 'skip_today' | 'skip_all'
    review_id = data['review_id']

    if action == 'done':
        db.execute(
            "UPDATE topic_reviews SET status='done', completed_at=? WHERE id=?",
            (now, review_id)
        )
        next_date = None
    elif action == 'skip_today':
        row = db.execute(
            "SELECT scheduled_date FROM topic_reviews WHERE id=?", (review_id,)
        ).fetchone()
        if row:
            current = date.fromisoformat(row['scheduled_date'])
            next_date = (current + timedelta(days=1)).isoformat()
            db.execute(
                "UPDATE topic_reviews SET scheduled_date=? WHERE id=?",
                (next_date, review_id)
            )
        else:
            next_date = None
    elif action == 'skip_all':
        row = db.execute(
            "SELECT topic_id FROM topic_reviews WHERE id=?", (review_id,)
        ).fetchone()
        if row:
            db.execute(
                "UPDATE topic_reviews SET status='skipped_all' WHERE topic_id=? AND status='pending'",
                (row['topic_id'],)
            )
        next_date = None

    db.commit()
    return {'next_review_date': next_date}


def get_due_topics(data: dict) -> list:
    db = get_db()
    target_date = data.get('date', date.today().isoformat())
    rows = db.execute("""
        SELECT tr.id as review_id, tr.topic_id, tr.scheduled_date,
               tr.review_stage, st.name, st.description
        FROM topic_reviews tr
        JOIN study_topics st ON st.id = tr.topic_id
        WHERE tr.scheduled_date <= ? AND tr.status = 'pending' AND st.is_active = 1
        ORDER BY tr.scheduled_date
    """, (target_date,)).fetchall()
    return [dict(r) for r in rows]


def list_study_topics(data: dict) -> list:
    db = get_db()
    rows = db.execute(
        "SELECT * FROM study_topics WHERE is_active=1 ORDER BY created_at DESC"
    ).fetchall()
    topics = []
    for r in rows:
        t = dict(r)
        t['custom_intervals'] = json.loads(t['custom_intervals'] or '[]')
        pending = db.execute(
            "SELECT COUNT(*) as cnt FROM topic_reviews WHERE topic_id=? AND status='pending'",
            (t['id'],)
        ).fetchone()['cnt']
        t['pending_reviews'] = pending
        topics.append(t)
    return topics
