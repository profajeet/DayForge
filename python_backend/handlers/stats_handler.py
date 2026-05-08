from ..db.connection import get_db


def get_stats(data: dict) -> dict:
    stat_type = data.get('stat_type')
    if stat_type == 'habit_streaks':
        return _habit_streaks(data)
    elif stat_type == 'habit_completion_rates':
        return _habit_completion_rates(data)
    elif stat_type == 'time_distribution':
        return _time_distribution(data)
    elif stat_type == 'topic_review_history':
        return _topic_review_history(data)
    raise ValueError(f"Unknown stat_type: {stat_type}")


def _habit_streaks(data: dict) -> dict:
    db = get_db()
    habits = db.execute(
        "SELECT key FROM habit_definitions WHERE is_active=1"
    ).fetchall()

    result = {}
    for h in habits:
        key = h['key']
        rows = db.execute("""
            SELECT completion_date, is_done
            FROM habit_completions
            WHERE habit_key=? AND is_done=1
            ORDER BY completion_date DESC
        """, (key,)).fetchall()

        dates = [r['completion_date'] for r in rows]
        current = _calc_current_streak(dates)
        longest = _calc_longest_streak(dates)
        result[key] = {'current': current, 'longest': longest}

    return result


def _calc_current_streak(dates: list) -> int:
    from datetime import date, timedelta
    if not dates:
        return 0
    today = date.today()
    streak = 0
    check = today
    date_set = set(dates)
    while check.isoformat() in date_set:
        streak += 1
        check -= timedelta(days=1)
    return streak


def _calc_longest_streak(dates: list) -> int:
    from datetime import date, timedelta
    if not dates:
        return 0
    sorted_dates = sorted(set(dates))
    longest = 1
    current = 1
    for i in range(1, len(sorted_dates)):
        d1 = date.fromisoformat(sorted_dates[i - 1])
        d2 = date.fromisoformat(sorted_dates[i])
        if (d2 - d1).days == 1:
            current += 1
            longest = max(longest, current)
        else:
            current = 1
    return longest


def _habit_completion_rates(data: dict) -> dict:
    db = get_db()
    date_from = data.get('date_from', '2020-01-01')
    date_to = data.get('date_to', '2099-12-31')

    rows = db.execute("""
        SELECT habit_key,
               COUNT(*) as total,
               SUM(is_done) as completed
        FROM habit_completions
        WHERE completion_date BETWEEN ? AND ?
        GROUP BY habit_key
    """, (date_from, date_to)).fetchall()

    return {
        r['habit_key']: {
            'total': r['total'],
            'completed': r['completed'],
            'rate': round(r['completed'] / r['total'] * 100, 1) if r['total'] else 0,
        }
        for r in rows
    }


def _time_distribution(data: dict) -> list:
    db = get_db()
    date_from = data.get('date_from')
    date_to = data.get('date_to')

    clauses = []
    params = []
    if date_from:
        from datetime import datetime
        clauses.append("start_time >= ?")
        params.append(int(datetime.fromisoformat(date_from).timestamp() * 1000))
    if date_to:
        from datetime import datetime
        clauses.append("start_time <= ?")
        params.append(int(datetime.fromisoformat(date_to).replace(
            hour=23, minute=59, second=59).timestamp() * 1000))

    where = ("WHERE " + " AND ".join(clauses)) if clauses else ""
    rows = db.execute(
        f"""SELECT category, SUM(duration_ms) as total_ms
            FROM time_entries {where}
            WHERE end_time IS NOT NULL
            GROUP BY category""",
        params
    ).fetchall()
    return [{'category': r['category'] or 'Uncategorized', 'total_ms': r['total_ms']} for r in rows]


def _topic_review_history(data: dict) -> list:
    db = get_db()
    rows = db.execute("""
        SELECT st.name, tr.scheduled_date, tr.status, tr.review_stage
        FROM topic_reviews tr
        JOIN study_topics st ON st.id = tr.topic_id
        ORDER BY tr.scheduled_date DESC
        LIMIT 100
    """).fetchall()
    return [dict(r) for r in rows]
