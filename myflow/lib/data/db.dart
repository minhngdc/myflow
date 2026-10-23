import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Một file SQLite trên máy (myflow.db). Đổi schema thì tăng [version] và viết bước nâng cấp.
class AppDb {
  AppDb._(this.db);
  final Database db;

  static const int version = 5;

  static Future<AppDb> open({String? path}) async {
    final db = await openDatabase(
      path ?? p.join(await getDatabasesPath(), 'myflow.db'),
      version: version,
      onCreate: (db, v) async {
        for (final s in schema) {
          await db.execute(s);
        }
      },
      onUpgrade: (db, from, to) async {
        if (from < 2) {
          for (final s in _upgradeV2) {
            await db.execute(s);
          }
        }
        if (from < 3) {
          for (final s in _upgradeV3) {
            await db.execute(s);
          }
        }
        if (from < 4) await _upgradeToV4(db);
        if (from < 5) {
          for (final s in _upgradeV5) {
            await db.execute(s);
          }
        }
      },
    );
    return AppDb._(db);
  }

  /// Schema hiện tại (bản 5), dùng khi cài mới.
  static const List<String> schema = [
    '''CREATE TABLE sources(
      id TEXT PRIMARY KEY, kind TEXT NOT NULL, uri TEXT, anchor_at INTEGER NOT NULL,
      ocr_text TEXT, blocks_json TEXT, doc_type TEXT, type_conf REAL)''',
    '''CREATE TABLE extractions(
      id TEXT PRIMARY KEY, source_id TEXT NOT NULL, kind TEXT NOT NULL, payload_json TEXT NOT NULL,
      confidence REAL, state TEXT NOT NULL, created_at INTEGER NOT NULL)''',
    'CREATE INDEX idx_extractions_state ON extractions(state, confidence)',
    '''CREATE TABLE events(
      id TEXT PRIMARY KEY, kind TEXT NOT NULL, title TEXT NOT NULL, location TEXT,
      start_at INTEGER NOT NULL, end_at INTEGER NOT NULL, weekly INTEGER NOT NULL DEFAULT 0,
      until_at INTEGER, source_id TEXT, team_id TEXT, is_private INTEGER NOT NULL DEFAULT 0,
      lunar INTEGER NOT NULL DEFAULT 0, pinned INTEGER NOT NULL DEFAULT 0, place TEXT)''',
    'CREATE INDEX idx_events_start ON events(start_at)',
    '''CREATE TABLE event_exceptions(
      id TEXT PRIMARY KEY, event_id TEXT NOT NULL, original_date INTEGER NOT NULL, action TEXT NOT NULL,
      new_start INTEGER, new_end INTEGER, new_location TEXT, source_id TEXT)''',
    'CREATE INDEX idx_exceptions_event ON event_exceptions(event_id, original_date)',
    '''CREATE TABLE teams(id TEXT PRIMARY KEY, name TEXT NOT NULL, my_role TEXT, created_at INTEGER NOT NULL,
      kind TEXT NOT NULL DEFAULT 'group')''',
    '''CREATE TABLE members(
      id TEXT PRIMARY KEY, team_id TEXT NOT NULL, name TEXT NOT NULL, share_level TEXT,
      installed INTEGER NOT NULL DEFAULT 0, availability_code TEXT)''',
    'CREATE TABLE asks(id TEXT PRIMARY KEY, team_id TEXT NOT NULL, code TEXT NOT NULL, created_at INTEGER NOT NULL)',
    '''CREATE TABLE replies(
      id TEXT PRIMARY KEY, ask_id TEXT NOT NULL, name TEXT NOT NULL, code TEXT NOT NULL, received_at INTEGER NOT NULL)''',
    'CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT)',
    '''CREATE TABLE issued_codes(
      code TEXT PRIMARY KEY, team_id TEXT, share_level TEXT NOT NULL,
      expires_at INTEGER NOT NULL, revoked INTEGER NOT NULL DEFAULT 0,
      created_at INTEGER NOT NULL)''',
    'CREATE INDEX idx_issued_codes_expiry ON issued_codes(expires_at)',
    'CREATE TABLE ask_options(id TEXT PRIMARY KEY, ask_id TEXT NOT NULL, label TEXT NOT NULL, ordinal INTEGER NOT NULL)',
    'CREATE INDEX idx_ask_options_ask ON ask_options(ask_id, ordinal)',
    '''CREATE TABLE external_busy(
      id TEXT PRIMARY KEY, profile TEXT NOT NULL, start_at INTEGER NOT NULL, end_at INTEGER NOT NULL)''',
    'CREATE INDEX idx_external_busy_time ON external_busy(start_at, end_at)',
    '''CREATE TABLE moments(
      id TEXT PRIMARY KEY, event_id TEXT, day INTEGER NOT NULL, photo_uri TEXT, emoji TEXT, note TEXT,
      created_at INTEGER NOT NULL)''',
    'CREATE INDEX idx_moments_day ON moments(day)',
    ..._weekLabels,
  ];

  /// Nhãn tự báo "tuần này đúng là vậy không?" (mục 10K2): chỉ trên máy, để chỉnh ngưỡng và đo độ khớp κ.
  static const List<String> _weekLabels = [
    '''CREATE TABLE week_labels(
      week TEXT PRIMARY KEY, app_state TEXT NOT NULL, user_label TEXT NOT NULL,
      theta_before REAL NOT NULL, theta_after REAL NOT NULL, created_at INTEGER NOT NULL)''',
  ];

  /// Bản 5 (vòng 10–11): điểm đến của chuyến đi, nhãn tuần.
  static const List<String> _upgradeV5 = [
    'ALTER TABLE events ADD COLUMN place TEXT',
    ..._weekLabels,
  ];

  static const List<String> _upgradeV2 = [
    '''CREATE TABLE issued_codes(
      code TEXT PRIMARY KEY, team_id TEXT, share_level TEXT NOT NULL,
      expires_at INTEGER NOT NULL, revoked INTEGER NOT NULL DEFAULT 0,
      created_at INTEGER NOT NULL)''',
    'CREATE INDEX idx_issued_codes_expiry ON issued_codes(expires_at)',
    'CREATE TABLE ask_options(id TEXT PRIMARY KEY, ask_id TEXT NOT NULL, label TEXT NOT NULL, ordinal INTEGER NOT NULL)',
    'CREATE INDEX idx_ask_options_ask ON ask_options(ask_id, ordinal)',
    '''CREATE TABLE swap_requests(
      id TEXT PRIMARY KEY, team_id TEXT NOT NULL, title TEXT NOT NULL,
      start_at INTEGER NOT NULL, end_at INTEGER NOT NULL, created_at INTEGER NOT NULL)''',
    '''CREATE TABLE external_busy(
      id TEXT PRIMARY KEY, profile TEXT NOT NULL, start_at INTEGER NOT NULL, end_at INTEGER NOT NULL)''',
    'CREATE INDEX idx_external_busy_time ON external_busy(start_at, end_at)',
  ];

  static const List<String> _upgradeV3 = [
    '''CREATE TABLE projects(
      id TEXT PRIMARY KEY, title TEXT NOT NULL, team_id TEXT, due_at INTEGER NOT NULL,
      course TEXT, source_id TEXT, created_at INTEGER NOT NULL)''',
    'ALTER TABLE tasks ADD COLUMN project_id TEXT',
    'ALTER TABLE tasks ADD COLUMN assignee TEXT',
    'ALTER TABLE tasks ADD COLUMN offset_days INTEGER',
    "ALTER TABLE teams ADD COLUMN kind TEXT NOT NULL DEFAULT 'group'",
  ];

  /// Bản 4 (vòng 9): bỏ to-do, dự án nhóm, nhờ đổi ca riêng. Việc chưa xong có hạn thành mốc hạn trên lịch;
  /// thêm lặp âm lịch, đếm ngược và khoảnh khắc.
  static Future<void> _upgradeToV4(Database db) async {
    await db.execute('ALTER TABLE events ADD COLUMN lunar INTEGER NOT NULL DEFAULT 0');
    await db.execute('ALTER TABLE events ADD COLUMN pinned INTEGER NOT NULL DEFAULT 0');
    await db.execute('''CREATE TABLE moments(
      id TEXT PRIMARY KEY, event_id TEXT, day INTEGER NOT NULL, photo_uri TEXT, emoji TEXT, note TEXT,
      created_at INTEGER NOT NULL)''');
    await db.execute('CREATE INDEX idx_moments_day ON moments(day)');
    final tasks = await db.query('tasks', where: 'done = 0 AND due_at IS NOT NULL AND (assignee IS NULL OR assignee = \'\')');
    for (final t in tasks) {
      await db.insert('events', {
        'id': t['id'],
        'kind': 'deadline',
        'title': t['title'],
        'start_at': t['due_at'],
        'end_at': t['due_at'],
        'weekly': 0,
        'source_id': t['source_id'],
        'is_private': 0,
        'lunar': 0,
        'pinned': 0,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
    // Mục chờ duyệt dạng "việc" thành mục "hạn nộp".
    final pending = await db.query('extractions', where: "kind = 'task'");
    for (final x in pending) {
      final p = jsonDecode(x['payload_json'] as String) as Map<String, dynamic>;
      final due = p['due'];
      await db.update(
        'extractions',
        {
          'kind': 'event',
          'payload_json': jsonEncode({
            ...p,
            'kind': 'deadline',
            'start': due,
            'end': due,
            'weekly': false,
            if (due == null) 'ask': 'Chưa rõ hạn. Vuốt lên để chọn ngày.',
          }),
        },
        where: 'id = ?',
        whereArgs: [x['id']],
      );
    }
    await db.execute("UPDATE teams SET kind = 'group' WHERE kind = 'class'");
    await db.execute('DROP TABLE IF EXISTS tasks');
    await db.execute('DROP TABLE IF EXISTS projects');
    await db.execute('DROP TABLE IF EXISTS swap_requests');
    await db.execute("DELETE FROM settings WHERE key IN ('k','profile','campuses','travel','pin_hash','pin_salt',"
        "'auth_done','rem_task')");
  }

  static const List<String> tables = [
    'sources',
    'extractions',
    'events',
    'event_exceptions',
    'teams',
    'members',
    'asks',
    'replies',
    'settings',
    'issued_codes',
    'ask_options',
    'external_busy',
    'moments',
    'week_labels',
  ];
}
