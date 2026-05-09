import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart' as sqflite_native;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'python_bridge.dart';

/// Mobile/desktop fallback: executes all operations in Dart using sqflite.
class DartBridge implements PythonBridge {
  Database? _db;

  Future<Database> _getDb() async {
    if (_db != null) return _db!;

    final String dbPath;
    final DatabaseFactory factory;

    if (Platform.isAndroid || Platform.isIOS) {
      factory = sqflite_native.databaseFactory;
      final dbsDir = await sqflite_native.getDatabasesPath();
      dbPath = p.join(dbsDir, 'mytracker.db');
    } else {
      sqfliteFfiInit();
      factory = databaseFactoryFfi;
      final dir = await getApplicationDocumentsDirectory();
      dbPath = p.join(dir.path, 'mytracker.db');
    }

    _db = await factory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 3,
        onCreate: _createSchema,
        onUpgrade: _migrateSchema,
        onOpen: (db) async {
          await db.rawQuery('PRAGMA journal_mode=WAL');
          await db.execute('PRAGMA foreign_keys=ON');
        },
      ),
    );
    return _db!;
  }

  Future<void> _createSchema(Database db, int version) async {
    const ddl = [
      '''CREATE TABLE IF NOT EXISTS schema_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)''',
      '''CREATE TABLE IF NOT EXISTS journal_entries (
          id INTEGER PRIMARY KEY AUTOINCREMENT, entry_date TEXT NOT NULL UNIQUE,
          day_of_week TEXT, wake_time TEXT, sleep_time TEXT,
          energy_level INTEGER, mental_state TEXT, wins TEXT, improvement TEXT,
          tomorrow_plan TEXT, blockers TEXT, phd_hours_est REAL,
          startup_hours_est REAL, other_hours_est REAL, capture_notes TEXT,
          eod_phd_status TEXT, eod_startup_status TEXT, eod_filled INTEGER DEFAULT 0,
          created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)''',
      '''CREATE TABLE IF NOT EXISTS hourly_blocks (
          id INTEGER PRIMARY KEY AUTOINCREMENT, journal_date TEXT NOT NULL,
          hour INTEGER NOT NULL, plan_text TEXT, actual_text TEXT,
          UNIQUE(journal_date, hour))''',
      '''CREATE TABLE IF NOT EXISTS todo_items (
          id INTEGER PRIMARY KEY AUTOINCREMENT, journal_date TEXT NOT NULL,
          priority TEXT NOT NULL, text TEXT NOT NULL,
          is_done INTEGER DEFAULT 0, sort_order INTEGER DEFAULT 0)''',
      '''CREATE TABLE IF NOT EXISTS habit_definitions (
          id INTEGER PRIMARY KEY AUTOINCREMENT, key TEXT NOT NULL UNIQUE,
          label TEXT NOT NULL, is_active INTEGER DEFAULT 1, sort_order INTEGER DEFAULT 0)''',
      '''CREATE TABLE IF NOT EXISTS habit_completions (
          id INTEGER PRIMARY KEY AUTOINCREMENT, habit_key TEXT NOT NULL,
          completion_date TEXT NOT NULL, is_done INTEGER NOT NULL DEFAULT 0,
          UNIQUE(habit_key, completion_date))''',
      '''CREATE TABLE IF NOT EXISTS reminders (
          id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL, message TEXT,
          interval_hours REAL NOT NULL, is_enabled INTEGER DEFAULT 1,
          start_time TEXT, end_time TEXT, last_triggered INTEGER,
          created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)''',
      '''CREATE TABLE IF NOT EXISTS study_topics (
          id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
          description TEXT, started_date TEXT NOT NULL, is_active INTEGER DEFAULT 1,
          custom_intervals TEXT, created_at INTEGER NOT NULL)''',
      '''CREATE TABLE IF NOT EXISTS topic_reviews (
          id INTEGER PRIMARY KEY AUTOINCREMENT, topic_id INTEGER NOT NULL,
          scheduled_date TEXT NOT NULL, review_stage INTEGER NOT NULL,
          status TEXT DEFAULT 'pending', completed_at INTEGER, notes TEXT)''',
      '''CREATE TABLE IF NOT EXISTS time_entries (
          id INTEGER PRIMARY KEY AUTOINCREMENT, task_name TEXT NOT NULL,
          category TEXT, start_time INTEGER NOT NULL, end_time INTEGER,
          duration_ms INTEGER DEFAULT 0, notes TEXT, is_manual INTEGER DEFAULT 0,
          created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)''',
      '''CREATE TABLE IF NOT EXISTS app_settings (
          key TEXT PRIMARY KEY, value TEXT NOT NULL, updated_at INTEGER NOT NULL)''',
      '''CREATE TABLE IF NOT EXISTS period_definitions (
          id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE,
          start_time TEXT NOT NULL, end_time TEXT NOT NULL,
          is_active INTEGER DEFAULT 1, sort_order INTEGER DEFAULT 0)''',
      '''CREATE TABLE IF NOT EXISTS period_checkins (
          id INTEGER PRIMARY KEY AUTOINCREMENT, journal_date TEXT NOT NULL,
          period_name TEXT NOT NULL, what_done TEXT NOT NULL DEFAULT '',
          UNIQUE(journal_date, period_name))''',
      '''CREATE TABLE IF NOT EXISTS reflections (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          journal_date TEXT NOT NULL,
          content TEXT NOT NULL,
          created_at INTEGER NOT NULL)''',
    ];

    for (final sql in ddl) {
      await db.execute(sql);
    }

    await _seedData(db);
  }

  Future<void> _migrateSchema(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('''CREATE TABLE IF NOT EXISTS period_definitions (
          id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE,
          start_time TEXT NOT NULL, end_time TEXT NOT NULL,
          is_active INTEGER DEFAULT 1, sort_order INTEGER DEFAULT 0)''');
      await db.execute('''CREATE TABLE IF NOT EXISTS period_checkins (
          id INTEGER PRIMARY KEY AUTOINCREMENT, journal_date TEXT NOT NULL,
          period_name TEXT NOT NULL, what_done TEXT NOT NULL DEFAULT '',
          UNIQUE(journal_date, period_name))''');
      await _seedPeriodDefinitions(db);
    }
    if (oldVersion < 3) {
      await db.execute('''CREATE TABLE IF NOT EXISTS reflections (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          journal_date TEXT NOT NULL,
          content TEXT NOT NULL,
          created_at INTEGER NOT NULL)''');
    }
  }

  Future<void> _seedData(Database db) async {
    const habits = [
      {'key': 'exercise', 'label': 'Exercise/Yoga', 'sort_order': 0},
      {'key': 'meditation', 'label': 'Meditation', 'sort_order': 1},
      {'key': 'reading', 'label': 'Reading (Books)', 'sort_order': 2},
      {'key': 'learning', 'label': 'Learning (Additional)', 'sort_order': 3},
      {'key': 'ignite_rd', 'label': 'IgniteRD', 'sort_order': 4},
      {'key': 'sleep_8hr', 'label': '8hr Sleep', 'sort_order': 5},
      {'key': 'no_social_media', 'label': 'No Social Media', 'sort_order': 6},
    ];
    for (final h in habits) {
      await db.insert('habit_definitions', h,
          conflictAlgorithm: ConflictAlgorithm.ignore);
    }
    await _seedPeriodDefinitions(db);
  }

  Future<void> _seedPeriodDefinitions(Database db) async {
    const periods = [
      {'name': 'Morning', 'start_time': '06:00', 'end_time': '12:00', 'sort_order': 0},
      {'name': 'Afternoon', 'start_time': '12:00', 'end_time': '17:00', 'sort_order': 1},
      {'name': 'Evening', 'start_time': '17:00', 'end_time': '21:00', 'sort_order': 2},
    ];
    for (final period in periods) {
      await db.insert('period_definitions', period,
          conflictAlgorithm: ConflictAlgorithm.ignore);
    }
  }

  @override
  Future<Map<String, dynamic>> invoke({
    required String command,
    required Map<String, dynamic> data,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final db = await _getDb();
    switch (command) {
      case 'init_db':
        return {'schema_version': 2};
      case 'get_habit_definitions':
        return _getHabitDefs(db);
      case 'get_habit_completions':
        return _getHabitCompletions(db, data);
      case 'toggle_habit':
        return _toggleHabit(db, data);
      case 'get_journal_list':
        return _getJournalList(db, data);
      case 'get_journal':
        return _getJournal(db, data);
      case 'save_journal':
        return _saveJournal(db, data);
      case 'list_reminders':
        return _listReminders(db);
      case 'save_reminder':
        return _saveReminder(db, data);
      case 'delete_reminder':
        return _deleteReminder(db, data);
      case 'add_study_topic':
        return _addStudyTopic(db, data);
      case 'update_study_topic':
        return _updateStudyTopic(db, data);
      case 'mark_review':
        return _markReview(db, data);
      case 'list_study_topics':
        return _listStudyTopics(db);
      case 'list_pending_reviews':
        return _listPendingReviews(db);
      case 'get_due_topics':
        return _getDueTopics(db, data);
      case 'get_study_topic_reviews':
        return _getStudyTopicReviews(db, data);
      case 'get_time_entries':
        return _getTimeEntries(db, data);
      case 'start_time_entry':
        return _startTimeEntry(db, data);
      case 'stop_time_entry':
        return _stopTimeEntry(db, data);
      case 'save_manual_entry':
        return _saveManualEntry(db, data);
      case 'delete_time_entry':
        return _deleteTimeEntry(db, data);
      case 'get_period_definitions':
        return _getPeriodDefinitions(db);
      case 'save_period_definition':
        return _savePeriodDefinition(db, data);
      case 'delete_period_definition':
        return _deletePeriodDefinition(db, data);
      case 'get_period_checkins':
        return _getPeriodCheckins(db, data);
      case 'save_period_checkin':
        return _savePeriodCheckin(db, data);
      case 'get_todos_for_date':
        return _getTodosForDate(db, data);
      case 'get_reflections':
        return _getReflections(db, data);
      case 'add_reflection':
        return _addReflection(db, data);
      case 'delete_reflection':
        return _deleteReflection(db, data);
      case 'export_journals':
        return _exportJournals(db);
      case 'export_reflections':
        return _exportReflections(db);
      case 'replace_reflections_for_date':
        return _replaceReflectionsForDate(db, data);
      case 'get_stats':
        return _getStats(db, data);
      case 'export_data':
        throw UnsupportedError('Use export_journals command instead.');
      case 'clear_all_data':
        return _clearAllData(db);
      default:
        throw ArgumentError('Unknown command: $command');
    }
  }

  // ── Habits ────────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> _getHabitDefs(Database db) async {
    final rows = await db.query('habit_definitions',
        where: 'is_active=1', orderBy: 'sort_order');
    return {'items': rows};
  }

  Future<Map<String, dynamic>> _getHabitCompletions(
      Database db, Map<String, dynamic> data) async {
    final rows = await db.query('habit_completions',
        where: 'completion_date=?', whereArgs: [data['date']]);
    return {for (final r in rows) r['habit_key'] as String: r['is_done'] == 1};
  }

  Future<Map<String, dynamic>> _toggleHabit(
      Database db, Map<String, dynamic> data) async {
    await db.rawInsert('''
      INSERT INTO habit_completions(habit_key, completion_date, is_done)
      VALUES (?,?,?)
      ON CONFLICT(habit_key, completion_date) DO UPDATE SET is_done=excluded.is_done
    ''', [data['habit_key'], data['date'], data['value'] == true ? 1 : 0]);
    return {'ok': true};
  }

  // ── Journal ───────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> _getJournalList(
      Database db, Map<String, dynamic> data) async {
    final year = data['year'];
    final month = data['month'];
    List<Map<String, dynamic>> rows;
    if (year != null && month != null) {
      final pattern = "$year-${month.toString().padLeft(2, '0')}-%";
      rows = await db.query('journal_entries',
          columns: ['entry_date', 'eod_filled', 'wins', 'energy_level'],
          where: 'entry_date LIKE ?',
          whereArgs: [pattern],
          orderBy: 'entry_date DESC');
    } else {
      rows = await db.query('journal_entries',
          columns: ['entry_date', 'eod_filled', 'wins', 'energy_level'],
          orderBy: 'entry_date DESC');
    }
    return {
      'items': rows.map((r) => {
        'entry_date': r['entry_date'],
        'has_eod': r['eod_filled'] == 1,
        'wins': r['wins'],
        'energy_level': r['energy_level'],
      }).toList()
    };
  }

  Future<Map<String, dynamic>> _getJournal(
      Database db, Map<String, dynamic> data) async {
    final rows = await db.query('journal_entries',
        where: 'entry_date=?', whereArgs: [data['date']]);
    if (rows.isEmpty) return {};
    final result = Map<String, dynamic>.from(rows.first);
    final blocks = await db.query('hourly_blocks',
        where: 'journal_date=?',
        whereArgs: [data['date']],
        orderBy: 'hour');
    result['hourly_blocks'] = blocks;
    final todos = await db.query('todo_items',
        where: 'journal_date=?',
        whereArgs: [data['date']],
        orderBy: 'sort_order');
    result['todo_items'] = todos;
    final habits = await db.query('habit_completions',
        where: 'completion_date=?', whereArgs: [data['date']]);
    result['habit_completions'] = {
      for (final h in habits) h['habit_key'] as String: h['is_done'] == 1
    };
    return result;
  }

  Future<Map<String, dynamic>> _saveJournal(
      Database db, Map<String, dynamic> data) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final entryDate = data['entry_date'] as String;
    // Strip sub-table fields before inserting into journal_entries.
    final row = Map<String, dynamic>.from(data)
      ..remove('hourly_blocks')
      ..remove('todo_items')
      ..remove('habit_completions')
      ..['created_at'] = now
      ..['updated_at'] = now;

    await db.insert('journal_entries', row,
        conflictAlgorithm: ConflictAlgorithm.replace);

    for (final block in (data['hourly_blocks'] as List? ?? [])) {
      await db.rawInsert('''
        INSERT INTO hourly_blocks(journal_date, hour, plan_text, actual_text)
        VALUES (?,?,?,?)
        ON CONFLICT(journal_date, hour) DO UPDATE SET
          plan_text=excluded.plan_text, actual_text=excluded.actual_text
      ''', [entryDate, block['hour'], block['plan_text'], block['actual_text']]);
    }

    await db.delete('todo_items',
        where: 'journal_date=?', whereArgs: [entryDate]);
    final todoList = data['todo_items'] as List? ?? [];
    for (int i = 0; i < todoList.length; i++) {
      final item = todoList[i] as Map<String, dynamic>;
      await db.insert('todo_items', {
        'journal_date': entryDate,
        'priority': item['priority'] ?? 'none',
        'text': item['text'],
        'is_done': (item['is_done'] == true || item['is_done'] == 1) ? 1 : 0,
        'sort_order': i,
      });
    }

    // Upsert habit completions when provided (e.g. from Excel import).
    final habitList = (data['habit_completions'] as List? ?? [])
        .cast<Map<String, dynamic>>();
    for (final h in habitList) {
      await db.rawInsert('''
        INSERT INTO habit_completions(habit_key, completion_date, is_done)
        VALUES (?,?,?)
        ON CONFLICT(habit_key, completion_date)
        DO UPDATE SET is_done=excluded.is_done
      ''', [
        h['habit_key'] as String,
        entryDate,
        (h['is_done'] == true || h['is_done'] == 1) ? 1 : 0,
      ]);
    }

    return {'entry_date': entryDate};
  }

  // ── Todos for dashboard ───────────────────────────────────────────────────

  Future<Map<String, dynamic>> _getTodosForDate(
      Database db, Map<String, dynamic> data) async {
    final date = data['date'] as String?
        ?? DateTime.now().toIso8601String().substring(0, 10);
    final rows = await db.query('todo_items',
        where: 'journal_date=?',
        whereArgs: [date],
        orderBy: 'sort_order');
    return {'items': rows};
  }

  // ── Reflections ───────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> _getReflections(
      Database db, Map<String, dynamic> data) async {
    final date = data['date'] as String?
        ?? DateTime.now().toIso8601String().substring(0, 10);
    final rows = await db.query('reflections',
        where: 'journal_date=?',
        whereArgs: [date],
        orderBy: 'created_at ASC');
    return {'items': rows};
  }

  Future<Map<String, dynamic>> _addReflection(
      Database db, Map<String, dynamic> data) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final id = await db.insert('reflections', {
      'journal_date': data['journal_date'],
      'content': data['content'],
      'created_at': now,
    });
    return {'id': id, 'created_at': now};
  }

  Future<Map<String, dynamic>> _deleteReflection(
      Database db, Map<String, dynamic> data) async {
    await db.delete('reflections', where: 'id=?', whereArgs: [data['id']]);
    return {'ok': true};
  }

  Future<Map<String, dynamic>> _exportReflections(Database db) async {
    final rows = await db.rawQuery(
      'SELECT journal_date, content, created_at FROM reflections ORDER BY journal_date, created_at',
    );
    return {'items': rows.map((r) => Map<String, dynamic>.from(r)).toList()};
  }

  Future<Map<String, dynamic>> _replaceReflectionsForDate(
      Database db, Map<String, dynamic> data) async {
    final date = data['date'] as String;
    final items = (data['items'] as List? ?? []).cast<Map>();
    await db.delete('reflections', where: 'journal_date=?', whereArgs: [date]);
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final item in items) {
      await db.insert('reflections', {
        'journal_date': date,
        'content': item['content'] as String,
        'created_at': item['created_at'] as int? ?? now,
      });
    }
    return {'ok': true};
  }

  // ── Reminders ─────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> _listReminders(Database db) async {
    final rows = await db.query('reminders', orderBy: 'created_at DESC');
    return {'items': rows};
  }

  Future<Map<String, dynamic>> _saveReminder(
      Database db, Map<String, dynamic> data) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final id = data['id'] as int?;
    if (id != null) {
      await db.update(
          'reminders',
          {
            'title': data['title'],
            'message': data['message'],
            'interval_hours': data['interval_hours'],
            'is_enabled': data['is_enabled'] == true ? 1 : 0,
            'start_time': data['start_time'],
            'end_time': data['end_time'],
            'updated_at': now,
          },
          where: 'id=?',
          whereArgs: [id]);
      return {'id': id};
    } else {
      final newId = await db.insert('reminders', {
        'title': data['title'],
        'message': data['message'],
        'interval_hours': data['interval_hours'],
        'is_enabled': data['is_enabled'] == true ? 1 : 0,
        'start_time': data['start_time'],
        'end_time': data['end_time'],
        'created_at': now,
        'updated_at': now,
      });
      return {'id': newId};
    }
  }

  Future<Map<String, dynamic>> _deleteReminder(
      Database db, Map<String, dynamic> data) async {
    await db.delete('reminders', where: 'id=?', whereArgs: [data['id']]);
    return {'ok': true};
  }

  // ── Study topics ──────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> _listStudyTopics(Database db) async {
    final rows = await db.query('study_topics',
        orderBy: 'is_active DESC, created_at DESC');
    // Enrich with pending review count
    final enriched = <Map<String, dynamic>>[];
    for (final t in rows) {
      final topicId = t['id'] as int;
      final pending = await db.rawQuery(
          'SELECT COUNT(*) as cnt FROM topic_reviews WHERE topic_id=? AND status=\'pending\'',
          [topicId]);
      final intervals = t['custom_intervals'] as String? ?? '3,7,15';
      enriched.add({
        ...t,
        'pending_reviews': (pending.first['cnt'] as int? ?? 0),
        'intervals_display': intervals,
      });
    }
    return {'items': enriched};
  }

  Future<Map<String, dynamic>> _getDueTopics(
      Database db, Map<String, dynamic> data) async {
    final date = data['date'] as String?
        ?? DateTime.now().toIso8601String().substring(0, 10);
    final rows = await db.rawQuery('''
      SELECT tr.id as review_id, tr.topic_id, tr.scheduled_date,
             tr.review_stage, st.name, st.description
      FROM topic_reviews tr
      JOIN study_topics st ON st.id = tr.topic_id
      WHERE tr.scheduled_date <= ? AND tr.status = 'pending' AND st.is_active = 1
      ORDER BY tr.scheduled_date
    ''', [date]);
    return {'items': rows};
  }

  Future<Map<String, dynamic>> _getStudyTopicReviews(
      Database db, Map<String, dynamic> data) async {
    final topicId = data['topic_id'] as int;
    final rows = await db.query('topic_reviews',
        where: 'topic_id=?',
        whereArgs: [topicId],
        orderBy: 'scheduled_date');
    return {'items': rows};
  }

  Future<Map<String, dynamic>> _listPendingReviews(Database db) async {
    final rows = await db.rawQuery('''
      SELECT tr.id as review_id, tr.topic_id, tr.review_stage,
             tr.scheduled_date, st.name
      FROM topic_reviews tr
      JOIN study_topics st ON st.id = tr.topic_id
      WHERE tr.status = 'pending' AND st.is_active = 1
      ORDER BY tr.scheduled_date
    ''');
    return {'items': rows.map((r) => Map<String, dynamic>.from(r)).toList()};
  }

  Future<Map<String, dynamic>> _addStudyTopic(
      Database db, Map<String, dynamic> data) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final today = DateTime.now();
    final todayStr =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';

    final intervals = (data['custom_intervals'] as List?)
            ?.map((e) => e as int)
            .toList() ??
        [3, 7, 15];

    final topicId = await db.insert('study_topics', {
      'name': data['name'],
      'description': data['description'],
      'started_date': todayStr,
      'is_active': 1,
      'custom_intervals': intervals.join(','),
      'created_at': now,
    });

    final reviewDates = <String>[];
    for (int i = 0; i < intervals.length; i++) {
      final reviewDate = today.add(Duration(days: intervals[i]));
      final dateStr =
          '${reviewDate.year}-${reviewDate.month.toString().padLeft(2, '0')}-${reviewDate.day.toString().padLeft(2, '0')}';
      reviewDates.add(dateStr);
      await db.insert('topic_reviews', {
        'topic_id': topicId,
        'scheduled_date': dateStr,
        'review_stage': i + 1,
        'status': 'pending',
      });
    }
    return {'id': topicId, 'review_dates': reviewDates};
  }

  Future<Map<String, dynamic>> _updateStudyTopic(
      Database db, Map<String, dynamic> data) async {
    final id = data['id'] as int;
    final updates = <String, dynamic>{};
    if (data.containsKey('name')) updates['name'] = data['name'];
    if (data.containsKey('description')) updates['description'] = data['description'];
    if (data.containsKey('is_active')) updates['is_active'] = data['is_active'];
    if (data.containsKey('custom_intervals')) {
      final intervals = data['custom_intervals'];
      if (intervals is List) {
        updates['custom_intervals'] = intervals.join(',');
      } else {
        updates['custom_intervals'] = intervals.toString();
      }
    }
    if (updates.isNotEmpty) {
      await db.update('study_topics', updates, where: 'id=?', whereArgs: [id]);
    }
    return {'ok': true};
  }

  Future<Map<String, dynamic>> _markReview(
      Database db, Map<String, dynamic> data) async {
    final reviewId = data['review_id'] as int;
    final action = data['action'] as String;
    final now = DateTime.now().millisecondsSinceEpoch;

    switch (action) {
      case 'done':
        await db.update(
          'topic_reviews',
          {'status': 'done', 'completed_at': now},
          where: 'id=?',
          whereArgs: [reviewId],
        );
        return {'ok': true};

      case 'skip_today':
        final rows = await db.query('topic_reviews',
            where: 'id=?', whereArgs: [reviewId]);
        if (rows.isEmpty) return {'ok': false};
        final current = DateTime.parse(rows.first['scheduled_date'] as String);
        final next = current.add(const Duration(days: 1));
        final nextStr =
            '${next.year}-${next.month.toString().padLeft(2, '0')}-${next.day.toString().padLeft(2, '0')}';
        await db.update(
          'topic_reviews',
          {'scheduled_date': nextStr},
          where: 'id=?',
          whereArgs: [reviewId],
        );
        return {'next_review_date': nextStr};

      case 'skip_all':
        final rows = await db.query('topic_reviews',
            where: 'id=?', whereArgs: [reviewId]);
        if (rows.isEmpty) return {'ok': false};
        final topicId = rows.first['topic_id'] as int;
        await db.update(
          'topic_reviews',
          {'status': 'skipped_all'},
          where: 'topic_id=? AND status=?',
          whereArgs: [topicId, 'pending'],
        );
        // Keep is_active=1 so the topic still shows in All Topics.
        return {'ok': true};

      default:
        throw ArgumentError('Unknown mark_review action: $action');
    }
  }

  // ── Period definitions + check-ins ────────────────────────────────────────

  Future<Map<String, dynamic>> _getPeriodDefinitions(Database db) async {
    final rows = await db.query('period_definitions',
        where: 'is_active=1', orderBy: 'sort_order, start_time');
    return {'items': rows};
  }

  Future<Map<String, dynamic>> _savePeriodDefinition(
      Database db, Map<String, dynamic> data) async {
    final id = data['id'] as int?;
    if (id != null && id > 0) {
      await db.update(
          'period_definitions',
          {
            'name': data['name'],
            'start_time': data['start_time'],
            'end_time': data['end_time'],
            'is_active': (data['is_active'] as int?) ?? 1,
          },
          where: 'id=?',
          whereArgs: [id]);
      return {'id': id};
    } else {
      final maxOrder = await db.rawQuery(
          'SELECT COALESCE(MAX(sort_order), -1) as m FROM period_definitions');
      final nextOrder = ((maxOrder.first['m'] as int?) ?? -1) + 1;
      final newId = await db.insert('period_definitions', {
        'name': data['name'],
        'start_time': data['start_time'],
        'end_time': data['end_time'],
        'is_active': 1,
        'sort_order': nextOrder,
      });
      return {'id': newId};
    }
  }

  Future<Map<String, dynamic>> _deletePeriodDefinition(
      Database db, Map<String, dynamic> data) async {
    await db.delete('period_definitions',
        where: 'id=?', whereArgs: [data['id']]);
    return {'ok': true};
  }

  Future<Map<String, dynamic>> _getPeriodCheckins(
      Database db, Map<String, dynamic> data) async {
    final date = data['date'] as String?
        ?? DateTime.now().toIso8601String().substring(0, 10);
    final rows = await db.query('period_checkins',
        where: 'journal_date=?', whereArgs: [date]);
    return {'items': rows};
  }

  Future<Map<String, dynamic>> _savePeriodCheckin(
      Database db, Map<String, dynamic> data) async {
    final date = data['journal_date'] as String;
    final periodName = data['period_name'] as String;
    final whatDone = data['what_done'] as String? ?? '';
    await db.rawInsert('''
      INSERT INTO period_checkins(journal_date, period_name, what_done)
      VALUES(?,?,?)
      ON CONFLICT(journal_date, period_name) DO UPDATE SET what_done=excluded.what_done
    ''', [date, periodName, whatDone]);
    return {'ok': true};
  }

  // ── Time entries ──────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> _getTimeEntries(
      Database db, Map<String, dynamic> data) async {
    final rows = await db.query('time_entries',
        orderBy: 'start_time DESC', limit: 200);
    return {'items': rows};
  }

  Future<Map<String, dynamic>> _startTimeEntry(
      Database db, Map<String, dynamic> data) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final id = await db.insert('time_entries', {
      'task_name': data['task_name'],
      'category': data['category'],
      'start_time': data['start_time'] ?? now,
      'created_at': now,
      'updated_at': now,
    });
    return {'id': id};
  }

  Future<Map<String, dynamic>> _stopTimeEntry(
      Database db, Map<String, dynamic> data) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final end = data['end_time'] as int? ?? now;
    final rows = await db.query('time_entries',
        where: 'id=?', whereArgs: [data['id']]);
    if (rows.isEmpty) throw ArgumentError('Time entry not found');
    final duration = end - (rows.first['start_time'] as int);
    await db.update(
        'time_entries',
        {'end_time': end, 'duration_ms': duration, 'updated_at': now},
        where: 'id=?',
        whereArgs: [data['id']]);
    return {'duration_ms': duration};
  }

  Future<Map<String, dynamic>> _saveManualEntry(
      Database db, Map<String, dynamic> data) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final id = data['id'] as int?;
    final start = data['start_time'] as int;
    final end = data['end_time'] as int;
    final duration = end - start;

    if (id != null) {
      await db.update(
          'time_entries',
          {
            'task_name': data['task_name'],
            'category': data['category'],
            'start_time': start,
            'end_time': end,
            'duration_ms': duration,
            'notes': data['notes'],
            'updated_at': now,
          },
          where: 'id=?',
          whereArgs: [id]);
      return {'id': id};
    }
    // Skip insert if an entry with the same start_time already exists (import dedup)
    final dup = await db.query('time_entries',
        columns: ['id'], where: 'start_time=?', whereArgs: [start], limit: 1);
    if (dup.isNotEmpty) return {'id': dup.first['id'] as int};

    final newId = await db.insert('time_entries', {
      'task_name': data['task_name'],
      'category': data['category'],
      'start_time': start,
      'end_time': end,
      'duration_ms': duration,
      'notes': data['notes'],
      'is_manual': 1,
      'created_at': now,
      'updated_at': now,
    });
    return {'id': newId};
  }

  Future<Map<String, dynamic>> _deleteTimeEntry(
      Database db, Map<String, dynamic> data) async {
    await db.delete('time_entries', where: 'id=?', whereArgs: [data['id']]);
    return {'ok': true};
  }

  // ── Statistics ────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> _getStats(
      Database db, Map<String, dynamic> data) async {
    final type = data['stat_type'] as String? ?? '';
    switch (type) {
      case 'habit_streaks':
        return _habitStreaks(db);
      case 'time_distribution':
        return _timeDistribution(db, data);
      case 'energy_trend':
        return _energyTrend(db, data);
      case 'todo_completion':
        return _todoCompletion(db, data);
      default:
        return {};
    }
  }

  Future<Map<String, dynamic>> _habitStreaks(Database db) async {
    final defs = await db.query('habit_definitions',
        where: 'is_active=1', orderBy: 'sort_order');
    final result = <String, dynamic>{};

    // Date-only "today" — no hour/min/sec component, so subsequent stepping
    // never crosses a DST boundary or a sub-second drift.
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    String fmt(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
    final todayStr = fmt(today);

    for (final def in defs) {
      final key = def['key'] as String;
      final label = def['label'] as String? ?? key;

      final rows = await db.query('habit_completions',
          columns: ['completion_date'],
          where: 'habit_key=? AND is_done=1',
          whereArgs: [key],
          orderBy: 'completion_date DESC');

      // Trim and take first 10 chars to defend against any historical rows
      // that may have stored a full ISO timestamp instead of a date.
      final doneDates = rows
          .map((r) {
            final raw = (r['completion_date'] as String?)?.trim() ?? '';
            return raw.length >= 10 ? raw.substring(0, 10) : raw;
          })
          .where((s) => s.isNotEmpty)
          .toSet();

      // Current streak: walk back day-by-day from today (or yesterday if today
      // not done — 1-day grace so logging in the evening isn't required).
      int current = 0;
      int offset = doneDates.contains(todayStr) ? 0 : 1;
      while (true) {
        final cursor = DateTime(today.year, today.month, today.day - offset);
        if (doneDates.contains(fmt(cursor))) {
          current++;
          offset++;
        } else {
          break;
        }
      }

      // Longest streak: scan ascending, count consecutive runs
      final sorted = doneDates.toList()..sort();
      int longest = 0;
      int run = 0;
      DateTime? prev;
      for (final s in sorted) {
        DateTime? d;
        try {
          d = DateTime.parse(s);
        } catch (_) {
          continue;
        }
        if (prev != null && d.difference(prev).inDays == 1) {
          run++;
        } else {
          run = 1;
        }
        if (run > longest) longest = run;
        prev = d;
      }

      // Most recent completion date (for the UI to show "Last: X days ago")
      final mostRecent = sorted.isNotEmpty ? sorted.last : null;

      result[key] = {
        'label': label,
        'current': current,
        'longest': longest,
        'total': doneDates.length,
        'last_done': mostRecent,
      };
    }
    return result;
  }

  Future<Map<String, dynamic>> _timeDistribution(
      Database db, Map<String, dynamic> data) async {
    final dateFrom = data['date_from'] as String?;
    int? fromMs;
    if (dateFrom != null && dateFrom.isNotEmpty) {
      fromMs = DateTime.parse(dateFrom).millisecondsSinceEpoch;
    }

    final rows = fromMs != null
        ? await db.rawQuery('''
            SELECT COALESCE(NULLIF(category, ''), 'Uncategorized') AS category,
                   SUM(COALESCE(duration_ms, 0)) AS total_ms
            FROM time_entries
            WHERE start_time >= ? AND end_time IS NOT NULL
            GROUP BY category
            ORDER BY total_ms DESC
          ''', [fromMs])
        : await db.rawQuery('''
            SELECT COALESCE(NULLIF(category, ''), 'Uncategorized') AS category,
                   SUM(COALESCE(duration_ms, 0)) AS total_ms
            FROM time_entries
            WHERE end_time IS NOT NULL
            GROUP BY category
            ORDER BY total_ms DESC
          ''');

    return {'distribution': rows};
  }

  Future<Map<String, dynamic>> _energyTrend(
      Database db, Map<String, dynamic> data) async {
    final days = (data['days'] as int?) ?? 30;
    final cutoff = DateTime.now().subtract(Duration(days: days));
    final cutoffStr = cutoff.toIso8601String().substring(0, 10);

    final rows = await db.rawQuery('''
      SELECT entry_date, energy_level
      FROM journal_entries
      WHERE entry_date >= ? AND energy_level IS NOT NULL
      ORDER BY entry_date ASC
    ''', [cutoffStr]);

    return {'items': rows};
  }

  Future<Map<String, dynamic>> _todoCompletion(
      Database db, Map<String, dynamic> data) async {
    final days = (data['days'] as int?) ?? 30;
    final cutoff = DateTime.now().subtract(Duration(days: days));
    final cutoffStr = cutoff.toIso8601String().substring(0, 10);

    final rows = await db.rawQuery('''
      SELECT journal_date,
             COUNT(*) AS total,
             SUM(CASE WHEN is_done=1 THEN 1 ELSE 0 END) AS done
      FROM todo_items
      WHERE journal_date >= ?
      GROUP BY journal_date
      ORDER BY journal_date ASC
    ''', [cutoffStr]);

    return {'items': rows};
  }

  // ── Clear all user data ───────────────────────────────────────────────────

  Future<Map<String, dynamic>> _clearAllData(Database db) async {
    await db.transaction((txn) async {
      // Child tables first to respect FK constraints
      await txn.delete('habit_completions');
      await txn.delete('todo_items');
      await txn.delete('hourly_blocks');
      await txn.delete('period_checkins');
      await txn.delete('journal_entries');
      await txn.delete('topic_reviews');
      await txn.delete('study_topics');
      await txn.delete('time_entries');
      await txn.delete('reflections');
    });
    return {'ok': true};
  }

  // ── Export journals ───────────────────────────────────────────────────────

  Future<Map<String, dynamic>> _exportJournals(Database db) async {
    final entries = await db.query('journal_entries', orderBy: 'entry_date ASC');
    final result = <Map<String, dynamic>>[];

    for (final entry in entries) {
      final date = entry['entry_date'] as String;
      final todos = await db.query('todo_items',
          where: 'journal_date=?', whereArgs: [date], orderBy: 'sort_order');
      final habits = await db.query('habit_completions',
          where: 'completion_date=?', whereArgs: [date]);
      final checkins = await db.query('period_checkins',
          where: 'journal_date=?', whereArgs: [date]);

      result.add({
        ...entry,
        'todo_items': todos,
        'habit_completions': habits,
        'period_checkins': checkins,
      });
    }
    return {'items': result};
  }
}
