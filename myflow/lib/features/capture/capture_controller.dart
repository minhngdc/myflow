import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ids.dart';
import '../../core/time_utils.dart';
import '../../domain/change_reconciler.dart';
import '../../domain/doc_classifier.dart';
import '../../domain/models.dart';
import '../../domain/timetable_parser.dart';
import '../../domain/vn_datetime_parser.dart';
import '../../services/ocr_service.dart';
import '../../state/providers.dart';

/// Luồng chụp → đọc → phân loại → trích xuất → hộp duyệt (trụ A, B1).
class CaptureController {
  CaptureController(this.ref);
  final Ref ref;
  final DocClassifier _classifier = DocClassifier();

  Future<int> fromImage(String path) async {
    final ocr = OcrService();
    try {
      final r = await ocr.read(path);
      var anchor = DateTime.now();
      try {
        // TODO(TV2): ưu tiên ngày chụp trong EXIF nếu có.
        anchor = await File(path).lastModified();
      } catch (_) {}
      return await _process(r.text, r.blocks, kind: 'screenshot', uri: path, anchor: anchor);
    } finally {
      await ocr.dispose();
    }
  }

  Future<int> fromText(String text) =>
      _process(text, const <OcrBlock>[], kind: 'text', uri: null, anchor: DateTime.now());

  Future<int> _process(String text, List<OcrBlock> blocks,
      {required String kind, String? uri, required DateTime anchor}) async {
    final repo = await ref.read(repoProvider.future);
    final data = await ref.read(appDataProvider.future);
    final cls = _classifier.classify(text);
    final source = SourceDoc(
      id: newId(),
      kind: kind,
      uri: uri,
      anchorAt: anchor,
      ocrText: text,
      blocks: blocks,
      docType: cls.type.name,
      typeConf: cls.confidence,
    );
    await repo.insertSource(source);

    final parser = VnDateTimeParser(periods: data.periods);
    final items = <Extraction>[];
    Extraction make(String k, Map<String, dynamic> payload, double conf) => Extraction(
          id: newId(),
          sourceId: source.id,
          kind: k,
          payload: {...payload, 'source_uri': uri, 'doc_type': cls.type.name},
          confidence: conf,
          createdAt: DateTime.now(),
        );

    if (cls.type == DocType.timetable && blocks.isNotEmpty) {
      final slots = TimetableParser(periods: data.periods).parse(blocks);
      final monday = startOfWeek(anchor);
      for (final s in slots) {
        final day = DateTime(monday.year, monday.month, monday.day + s.weekday - 1);
        items.add(make('event', {
          'kind': EventKind.klass.name,
          'title': s.title,
          'location': s.room,
          'start': day.add(Duration(minutes: s.startMin)).millisecondsSinceEpoch,
          'end': day.add(Duration(minutes: s.endMin)).millisecondsSinceEpoch,
          'weekly': true,
          // TODO(TV2): đọc "tuần 1–15" hoặc khoảng ngày trên ảnh thay cho 15 tuần mặc định.
          'until': day.add(const Duration(days: 7 * 15)).millisecondsSinceEpoch,
          'bbox': s.bbox,
        }, s.confidence));
      }
    } else if (cls.type == DocType.change) {
      final reconciler = ChangeReconciler();
      final notice = reconciler.parseNotice(text, anchor, parser);
      if (notice != null) {
        final center = notice.date ?? dateOnly(anchor);
        final candidates = data.occurrences(center.subtract(const Duration(days: 7)), center.add(const Duration(days: 8)))
            .where((o) => !o.extra)
            .toList();
        final res = reconciler.reconcile(notice, candidates);
        final match = res.match;
        final payload = <String, dynamic>{'action': notice.action.name, 'text': text, 'score': res.score};
        if (match != null && res.accepted) {
          final x = reconciler.toException(notice, match, id: newId(), sourceId: source.id);
          payload.addAll({
            'event_id': match.event.id,
            'event_title': match.event.title,
            'old_start': match.start.millisecondsSinceEpoch,
            'old_location': match.location,
            'original': x.originalDate.millisecondsSinceEpoch,
            'new_start': x.newStart?.millisecondsSinceEpoch,
            'new_end': x.newEnd?.millisecondsSinceEpoch,
            'new_location': x.newLocation,
          });
        } else {
          payload['new_location'] = notice.newLocation;
          payload['date'] = notice.date?.millisecondsSinceEpoch;
          payload['suggested_event_ids'] = reconciler.rank(notice, candidates).map((o) => o.event.id).toList();
        }
        items.add(make('change', payload, res.score));
      }
    } else {
      final when = parser.parse(text, anchor);
      final start = when.start;
      if (start != null) {
        final title = guessTitle(text);
        if (cls.type == DocType.deadline || (!when.hasTime && cls.type != DocType.exam)) {
          final due = when.hasTime ? start : DateTime(start.year, start.month, start.day, 23, 59);
          items.add(make('task', {'title': title, 'due': due.millisecondsSinceEpoch, 'estimate': 60},
              when.confidence * cls.confidence));
        } else {
          final kindName = cls.type == DocType.exam
              ? EventKind.exam.name
              : (cls.type == DocType.shift ? EventKind.shift.name : EventKind.event.name);
          final end = when.end ?? start.add(const Duration(minutes: 90));
          items.add(make('event', {
            'kind': kindName,
            'title': title,
            'location': null,
            'start': start.millisecondsSinceEpoch,
            'end': end.millisecondsSinceEpoch,
            'weekly': false,
          }, when.confidence * cls.confidence));
        }
      }
      // TODO(TV2, A6): DocType.shift có blocks → đọc bảng ca, cho người dùng chạm vào tên mình.
    }

    for (final x in items) {
      await repo.insertExtraction(x);
    }
    ref.invalidate(appDataProvider);
    return items.length;
  }

  /// Nhận một mục đã duyệt: ghi thành sự kiện, việc hoặc ngoại lệ. Trả về lỗi (nếu có).
  Future<String?> apply(Extraction x) async {
    final repo = await ref.read(repoProvider.future);
    final p = x.payload;
    DateTime? ms(Object? v) => v == null ? null : DateTime.fromMillisecondsSinceEpoch(v as int);
    if (x.kind == 'event') {
      final start = ms(p['start']);
      final end = ms(p['end']);
      if (start == null || end == null) return 'Thiếu giờ bắt đầu hoặc kết thúc';
      await repo.insertEvent(CalEvent(
        id: newId(),
        kind: eventKindFrom(p['kind'] as String?),
        title: (p['title'] as String?) ?? 'Sự kiện',
        location: p['location'] as String?,
        start: start,
        end: end,
        weekly: p['weekly'] == true,
        until: ms(p['until']),
        sourceId: x.sourceId,
      ));
    } else if (x.kind == 'task') {
      await repo.upsertTask(TaskItem(
        id: newId(),
        title: (p['title'] as String?) ?? 'Việc mới',
        due: ms(p['due']),
        estimateMin: (p['estimate'] as int?) ?? 60,
        sourceId: x.sourceId,
      ));
    } else if (x.kind == 'change') {
      final eventId = p['event_id'] as String?;
      final original = ms(p['original']);
      if (eventId == null || original == null) return 'Chưa khớp được buổi nào. Vuốt lên để chọn môn.';
      await repo.insertException(EventException(
        id: newId(),
        eventId: eventId,
        originalDate: original,
        action: p['action'] as String,
        newStart: ms(p['new_start']),
        newEnd: ms(p['new_end']),
        newLocation: p['new_location'] as String?,
        sourceId: x.sourceId,
      ));
    }
    await repo.setExtractionState(x.id, 'accepted');
    return null;
  }

  Future<bool> quickAddTask(String text, int estimateMin) async {
    final t = text.trim();
    if (t.isEmpty) return false;
    final data = await ref.read(appDataProvider.future);
    final when = VnDateTimeParser(periods: data.periods).parse(t, DateTime.now());
    DateTime? due;
    final s = when.start;
    if (s != null) due = when.hasTime ? s : DateTime(s.year, s.month, s.day, 23, 59);
    final repo = await ref.read(repoProvider.future);
    await repo.upsertTask(TaskItem(id: newId(), title: t, due: due, estimateMin: estimateMin));
    ref.invalidate(appDataProvider);
    return true;
  }

  static String guessTitle(String text) {
    final letters = RegExp(r'[A-Za-zÀ-ỹ]{3,}');
    for (final line in text.split('\n')) {
      final l = line.trim();
      if (letters.hasMatch(l)) return l.length > 60 ? '${l.substring(0, 60)}…' : l;
    }
    return 'Việc mới';
  }
}
