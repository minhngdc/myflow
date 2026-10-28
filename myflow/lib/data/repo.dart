import 'dart:convert';
import 'package:sqflite/sqflite.dart';

import '../domain/models.dart';
import '../domain/tasks.dart';
import 'app_data.dart';
import 'db.dart';

class Repo {
  Repo(AppDb app)
      : _database = app.db,
        _executor = app.db;

  Repo._(this._database, this._executor);

  final Database _database;
  final DatabaseExecutor _executor;
  DatabaseExecutor get _db => _executor;

  Future<T> transaction<T>(Future<T> Function(Repo repo) action) =>
      _database.transaction((txn) => action(Repo._(_database, txn)));

  Future<AppData> loadAll() async {
    final events =
        (await _db.query('events')).map((m) => CalEvent.fromMap(m)).toList();
    final exceptions = (await _db.query('event_exceptions'))
        .map((m) => EventException.fromMap(m))
        .toList();
    final pending = (await _db.query('extractions',
            where: 'state = ?',
            whereArgs: ['pending'],
            orderBy: 'confidence ASC'))
        .map((m) => Extraction.fromMap(m))
        .toList();
    final moments = (await _db.query('moments', orderBy: 'day'))
        .map((m) => Moment.fromMap(m))
        .toList();
    final tasks = (await _db.query('tasks', orderBy: 'due_at'))
        .map((m) => TaskItem.fromMap(m))
        .toList();
    return AppData(
      tasks: tasks,
      events: events,
      exceptions: exceptions,
      pending: pending,
      teams: await loadTeams(),
      settings: await settings(),
      moments: moments,
    );
  }

  Future<List<Team>> loadTeams() async {
    final teamRows = await _db.query('teams', orderBy: 'created_at');
    final memberRows = await _db.query('members');
    final askRows = await _db.query('asks', orderBy: 'created_at DESC');
    return teamRows.map((t) {
      final id = t['id'] as String;
      return Team(
        id: id,
        name: t['name'] as String,
        myRole: t['my_role'] as String? ?? 'member',
        kind: t['kind'] as String? ?? 'group',
        members: memberRows
            .where((m) => m['team_id'] == id)
            .map((m) => Member.fromMap(m))
            .toList(),
        asks: askRows
            .where((a) => a['team_id'] == id)
            .map((a) => AskRecord.fromMap(a))
            .toList(),
        createdAt: DateTime.fromMillisecondsSinceEpoch(t['created_at'] as int),
      );
    }).toList();
  }

  // ---- Sự kiện ----
  Future<void> insertEvent(CalEvent e) => _db.insert('events', e.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace);
  Future<void> deleteEvent(String id) async {
    await _db.delete('events', where: 'id = ?', whereArgs: [id]);
    await _db
        .delete('event_exceptions', where: 'event_id = ?', whereArgs: [id]);
  }

  /// Ảnh chụp một sự kiện kèm mọi ngoại lệ, để Hoàn tác đưa về đúng trạng thái trước khi sửa hoặc xoá.
  Future<EventSnapshot?> snapshotEvent(String id) async {
    final rows = await _db.query('events', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    final xs = await _db
        .query('event_exceptions', where: 'event_id = ?', whereArgs: [id]);
    return EventSnapshot(CalEvent.fromMap(rows.first),
        xs.map((m) => EventException.fromMap(m)).toList());
  }

  Future<void> restoreEvent(EventSnapshot snap) async {
    await deleteEvent(snap.event.id);
    await insertEvent(snap.event);
    for (final x in snap.exceptions) {
      await insertException(x);
    }
  }

  // ---- Việc cần làm ----
  Future<void> upsertTask(TaskItem t) => _db.insert('tasks', t.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace);
  Future<void> deleteTask(String id) =>
      _db.delete('tasks', where: 'id = ?', whereArgs: [id]);

  Future<void> insertException(EventException x) =>
      _db.insert('event_exceptions', x.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace);
  Future<void> deleteException(String id) =>
      _db.delete('event_exceptions', where: 'id = ?', whereArgs: [id]);

  // ---- Khoảnh khắc ----
  Future<void> upsertMoment(Moment m) => _db.insert('moments', m.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace);
  Future<void> deleteMoment(String id) =>
      _db.delete('moments', where: 'id = ?', whereArgs: [id]);

  // ---- Nguồn và mục trích được ----
  Future<void> insertSource(SourceDoc s) => _db.insert('sources', s.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace);

  Future<SourceDoc?> getSource(String id) async {
    final rows =
        await _db.query('sources', where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : SourceDoc.fromMap(rows.first);
  }

  Future<List<SourceDoc>> sources({int limit = 50}) async =>
      (await _db.query('sources', orderBy: 'anchor_at DESC', limit: limit))
          .map((m) => SourceDoc.fromMap(m))
          .toList();

  Future<List<Extraction>> extractionsOf(String sourceId) async =>
      (await _db.query('extractions',
              where: 'source_id = ?',
              whereArgs: [sourceId],
              orderBy: 'created_at'))
          .map((m) => Extraction.fromMap(m))
          .toList();

  Future<void> insertExtraction(Extraction x) =>
      _db.insert('extractions', x.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace);
  Future<void> updateExtraction(Extraction x) =>
      _db.update('extractions', x.toMap(), where: 'id = ?', whereArgs: [x.id]);
  Future<String?> extractionState(String id) async {
    final rows = await _db.query('extractions',
        columns: ['state'], where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : rows.single['state'] as String?;
  }

  Future<void> setExtractionState(String id, String state) =>
      _db.update('extractions', {'state': state},
          where: 'id = ?', whereArgs: [id]);

  // ---- Nhóm ----
  Future<void> insertTeam(String id, String name,
          {String role = 'organizer',
          String kind = 'group',
          DateTime? createdAt}) =>
      _db.insert(
        'teams',
        {
          'id': id,
          'name': name,
          'my_role': role,
          'kind': kind,
          'created_at': (createdAt ?? DateTime.now()).millisecondsSinceEpoch
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  Future<void> updateTeam(String id, String name, String kind) =>
      _db.update('teams', {'name': name, 'kind': kind},
          where: 'id = ?', whereArgs: [id]);

  Future<void> deleteTeam(String id) async {
    await _db.delete('members', where: 'team_id = ?', whereArgs: [id]);
    final asks = await _db.query('asks',
        columns: ['id'], where: 'team_id = ?', whereArgs: [id]);
    for (final a in asks) {
      await _db.delete('replies', where: 'ask_id = ?', whereArgs: [a['id']]);
    }
    await _db.delete('asks', where: 'team_id = ?', whereArgs: [id]);
    await _db.delete('teams', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<IssuedCode>> issuedCodes() async =>
      (await _db.query('issued_codes', orderBy: 'created_at DESC'))
          .map((m) => IssuedCode.fromMap(m))
          .toList();
  Future<void> upsertMember(Member m) => _db.insert('members', m.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace);
  Future<void> deleteMember(String id) =>
      _db.delete('members', where: 'id = ?', whereArgs: [id]);

  Future<void> issueCode(String code,
          {String? teamId, required String level, required DateTime expires}) =>
      _db.insert(
          'issued_codes',
          {
            'code': code,
            'team_id': teamId,
            'share_level': level,
            'expires_at': expires.millisecondsSinceEpoch,
            'created_at': DateTime.now().millisecondsSinceEpoch,
          },
          conflictAlgorithm: ConflictAlgorithm.replace);

  Future<Map<String, Object?>?> issuedCode(String code) async {
    final rows = await _db.query('issued_codes',
        where: 'code = ?', whereArgs: [code], limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> revokeCode(String code) =>
      _db.update('issued_codes', {'revoked': 1},
          where: 'code = ?', whereArgs: [code]);

  Future<int> asksCreatedOn(String teamId, DateTime day) async {
    final from = DateTime(day.year, day.month, day.day).millisecondsSinceEpoch;
    final until =
        DateTime(day.year, day.month, day.day + 1).millisecondsSinceEpoch;
    final rows = await _db.rawQuery(
      'SELECT COUNT(*) AS n FROM asks WHERE team_id = ? AND created_at >= ? AND created_at < ?',
      [teamId, from, until],
    );
    return Sqflite.firstIntValue(rows) ?? 0;
  }

  Future<void> insertAsk(AskRecord a) => _db.insert('asks', a.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace);

  Future<AskRecord?> getAsk(String id) async {
    final rows =
        await _db.query('asks', where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : AskRecord.fromMap(rows.first);
  }

  Future<List<ReplyRecord>> replies(String askId) async =>
      (await _db.query('replies',
              where: 'ask_id = ?', whereArgs: [askId], orderBy: 'received_at'))
          .map((m) => ReplyRecord.fromMap(m))
          .toList();

  /// Mỗi người một câu trả lời cho mỗi lời hỏi: trả lời lại thì ghi đè.
  Future<void> upsertReply(ReplyRecord r) async {
    await _db.delete('replies',
        where: 'ask_id = ? AND name = ?', whereArgs: [r.askId, r.name]);
    await _db.insert('replies', r.toMap());
  }

  // ---- Cài đặt ----
  Future<Map<String, String>> settings() async {
    final rows = await _db.query('settings');
    return {
      for (final r in rows) r['key'] as String: (r['value'] as String?) ?? ''
    };
  }

  Future<void> setSetting(String key, String value) =>
      _db.insert('settings', {'key': key, 'value': value},
          conflictAlgorithm: ConflictAlgorithm.replace);

  Future<String> exportJson() async {
    final out = <String, Object?>{};
    for (final table in AppDb.tables) {
      out[table] = await _db.query(table);
    }
    return const JsonEncoder.withIndent('  ').convert(out);
  }

  Future<void> deleteExtraction(String id) =>
      _db.delete('extractions', where: 'id = ?', whereArgs: [id]);

  /// Nhãn tự báo "tuần này đúng là vậy không?" (10K2, quy tắc 6). Mỗi tuần giữ lần sửa cuối; chỉ trên máy,
  /// dùng để chỉnh ngưỡng riêng và đo độ khớp Cohen's κ trong pilot (RQ3).
  Future<void> upsertWeekLabel({
    required String week,
    required String appState,
    required String userLabel,
    required double thetaBefore,
    required double thetaAfter,
  }) =>
      _db.insert(
          'week_labels',
          {
            'week': week,
            'app_state': appState,
            'user_label': userLabel,
            'theta_before': thetaBefore,
            'theta_after': thetaAfter,
            'created_at': DateTime.now().millisecondsSinceEpoch,
          },
          conflictAlgorithm: ConflictAlgorithm.replace);

  Future<List<Map<String, Object?>>> weekLabels() =>
      _db.query('week_labels', orderBy: 'week');

  Future<void> clearAll({bool keepSettings = true}) async {
    for (final t in AppDb.tables) {
      if (keepSettings && t == 'settings') continue;
      await _db.delete(t);
    }
  }
}

/// Sự kiện và ngoại lệ của nó tại một thời điểm.
class EventSnapshot {
  const EventSnapshot(this.event, this.exceptions);
  final CalEvent event;
  final List<EventException> exceptions;
}
