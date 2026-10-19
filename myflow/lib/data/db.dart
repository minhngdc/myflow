import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Một file SQLite trên máy. Đổi schema thì tăng [version] và viết onUpgrade (việc của TV1).
class AppDb {
  AppDb._(this.db);
  final Database db;

  static const int version = 3;

  static Future<AppDb> open() async {
    final dir = await getDatabasesPath();
    final db = await openDatabase(
      p.join(dir, 'myflow.db'),
      version: version,
      onCreate: (db, v) async {
        for (final s in schema) {
          await db.execute(s);
        }
        for (final s in schemaV2) {
          await db.execute(s);
        }
        for (final s in schemaV3) {
          await db.execute(s);
        }
      },
      onUpgrade: (db, from, to) async {
        if (from < 2) {
          for (final s in schemaV2) {
            await db.execute(s);
          }
        }
        if (from < 3) {
          for (final s in schemaV3) {
            await db.execute(s);
          }
        }
      },
    );
    return AppDb._(db);
  }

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
      until_at INTEGER, source_id TEXT, team_id TEXT, is_private INTEGER NOT NULL DEFAULT 0)''',
    'CREATE INDEX idx_events_start ON events(start_at)',
    '''CREATE TABLE event_exceptions(
      id TEXT PRIMARY KEY, event_id TEXT NOT NULL, original_date INTEGER NOT NULL, action TEXT NOT NULL,
      new_start INTEGER, new_end INTEGER, new_location TEXT, source_id TEXT)''',
    'CREATE INDEX idx_exceptions_event ON event_exceptions(event_id, original_date)',
    '''CREATE TABLE tasks(
      id TEXT PRIMARY KEY, title TEXT NOT NULL, due_at INTEGER, estimate_min INTEGER NOT NULL DEFAULT 60,
      priority INTEGER NOT NULL DEFAULT 2, done INTEGER NOT NULL DEFAULT 0, source_id TEXT,
      actual_min INTEGER, team_id TEXT)''',
    'CREATE INDEX idx_tasks_due ON tasks(done, due_at)',
    'CREATE TABLE teams(id TEXT PRIMARY KEY, name TEXT NOT NULL, my_role TEXT, created_at INTEGER NOT NULL)',
    '''CREATE TABLE members(
      id TEXT PRIMARY KEY, team_id TEXT NOT NULL, name TEXT NOT NULL, share_level TEXT,
      installed INTEGER NOT NULL DEFAULT 0, availability_code TEXT)''',
    'CREATE TABLE asks(id TEXT PRIMARY KEY, team_id TEXT NOT NULL, code TEXT NOT NULL, created_at INTEGER NOT NULL)',
    '''CREATE TABLE replies(
      id TEXT PRIMARY KEY, ask_id TEXT NOT NULL, name TEXT NOT NULL, code TEXT NOT NULL, received_at INTEGER NOT NULL)''',
    'CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT)',
  ];

  static const List<String> schemaV2 = [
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
    'CREATE INDEX idx_swap_requests_team ON swap_requests(team_id, created_at)',
    '''CREATE TABLE external_busy(
      id TEXT PRIMARY KEY, profile TEXT NOT NULL, start_at INTEGER NOT NULL, end_at INTEGER NOT NULL)''',
    'CREATE INDEX idx_external_busy_time ON external_busy(start_at, end_at)',
  ];

  /// Bản 3: dự án nhóm (D1, D2), loại nhóm (C6, C9), lời nhờ đổi ca gắn lời hỏi.
  static const List<String> schemaV3 = [
    '''CREATE TABLE projects(
      id TEXT PRIMARY KEY, title TEXT NOT NULL, team_id TEXT, due_at INTEGER NOT NULL,
      course TEXT, source_id TEXT, created_at INTEGER NOT NULL)''',
    'ALTER TABLE tasks ADD COLUMN project_id TEXT',
    'ALTER TABLE tasks ADD COLUMN assignee TEXT',
    'ALTER TABLE tasks ADD COLUMN offset_days INTEGER',
    'CREATE INDEX idx_tasks_project ON tasks(project_id)',
    "ALTER TABLE teams ADD COLUMN kind TEXT NOT NULL DEFAULT 'group'",
    'ALTER TABLE swap_requests ADD COLUMN ask_id TEXT',
  ];

  static const List<String> tables = [
    'sources',
    'extractions',
    'events',
    'event_exceptions',
    'tasks',
    'teams',
    'members',
    'asks',
    'replies',
    'settings',
    'issued_codes',
    'ask_options',
    'swap_requests',
    'external_busy',
    'projects',
  ];
}
