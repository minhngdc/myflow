// Mô hình dữ liệu dùng chung cho domain và data. Dart thuần, không phụ thuộc Flutter.
import 'dart:convert';

enum EventKind { klass, exam, shift, event, meeting }

EventKind eventKindFrom(String? s) => EventKind.values.firstWhere((k) => k.name == s, orElse: () => EventKind.event);

String eventKindLabel(EventKind k) {
  switch (k) {
    case EventKind.klass:
      return 'Buổi học';
    case EventKind.exam:
      return 'Lịch thi';
    case EventKind.shift:
      return 'Ca làm';
    case EventKind.meeting:
      return 'Hẹn nhóm';
    case EventKind.event:
      return 'Sự kiện';
  }
}

DateTime? _dt(Object? v) => v == null ? null : DateTime.fromMillisecondsSinceEpoch(v as int);

class TimeRange {
  const TimeRange(this.start, this.end);
  final DateTime start;
  final DateTime end;

  bool overlaps(TimeRange o) => start.isBefore(o.end) && o.start.isBefore(end);
  Duration get duration => end.difference(start);
}

/// Một dòng chữ OCR kèm khung (toạ độ theo pixel ảnh gốc).
class OcrBlock {
  const OcrBlock(this.text, this.left, this.top, this.right, this.bottom);
  final String text;
  final double left;
  final double top;
  final double right;
  final double bottom;

  double get cx => (left + right) / 2;
  double get cy => (top + bottom) / 2;
  double get height => bottom - top;
  List<double> get box => [left, top, right, bottom];

  Map<String, Object?> toJson() => {'t': text, 'b': box};

  static OcrBlock fromJson(Map<String, dynamic> j) {
    final b = (j['b'] as List).map((e) => (e as num).toDouble()).toList();
    return OcrBlock(j['t'] as String, b[0], b[1], b[2], b[3]);
  }
}

class CalEvent {
  const CalEvent({
    required this.id,
    required this.kind,
    required this.title,
    this.location,
    required this.start,
    required this.end,
    this.weekly = false,
    this.until,
    this.sourceId,
    this.teamId,
    this.isPrivate = false,
  });

  final String id;
  final EventKind kind;
  final String title;
  final String? location;
  final DateTime start;
  final DateTime end;
  final bool weekly;
  final DateTime? until;
  final String? sourceId;
  final String? teamId;
  final bool isPrivate;

  Map<String, Object?> toMap() => {
        'id': id,
        'kind': kind.name,
        'title': title,
        'location': location,
        'start_at': start.millisecondsSinceEpoch,
        'end_at': end.millisecondsSinceEpoch,
        'weekly': weekly ? 1 : 0,
        'until_at': until?.millisecondsSinceEpoch,
        'source_id': sourceId,
        'team_id': teamId,
        'is_private': isPrivate ? 1 : 0,
      };

  factory CalEvent.fromMap(Map<String, Object?> m) => CalEvent(
        id: m['id'] as String,
        kind: eventKindFrom(m['kind'] as String?),
        title: m['title'] as String,
        location: m['location'] as String?,
        start: DateTime.fromMillisecondsSinceEpoch(m['start_at'] as int),
        end: DateTime.fromMillisecondsSinceEpoch(m['end_at'] as int),
        weekly: (m['weekly'] as int? ?? 0) == 1,
        until: _dt(m['until_at']),
        sourceId: m['source_id'] as String?,
        teamId: m['team_id'] as String?,
        isPrivate: (m['is_private'] as int? ?? 0) == 1,
      );
}

/// Ngoại lệ của một buổi lặp tuần: nghỉ (cancel), dời (move), học bù (extra).
class EventException {
  const EventException({
    required this.id,
    required this.eventId,
    required this.originalDate,
    required this.action,
    this.newStart,
    this.newEnd,
    this.newLocation,
    this.sourceId,
  });

  final String id;
  final String eventId;
  final DateTime originalDate;
  final String action;
  final DateTime? newStart;
  final DateTime? newEnd;
  final String? newLocation;
  final String? sourceId;

  Map<String, Object?> toMap() => {
        'id': id,
        'event_id': eventId,
        'original_date': originalDate.millisecondsSinceEpoch,
        'action': action,
        'new_start': newStart?.millisecondsSinceEpoch,
        'new_end': newEnd?.millisecondsSinceEpoch,
        'new_location': newLocation,
        'source_id': sourceId,
      };

  factory EventException.fromMap(Map<String, Object?> m) => EventException(
        id: m['id'] as String,
        eventId: m['event_id'] as String,
        originalDate: DateTime.fromMillisecondsSinceEpoch(m['original_date'] as int),
        action: m['action'] as String,
        newStart: _dt(m['new_start']),
        newEnd: _dt(m['new_end']),
        newLocation: m['new_location'] as String?,
        sourceId: m['source_id'] as String?,
      );
}

/// Một lần diễn ra cụ thể của sự kiện (đã áp ngoại lệ).
class Occurrence {
  const Occurrence(this.event, this.start, this.end, this.location, {this.changed = false, this.extra = false});
  final CalEvent event;
  final DateTime start;
  final DateTime end;
  final String? location;
  final bool changed;
  final bool extra;

  TimeRange get range => TimeRange(start, end);
}

class TaskItem {
  const TaskItem({
    required this.id,
    required this.title,
    this.due,
    this.estimateMin = 60,
    this.priority = 2,
    this.done = false,
    this.sourceId,
    this.actualMin,
    this.teamId,
    this.projectId,
    this.assignee,
    this.offsetDays,
  });

  final String id;
  final String title;
  final DateTime? due;
  final int estimateMin;
  final int priority; // 1 thấp, 2 vừa, 3 cao
  final bool done;
  final String? sourceId;
  final int? actualMin;
  final String? teamId;

  /// Việc con của một dự án nhóm (D1, D2).
  final String? projectId;

  /// Người phụ trách; null hoặc rỗng là của mình.
  final String? assignee;

  /// Hạn nội bộ = hạn chính của dự án − [offsetDays] ngày.
  final int? offsetDays;

  bool get isMine => assignee == null || assignee!.isEmpty;

  TaskItem copyWith({
    bool? done,
    int? actualMin,
    DateTime? due,
    String? title,
    int? estimateMin,
    int? priority,
    String? assignee,
    int? offsetDays,
  }) =>
      TaskItem(
        id: id,
        title: title ?? this.title,
        due: due ?? this.due,
        estimateMin: estimateMin ?? this.estimateMin,
        priority: priority ?? this.priority,
        done: done ?? this.done,
        sourceId: sourceId,
        actualMin: actualMin ?? this.actualMin,
        teamId: teamId,
        projectId: projectId,
        assignee: assignee ?? this.assignee,
        offsetDays: offsetDays ?? this.offsetDays,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'title': title,
        'due_at': due?.millisecondsSinceEpoch,
        'estimate_min': estimateMin,
        'priority': priority,
        'done': done ? 1 : 0,
        'source_id': sourceId,
        'actual_min': actualMin,
        'team_id': teamId,
        'project_id': projectId,
        'assignee': assignee,
        'offset_days': offsetDays,
      };

  factory TaskItem.fromMap(Map<String, Object?> m) => TaskItem(
        id: m['id'] as String,
        title: m['title'] as String,
        due: _dt(m['due_at']),
        estimateMin: m['estimate_min'] as int? ?? 60,
        priority: m['priority'] as int? ?? 2,
        done: (m['done'] as int? ?? 0) == 1,
        sourceId: m['source_id'] as String?,
        actualMin: m['actual_min'] as int?,
        teamId: m['team_id'] as String?,
        projectId: m['project_id'] as String?,
        assignee: m['assignee'] as String?,
        offsetDays: m['offset_days'] as int?,
      );
}

/// Dự án nhóm (D1): một hạn chính, nhiều việc con có hạn nội bộ tính lùi (D2).
class Project {
  const Project({
    required this.id,
    required this.title,
    this.teamId,
    required this.due,
    this.course,
    this.sourceId,
    required this.createdAt,
  });

  final String id;
  final String title;
  final String? teamId;
  final DateTime due;
  final String? course;
  final String? sourceId;
  final DateTime createdAt;

  Map<String, Object?> toMap() => {
        'id': id,
        'title': title,
        'team_id': teamId,
        'due_at': due.millisecondsSinceEpoch,
        'course': course,
        'source_id': sourceId,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  factory Project.fromMap(Map<String, Object?> m) => Project(
        id: m['id'] as String,
        title: m['title'] as String,
        teamId: m['team_id'] as String?,
        due: DateTime.fromMillisecondsSinceEpoch(m['due_at'] as int),
        course: m['course'] as String?,
        sourceId: m['source_id'] as String?,
        createdAt: DateTime.fromMillisecondsSinceEpoch(m['created_at'] as int),
      );
}

/// Mã lịch đã phát (F4): có hạn dùng, thu hồi được.
class IssuedCode {
  const IssuedCode({
    required this.code,
    this.teamId,
    required this.level,
    required this.expires,
    this.revoked = false,
    required this.createdAt,
  });

  final String code;
  final String? teamId;
  final String level;
  final DateTime expires;
  final bool revoked;
  final DateTime createdAt;

  bool get active => !revoked && expires.isAfter(DateTime.now());

  factory IssuedCode.fromMap(Map<String, Object?> m) => IssuedCode(
        code: m['code'] as String,
        teamId: m['team_id'] as String?,
        level: m['share_level'] as String,
        expires: DateTime.fromMillisecondsSinceEpoch(m['expires_at'] as int),
        revoked: (m['revoked'] as int? ?? 0) == 1,
        createdAt: DateTime.fromMillisecondsSinceEpoch(m['created_at'] as int),
      );
}

/// Nguồn gốc của mọi dữ liệu: ảnh chụp, chữ chia sẻ hoặc nhập tay.
class SourceDoc {
  const SourceDoc({
    required this.id,
    required this.kind,
    this.uri,
    required this.anchorAt,
    required this.ocrText,
    this.blocks = const [],
    this.docType,
    this.typeConf = 0,
  });

  final String id;
  final String kind; // screenshot | photo | text | manual
  final String? uri;
  final DateTime anchorAt;
  final String ocrText;
  final List<OcrBlock> blocks;
  final String? docType;
  final double typeConf;

  Map<String, Object?> toMap() => {
        'id': id,
        'kind': kind,
        'uri': uri,
        'anchor_at': anchorAt.millisecondsSinceEpoch,
        'ocr_text': ocrText,
        'blocks_json': jsonEncode(blocks.map((b) => b.toJson()).toList()),
        'doc_type': docType,
        'type_conf': typeConf,
      };

  factory SourceDoc.fromMap(Map<String, Object?> m) {
    final raw = m['blocks_json'] as String?;
    final blocks = raw == null
        ? <OcrBlock>[]
        : (jsonDecode(raw) as List).map((e) => OcrBlock.fromJson(e as Map<String, dynamic>)).toList();
    return SourceDoc(
      id: m['id'] as String,
      kind: m['kind'] as String,
      uri: m['uri'] as String?,
      anchorAt: DateTime.fromMillisecondsSinceEpoch(m['anchor_at'] as int),
      ocrText: m['ocr_text'] as String? ?? '',
      blocks: blocks,
      docType: m['doc_type'] as String?,
      typeConf: (m['type_conf'] as num?)?.toDouble() ?? 0,
    );
  }
}

/// Một mục app trích được, chờ người dùng duyệt.
class Extraction {
  const Extraction({
    required this.id,
    required this.sourceId,
    required this.kind,
    required this.payload,
    required this.confidence,
    this.state = 'pending',
    required this.createdAt,
  });

  final String id;
  final String sourceId;
  final String kind; // event | task | change
  final Map<String, dynamic> payload;
  final double confidence;
  final String state; // pending | accepted | rejected
  final DateTime createdAt;

  Extraction withPayload(Map<String, dynamic> p) => Extraction(
        id: id,
        sourceId: sourceId,
        kind: kind,
        payload: p,
        confidence: confidence,
        state: state,
        createdAt: createdAt,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'source_id': sourceId,
        'kind': kind,
        'payload_json': jsonEncode(payload),
        'confidence': confidence,
        'state': state,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  factory Extraction.fromMap(Map<String, Object?> m) => Extraction(
        id: m['id'] as String,
        sourceId: m['source_id'] as String,
        kind: m['kind'] as String,
        payload: jsonDecode(m['payload_json'] as String) as Map<String, dynamic>,
        confidence: (m['confidence'] as num?)?.toDouble() ?? 0,
        state: m['state'] as String? ?? 'pending',
        createdAt: DateTime.fromMillisecondsSinceEpoch(m['created_at'] as int),
      );
}

class Member {
  const Member({
    required this.id,
    required this.teamId,
    required this.name,
    this.shareLevel = 'answer',
    this.installed = false,
    this.availabilityCode,
  });

  final String id;
  final String teamId;
  final String name;
  final String shareLevel; // answer | busy | blur1 | blur2
  final bool installed;
  final String? availabilityCode;

  Map<String, Object?> toMap() => {
        'id': id,
        'team_id': teamId,
        'name': name,
        'share_level': shareLevel,
        'installed': installed ? 1 : 0,
        'availability_code': availabilityCode,
      };

  factory Member.fromMap(Map<String, Object?> m) => Member(
        id: m['id'] as String,
        teamId: m['team_id'] as String,
        name: m['name'] as String,
        shareLevel: m['share_level'] as String? ?? 'answer',
        installed: (m['installed'] as int? ?? 0) == 1,
        availabilityCode: m['availability_code'] as String?,
      );
}

/// Lời hỏi đã tạo; [code] là mã mời (MFA1.…), [id] trùng id trong mã.
class AskRecord {
  const AskRecord({required this.id, required this.teamId, required this.code, required this.createdAt});
  final String id;
  final String teamId;
  final String code;
  final DateTime createdAt;

  Map<String, Object?> toMap() => {
        'id': id,
        'team_id': teamId,
        'code': code,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  factory AskRecord.fromMap(Map<String, Object?> m) => AskRecord(
        id: m['id'] as String,
        teamId: m['team_id'] as String,
        code: m['code'] as String,
        createdAt: DateTime.fromMillisecondsSinceEpoch(m['created_at'] as int),
      );
}

class ReplyRecord {
  const ReplyRecord(
      {required this.id, required this.askId, required this.name, required this.code, required this.receivedAt});
  final String id;
  final String askId;
  final String name;
  final String code;
  final DateTime receivedAt;

  Map<String, Object?> toMap() => {
        'id': id,
        'ask_id': askId,
        'name': name,
        'code': code,
        'received_at': receivedAt.millisecondsSinceEpoch,
      };

  factory ReplyRecord.fromMap(Map<String, Object?> m) => ReplyRecord(
        id: m['id'] as String,
        askId: m['ask_id'] as String,
        name: m['name'] as String,
        code: m['code'] as String,
        receivedAt: DateTime.fromMillisecondsSinceEpoch(m['received_at'] as int),
      );
}

class Team {
  const Team({
    required this.id,
    required this.name,
    this.myRole = 'organizer',
    this.kind = 'group',
    this.members = const [],
    this.asks = const [],
  });
  final String id;
  final String name;
  final String myRole;

  /// group (nhóm bạn, nhóm bài) | class (cả lớp, chỉ đếm) | work (chỗ làm theo ca).
  final String kind;
  final List<Member> members;
  final List<AskRecord> asks;

  /// Nhóm lớn hoặc cả lớp: bắt buộc ẩn danh, chỉ hiện số người (C6).
  bool get forceAnonymous => kind == 'class' || members.length > 12;
}
