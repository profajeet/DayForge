from .handlers import (
    journal_handler,
    habit_handler,
    reminder_handler,
    study_handler,
    time_entry_handler,
    stats_handler,
    export_handler,
)
from .db.schema import init_db
import os

_ROUTES = {
    'save_journal':         journal_handler.save_journal,
    'get_journal':          journal_handler.get_journal,
    'get_journal_list':     journal_handler.get_journal_list,
    'toggle_habit':         habit_handler.toggle_habit,
    'get_habit_definitions': habit_handler.get_habit_definitions,
    'get_habit_completions': habit_handler.get_habit_completions,
    'save_reminder':        reminder_handler.save_reminder,
    'delete_reminder':      reminder_handler.delete_reminder,
    'list_reminders':       reminder_handler.list_reminders,
    'add_study_topic':      study_handler.add_study_topic,
    'mark_review':          study_handler.mark_review,
    'get_due_topics':       study_handler.get_due_topics,
    'list_study_topics':    study_handler.list_study_topics,
    'start_time_entry':     time_entry_handler.start_time_entry,
    'stop_time_entry':      time_entry_handler.stop_time_entry,
    'save_manual_entry':    time_entry_handler.save_manual_entry,
    'delete_time_entry':    time_entry_handler.delete_time_entry,
    'get_time_entries':     time_entry_handler.get_time_entries,
    'get_stats':            stats_handler.get_stats,
    'export_data':          export_handler.export_data,
}


def route_command(command: str, data: dict):
    if command == 'init_db':
        db_path = os.environ.get('MYTRACKER_DB_PATH', '')
        if not db_path:
            raise ValueError('MYTRACKER_DB_PATH not set')
        version = init_db(db_path)
        return {'schema_version': version}

    handler = _ROUTES.get(command)
    if not handler:
        raise ValueError(f"Unknown command: '{command}'")
    return handler(data)
