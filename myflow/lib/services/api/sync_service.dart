import 'dart:convert';

import '../../core/ids.dart';
import '../../data/app_data.dart';
import '../../data/repo.dart';
import '../../domain/models.dart';
import '../../domain/tasks.dart';
import 'api_client.dart';

/// Kết quả một lần đồng bộ.
class SyncReport {
  SyncReport();
  int pushed = 0;
  int pulled = 0;
  int deleted = 0;
  int skippedUndated = 0;
  int skippedPrivate = 0;
  final List<String> errors = [];
  DateTime at = DateTime.now();

  String get summary {
    final parts = [
      if (pushed > 0) 'gửi $pushed',
      if (pulled > 0) 'nhận $pulled',
      if (deleted > 0) 'xoá $deleted',
    ];
    final head = parts.isEmpty
        ? 'Đã khớp, không có gì mới'
        : 'Đã đồng bộ: ${parts.join(', ')}';
    final notes = [
      if (skippedUndated > 0)
        '$skippedUndated việc chưa có hạn chưa đồng bộ được',
      if (skippedPrivate > 0) '$skippedPrivate lịch riêng tư không gửi đi',
    ];
    return notes.isEmpty ? head : '$head · ${notes.join(' · ')}';
  }
}

/// Đồng bộ việc cần làm và sự kiện với tài khoản MyFlow (REST, JWT).
///
/// So khớp ba chiều theo từng mục: bản trên máy, bản trên máy chủ và bản đã khớp lần trước (lưu dưới dạng dấu
/// vân tay). Chỉ máy đổi thì gửi lên; chỉ máy chủ đổi thì nhận về; cả hai đổi thì bản trên máy thắng. Mục đã khớp
/// mà bị xoá ở một phía thì xoá ở phía kia. Không bao giờ gửi: lịch riêng tư, ảnh nguồn, chữ OCR, ngoại lệ của
/// lịch lặp, lịch âm. Việc chưa có hạn đồng bộ với `due_at: null`.
class SyncService {
  SyncService(this.client, this.repo);
  final ApiClient client;
  final Repo repo;

  static const timezone = 'Asia/Ho_Chi_Minh';
  static const tasksKey = 'sync_tasks';
  static const eventsKey = 'sync_events';

  /// Một lần xoá không được quá nửa số mục đã khớp (trừ khi rất ít): tránh lỡ tay xoá sạch dữ liệu trên máy chủ
  /// sau khi máy vừa bị xoá dữ liệu hoặc nạp lại dữ liệu mẫu.
  static bool _massDelete(int missing, int mapped) =>
      missing > 5 && missing * 2 > mapped;

  Future<SyncReport> sync(AppData data) async {
    final report = SyncReport();
    final tMap = _decode(data.settings[tasksKey]);
    final eMap = _decode(data.settings[eventsKey]);
    await _syncTasks(data, tMap, report);
    await repo.setSetting(tasksKey, jsonEncode(tMap));
    await _syncEvents(data, eMap, report);
    await repo.setSetting(eventsKey, jsonEncode(eMap));
    await repo.setSetting('sync_last', DateTime.now().toIso8601String());
    return report;
  }

  // ---------------- Việc ----------------

  Future<void> _syncTasks(
      AppData data, Map<String, _Link> map, SyncReport report) async {
    final remote = {for (final r in await client.getAll('/tasks')) _id(r): r}
      ..remove(null);
    final local = {for (final t in data.tasks) t.id: t};
    final linkedRemote = {for (final l in map.values) l.remote};

    // Mục đã khớp mà máy đã xoá.
    final goneLocal = [
      for (final e in map.entries)
        if (!local.containsKey(e.key)) e
    ];
    if (_massDelete(goneLocal.length, map.length)) {
      report.errors.add(
          'Bỏ qua xoá ${goneLocal.length} việc trên máy chủ vì quá nhiều cùng lúc');
      for (final e in goneLocal) {
        map.remove(e.key);
      }
    } else {
      for (final e in goneLocal) {
        if (remote.containsKey(e.value.remote)) {
          await _try(report, () => client.delete('/tasks/${e.value.remote}'));
          report.deleted++;
        }
        map.remove(e.key);
      }
    }

    for (final t in local.values) {
      final mine = taskFingerprint(t.title, t.due, t.notes, _taskDone(t));
      final link = map[t.id];
      if (link == null) {
        final body = await _try(
            report, () => client.post('/tasks', _taskBody(t, create: true)));
        final id = _id(ApiClient.objectOf(body, 'task'));
        if (id != null) {
          map[t.id] = _Link(id, mine);
          report.pushed++;
        }
        continue;
      }
      final r = remote[link.remote];
      if (r == null) {
        // Máy chủ đã xoá (từ máy khác). Máy không đổi gì từ lần khớp trước thì xoá theo; có đổi thì tạo lại.
        if (mine == link.base) {
          await repo.deleteTask(t.id);
          map.remove(t.id);
          report.deleted++;
        } else {
          map.remove(t.id);
          final body = await _try(
              report, () => client.post('/tasks', _taskBody(t, create: true)));
          final id = _id(ApiClient.objectOf(body, 'task'));
          if (id != null) map[t.id] = _Link(id, mine);
          report.pushed++;
        }
        continue;
      }
      final theirs = _remoteTaskFingerprint(r);
      if (mine != link.base) {
        await _try(
            report, () => client.patch('/tasks/${link.remote}', _taskBody(t)));
        map[t.id] = _Link(link.remote, mine);
        report.pushed++;
      } else if (theirs != null && theirs != link.base) {
        final next = _taskFromRemote(r, base: t);
        if (next != null) {
          await repo.upsertTask(next);
          map[t.id] = _Link(link.remote, theirs);
          report.pulled++;
        }
      }
    }

    // Mục mới trên máy chủ (tạo từ máy khác).
    for (final e in remote.entries) {
      if (linkedRemote.contains(e.key) ||
          map.values.any((l) => l.remote == e.key)) {
        continue;
      }
      final t = _taskFromRemote(e.value);
      final fp = _remoteTaskFingerprint(e.value);
      if (t == null || fp == null) continue;
      await repo.upsertTask(t);
      map[t.id] = _Link(e.key!, fp);
      report.pulled++;
    }
  }

  static bool _taskDone(TaskItem t) => t.repeat == Repeat.none && t.done;

  Map<String, Object?> _taskBody(TaskItem t, {bool create = false}) => {
        'title': t.title,
        'due_at': t.due == null ? null : naive(t.due!),
        'description': t.notes,
        if (create) 'status': 'pending',
        'completed_at': _taskDone(t)
            ? (t.completedAt ?? DateTime.now()).toUtc().toIso8601String()
            : null,
      };

  String? _remoteTaskFingerprint(Map<String, dynamic> r) {
    final due =
        parseTime(r.containsKey('due_at') ? r['due_at'] : r['deadline']);
    return taskFingerprint('${r['title'] ?? ''}', due,
        r['description'] as String?, _remoteDone(r));
  }

  static bool _remoteDone(Map<String, dynamic> r) {
    final s = '${r['status'] ?? ''}'.toLowerCase();
    return r['completed_at'] != null ||
        s == 'done' ||
        s == 'completed' ||
        s == 'finished';
  }

  TaskItem? _taskFromRemote(Map<String, dynamic> r, {TaskItem? base}) {
    final due =
        parseTime(r.containsKey('due_at') ? r['due_at'] : r['deadline']);
    final title = '${r['title'] ?? ''}'.trim();
    if (title.isEmpty) return null;
    final done = _remoteDone(r);
    final notes = (r['description'] as String?)?.trim();
    if (base != null) {
      return base.copyWith(
        title: title,
        due: due,
        clearDue: due == null,
        notes: notes ?? '',
        done: base.repeat == Repeat.none ? done : null,
        completedAt:
            done ? (parseTime(r['completed_at']) ?? DateTime.now()) : null,
      );
    }
    return TaskItem(
      id: newId(),
      title: title,
      due: due,
      notes: (notes == null || notes.isEmpty) ? null : notes,
      done: done,
      completedAt: done ? parseTime(r['completed_at']) : null,
      createdAt: DateTime.now(),
    );
  }

  // ---------------- Sự kiện ----------------

  /// Lịch được gửi: không riêng tư, không âm lịch, không phải hạn nộp cũ.
  static bool shareable(CalEvent e) =>
      !e.isPrivate && !e.lunar && e.kind != EventKind.deadline;

  Future<void> _syncEvents(
      AppData data, Map<String, _Link> map, SyncReport report) async {
    final remote = {for (final r in await client.getAll('/events')) _id(r): r}
      ..remove(null);
    final local = {for (final e in data.events) e.id: e};
    report.skippedPrivate += data.events.where((e) => e.isPrivate).length;

    final goneLocal = [
      for (final e in map.entries)
        if (!local.containsKey(e.key) || !shareable(local[e.key]!)) e
    ];
    if (_massDelete(goneLocal.length, map.length)) {
      report.errors.add(
          'Bỏ qua xoá ${goneLocal.length} lịch trên máy chủ vì quá nhiều cùng lúc');
      for (final e in goneLocal) {
        map.remove(e.key);
      }
    } else {
      for (final e in goneLocal) {
        if (remote.containsKey(e.value.remote)) {
          await _try(report, () => client.delete('/events/${e.value.remote}'));
          report.deleted++;
        }
        map.remove(e.key);
      }
    }

    for (final e in local.values) {
      if (!shareable(e)) continue;
      final mine = eventFingerprint(
          e.title, e.start, e.end, e.location, e.notes, rrule(e));
      final link = map[e.id];
      if (link == null) {
        final id = await _createEvent(e, report);
        if (id != null) {
          map[e.id] = _Link(id, mine);
          report.pushed++;
        }
        continue;
      }
      final r = remote[link.remote];
      if (r == null) {
        map.remove(e.id);
        if (mine == link.base) {
          await repo.deleteEvent(e.id);
          report.deleted++;
        } else {
          final id = await _createEvent(e, report);
          if (id != null) map[e.id] = _Link(id, mine);
          report.pushed++;
        }
        continue;
      }
      final theirs = _remoteEventFingerprint(r);
      if (mine != link.base) {
        await _sendEvent(
            () => client.patch('/events/${link.remote}', _eventBody(e)),
            () => client.patch(
                '/events/${link.remote}', _eventBody(e, plain: true)),
            report);
        map[e.id] = _Link(link.remote, mine);
        report.pushed++;
      } else if (theirs != null && theirs != link.base) {
        final next = _eventFromRemote(r, base: e);
        if (next != null) {
          await repo.insertEvent(next);
          map[e.id] = _Link(link.remote, theirs);
          report.pulled++;
        }
      }
    }

    final linked = {for (final l in map.values) l.remote};
    for (final r in remote.entries) {
      if (linked.contains(r.key)) continue;
      final e = _eventFromRemote(r.value);
      final fp = _remoteEventFingerprint(r.value);
      if (e == null || fp == null) continue;
      await repo.insertEvent(e);
      map[e.id] = _Link(r.key!, fp);
      report.pulled++;
    }
  }

  Future<int?> _createEvent(CalEvent e, SyncReport report) async {
    final body = await _sendEvent(() => client.post('/events', _eventBody(e)),
        () => client.post('/events', _eventBody(e, plain: true)), report);
    return _id(ApiClient.objectOf(body, 'event'));
  }

  /// Máy chủ có thể giới hạn giá trị `kind`; bị từ chối (422) thì gửi lại không kèm loại.
  Future<dynamic> _sendEvent(Future<dynamic> Function() full,
      Future<dynamic> Function() plain, SyncReport report) async {
    try {
      return await full();
    } on ApiException catch (x) {
      if (x.status == 422) return _try(report, plain);
      if (x.unauthorized || x.offline) rethrow;
      report.errors.add(x.message);
      return null;
    }
  }

  Map<String, Object?> _eventBody(CalEvent e, {bool plain = false}) => {
        'title': e.title,
        if (!plain) 'kind': e.kind.name,
        'start_at': naive(e.start),
        'end_at': naive(e.end),
        'location': e.location,
        'description': e.notes,
        'rrule': rrule(e),
        if (!plain) 'timezone': timezone,
      };

  String? _remoteEventFingerprint(Map<String, dynamic> r) {
    final s = parseTime(r['start_at'] ?? r['event_date']);
    if (s == null) return null;
    final end = parseTime(r['end_at']) ?? s.add(const Duration(hours: 1));
    return eventFingerprint(
        '${r['title'] ?? ''}',
        s,
        end,
        r['location'] as String?,
        r['description'] as String?,
        (r['rrule'] as String?)?.trim().isEmpty ?? true
            ? null
            : (r['rrule'] as String).trim().toUpperCase());
  }

  CalEvent? _eventFromRemote(Map<String, dynamic> r, {CalEvent? base}) {
    final s = parseTime(r['start_at'] ?? r['event_date']);
    final title = '${r['title'] ?? ''}'.trim();
    if (s == null || title.isEmpty) return null;
    final end = parseTime(r['end_at']) ?? s.add(const Duration(hours: 1));
    final (repeat, until) = parseRrule(r['rrule'] as String?);
    final kind = EventKind.values.where((k) => k.name == r['kind']).firstOrNull;
    final loc = (r['location'] as String?)?.trim();
    final notes = (r['description'] as String?)?.trim();
    final b = base;
    return CalEvent(
      id: b?.id ?? newId(),
      kind: b?.kind ?? kind ?? EventKind.event,
      title: title,
      location: loc == null || loc.isEmpty ? null : loc,
      start: s,
      end: end.isAfter(s) ? end : s.add(const Duration(hours: 1)),
      repeat: repeat,
      until: until,
      sourceId: b?.sourceId,
      teamId: b?.teamId,
      isPrivate: false,
      pinned: b?.pinned ?? false,
      place: b?.place,
      notes: notes == null || notes.isEmpty ? null : notes,
      allDay: b?.allDay ?? false,
      reminderMin: b?.reminderMin,
    );
  }

  // ---------------- Tiện ích (công khai để test) ----------------

  /// Giờ địa phương không kèm múi giờ, đúng kiểu cột `timestamp` của `due_at`, `start_at`, `end_at`.
  static String naive(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)}T${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
  }

  /// Đọc thời điểm máy chủ trả về (không múi giờ là giờ địa phương; có Z hoặc +07:00 thì đổi sang giờ máy).
  static DateTime? parseTime(Object? v) {
    if (v is! String || v.isEmpty) return null;
    return DateTime.tryParse(v)?.toLocal();
  }

  /// RRULE tối giản: FREQ và UNTIL (ngoại lệ của từng lần không gửi).
  static String? rrule(CalEvent e) {
    final freq = switch (e.repeat) {
      Repeat.daily => 'DAILY',
      Repeat.weekly => 'WEEKLY',
      Repeat.monthly => 'MONTHLY',
      Repeat.yearly => 'YEARLY',
      Repeat.none => null,
    };
    if (freq == null) return null;
    final u = e.until;
    if (u == null) return 'FREQ=$freq';
    String two(int n) => n.toString().padLeft(2, '0');
    return 'FREQ=$freq;UNTIL=${u.year}${two(u.month)}${two(u.day)}T${two(u.hour)}${two(u.minute)}${two(u.second)}';
  }

  static (Repeat, DateTime?) parseRrule(String? r) {
    if (r == null || r.trim().isEmpty) return (Repeat.none, null);
    final parts = {
      for (final p in r.toUpperCase().replaceFirst('RRULE:', '').split(';'))
        if (p.contains('=')) p.split('=')[0].trim(): p.split('=')[1].trim()
    };
    final repeat = switch (parts['FREQ']) {
      'DAILY' => Repeat.daily,
      'WEEKLY' => Repeat.weekly,
      'MONTHLY' => Repeat.monthly,
      'YEARLY' => Repeat.yearly,
      _ => Repeat.none,
    };
    DateTime? until;
    final u = parts['UNTIL'];
    final m = u == null
        ? null
        : RegExp(r'^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})?)?(Z)?$')
            .firstMatch(u);
    if (m != null) {
      int g(int i) => int.tryParse(m.group(i) ?? '') ?? 0;
      until = m.group(7) == 'Z'
          ? DateTime.utc(g(1), g(2), g(3), g(4), g(5), g(6)).toLocal()
          : DateTime(g(1), g(2), g(3), g(4), g(5), g(6));
      if (m.group(4) == null) until = DateTime(g(1), g(2), g(3), 23, 59, 59);
    }
    return (repeat, until);
  }

  static String _min(DateTime d) => naive(d).substring(0, 16);

  static String taskFingerprint(
          String title, DateTime? due, String? notes, bool done) =>
      _fnv(
          't|${title.trim()}|${due == null ? 'undated' : _min(due)}|${(notes ?? '').trim()}|$done');

  static String eventFingerprint(String title, DateTime start, DateTime end,
          String? location, String? notes, String? rrule) =>
      _fnv(
          'e|${title.trim()}|${_min(start)}|${_min(end)}|${(location ?? '').trim()}|${(notes ?? '').trim()}|'
          '${rrule ?? ''}');

  /// FNV-1a 32 bit: dấu vân tay ổn định giữa các lần chạy (không dùng String.hashCode).
  static String _fnv(String s) {
    var h = 0x811c9dc5;
    for (final b in utf8.encode(s)) {
      h ^= b;
      h = (h * 0x01000193) & 0xffffffff;
    }
    return h.toRadixString(16);
  }

  static int? _id(Map<String, dynamic>? m) =>
      m == null ? null : (m['id'] as num?)?.toInt();

  /// Lỗi của một mục không làm hỏng cả lần đồng bộ; mất mạng hoặc hết phiên thì dừng hẳn.
  Future<dynamic> _try(
      SyncReport report, Future<dynamic> Function() call) async {
    try {
      return await call();
    } on ApiException catch (x) {
      if (x.unauthorized || x.offline) rethrow;
      report.errors.add(x.message);
      return null;
    }
  }

  static Map<String, _Link> _decode(String? raw) {
    if (raw == null || raw.isEmpty) return {};
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return {
        for (final e in m.entries)
          if (e.value is Map)
            e.key: _Link((e.value['r'] as num).toInt(), '${e.value['h']}')
      };
    } catch (_) {
      return {};
    }
  }
}

/// Liên kết một mục trên máy với id trên máy chủ, kèm dấu vân tay lần khớp gần nhất.
class _Link {
  const _Link(this.remote, this.base);
  final int remote;
  final String base;

  Map<String, Object> toJson() => {'r': remote, 'h': base};
}
