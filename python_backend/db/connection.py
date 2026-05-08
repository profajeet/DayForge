import sqlite3
import os
import threading

_local = threading.local()


def get_db() -> sqlite3.Connection:
    if not hasattr(_local, 'conn') or _local.conn is None:
        db_path = os.environ.get('MYTRACKER_DB_PATH', '')
        if not db_path:
            raise RuntimeError('MYTRACKER_DB_PATH not set')
        conn = sqlite3.connect(db_path)
        conn.row_factory = sqlite3.Row
        conn.execute('PRAGMA journal_mode=WAL')
        conn.execute('PRAGMA foreign_keys=ON')
        _local.conn = conn
    return _local.conn
