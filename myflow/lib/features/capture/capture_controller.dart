import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ids.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../data/repo.dart';
import '../../domain/change_reconciler.dart';
import '../../domain/doc_classifier.dart';
import '../../domain/models.dart';
import '../../domain/quick_parser.dart';
import '../../domain/shift_parser.dart';
import '../../domain/timetable_parser.dart';
import '../../domain/vn_datetime_parser.dart';
import '../../services/ocr_service.dart';
import '../../state/providers.dart';

/// Các bước đọc ảnh hiện trên bảng "Đang đọc" (màn 3).
enum CaptureStep { ocr, classify, extract, reconcile, done }

/// Kết quả đọc một ảnh hoặc một đoạn chữ.
class CaptureOutcome {
  const CaptureOutcome({
    required this.items,
    required this.sourceId,
    required this.type,
    required this.typeConf,
    this.blockCount = 0,
    this.shiftTable = false,
  });
  final int items;
  final String sourceId;
  final DocType type;
  final double typeConf;
  final int blockCount;

  /// Ảnh bảng ca đọc được lưới: cần người dùng chạm vào tên mình ở màn Ảnh gốc.
  final bool shiftTable;
}

typedef StepCallback = void Function(CaptureStep step, String detail);

/// Luồng chụp → đọc → phân loại → trích xuất → hộp duyệt (V1–V4, D1).
class CaptureController {
  CaptureController(this.ref);
  final Ref ref;
  DocClassifier? _classifier;
  final Map<String, _UndoRecord> _undo = {};

  Future<DocClassifier> _classifierFor(Repo repo) async {
    return _classifier ??= DocClassifier(
      weights: DocClassifier.decodeWeights((await repo.settings())['clf_weights']),
    );
  }

  Future<CaptureOutcome> fromImage(String path, {StepCallback? onStep}) async {
    final ocr = OcrService();
    try {
      onStep?.call(CaptureStep.ocr, 'Đọc chữ tiếng Việt trên máy');
      final r = await ocr.read(path);
      var anchor = DateTime.now();
      try {
        // TODO(TV2): ưu tiên ngày chụp trong EXIF nếu có.
        anchor = await File(path).lastModified();
      } catch (_) {}
      return await _process(r.text, r.blocks, kind: 'screenshot', uri: path, anchor: anchor, onStep: onStep);
    } finally {
      await ocr.dispose();
    }
  }

  Future<CaptureOutcome> fromText(String text, {StepCallback? onStep}) =>
      _process(text, const <OcrBlock>[], kind: 'text', uri: null, anchor: DateTime.now(), onStep: onStep);

  Future<CaptureOutcome> _process(String text, List<OcrBlock> blocks,
      {required String kind, String? uri, required DateTime anchor, StepCallback? onStep}) async {
    final repo = await ref.read(repoProvider.future);
    final data = await ref.read(appDataProvider.future);
    if (blocks.isNotEmpty) onStep?.call(CaptureStep.ocr, 'ML Kit · ${blocks.length} dòng chữ');
    final classifier = await _classifierFor(repo);
    final cls = classifier.classify(text);
    onStep?.call(
        CaptureStep.classify, '${docTypeLabel(cls.type)} · ${cls.confidence.toStringAsFixed(2).replaceAll('.', ',')}');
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

    var shiftTable = false;
    if (cls.type == DocType.timetable && blocks.isNotEmpty) {
      final slots = TimetableParser(periods: data.periods).parse(blocks);
      onStep?.call(CaptureStep.extract, 'Tìm cột thứ và ô môn · ${slots.length} ô');
      final monday = startOfWeek(anchor);
      for (final s in slots) {
        final day = DateTime(monday.year, monday.month, monday.day + s.weekday - 1);
        items.add(make(
            'event',
            {
              'kind': EventKind.klass.name,
              'title': s.title,
              'location': s.room,
              'start': day.add(Duration(minutes: s.startMin)).millisecondsSinceEpoch,
              'end': day.add(Duration(minutes: s.endMin)).millisecondsSinceEpoch,
              'weekly': true,
              // TODO(TV2): đọc "tuần 1–15" hoặc khoảng ngày trên ảnh thay cho 15 tuần mặc định.
              'until': day.add(const Duration(days: 7 * 15)).millisecondsSinceEpoch,
              'bbox': s.bbox,
              if (s.room == null) 'ask': 'Không đọc được phòng. Vuốt lên để thêm phòng.',
            },
            s.confidence));
      }
    } else if (cls.type == DocType.shift && blocks.isNotEmpty) {
      final table = ShiftTableParser(codes: data.shiftCodes).table(blocks, anchor);
      shiftTable = table != null && table.$2.isNotEmpty;
      onStep?.call(CaptureStep.extract,
          shiftTable ? 'Bảng ca · ${table.$1.length} cột ngày · ${table.$2.length} người' : 'Không thấy lưới bảng ca');
    } else if (cls.type == DocType.change) {
      onStep?.call(CaptureStep.extract, 'Tìm nghỉ, dời phòng, học bù');
      final reconciler = ChangeReconciler();
      final notices = reconciler.parseNotices(text, anchor, parser);
      onStep?.call(CaptureStep.reconcile, 'Đối chiếu ${notices.length} thay đổi với lịch đã có');
      for (final notice in notices) {
        final center = notice.date ?? dateOnly(anchor);
        final candidates = data
            .occurrences(center.subtract(const Duration(days: 7)), center.add(const Duration(days: 8)))
            .where((o) => !o.extra)
            .toList();
        final res = reconciler.reconcile(notice, candidates);
        final match = res.match;
        final payload = <String, dynamic>{'action': notice.action.name, 'text': notice.text, 'score': res.score};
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
          payload['new_start'] = notice.newStart?.millisecondsSinceEpoch;
          payload['new_end'] = notice.newEnd?.millisecondsSinceEpoch;
          payload['suggested_event_ids'] = reconciler.rank(notice, candidates).map((o) => o.event.id).toList();
          payload['ask'] = 'Chưa chắc là môn nào. Vuốt lên để chọn buổi bị ảnh hưởng.';
        }
        items.add(make('change', payload, res.score));
      }
    } else {
      onStep?.call(CaptureStep.extract, 'Tìm ngày giờ tiếng Việt');
      final when = parser.parse(text, anchor);
      final start = when.start;
      if (start != null) {
        final title = guessTitle(text);
        if (cls.type == DocType.deadline || (!when.hasTime && cls.type != DocType.exam && cls.type != DocType.event)) {
          final due = when.hasTime ? start : DateTime(start.year, start.month, start.day, 23, 59);
          items.add(make(
              'event',
              {
                'kind': EventKind.deadline.name,
                'title': title,
                'location': null,
                'start': due.millisecondsSinceEpoch,
                'end': due.millisecondsSinceEpoch,
                'weekly': false,
              },
              when.confidence * cls.confidence));
        } else {
          final kindName = cls.type == DocType.exam
              ? EventKind.exam.name
              : (cls.type == DocType.shift ? EventKind.shift.name : EventKind.event.name);
          final end = when.end ?? start.add(const Duration(minutes: 90));
          items.add(make(
              'event',
              {
                'kind': kindName,
                'title': title,
                'location': null,
                'start': start.millisecondsSinceEpoch,
                'end': end.millisecondsSinceEpoch,
                'weekly': false,
              },
              when.confidence * cls.confidence));
        }
      }
    }

    // Báo trùng ngay trên thẻ duyệt (B2).
    for (var i = 0; i < items.length; i++) {
      final warn = _clashFor(items[i], data);
      if (warn != null) items[i] = items[i].withPayload({...items[i].payload, 'warn': warn});
    }
    onStep?.call(CaptureStep.reconcile, items.isEmpty ? 'Không có mục mới' : 'Đối chiếu với lịch đã có');

    for (final x in items) {
      await repo.insertExtraction(x);
    }
    // Nguyên tắc 1: không tự ghi khi chưa chắc. Chỉ khi người dùng bật, mục từ 0,90 trở lên mới tự ghi.
    if (data.settings['auto_accept'] == '1') {
      for (final x in items.where((item) => item.confidence >= autoAcceptThreshold && item.payload['warn'] == null)) {
        await apply(x);
      }
    }
    ref.invalidate(appDataProvider);
    onStep?.call(CaptureStep.done, '${items.length} mục');
    return CaptureOutcome(
      items: items.length,
      sourceId: source.id,
      type: cls.type,
      typeConf: cls.confidence,
      blockCount: blocks.length,
      shiftTable: shiftTable,
    );
  }

  /// Ngưỡng tự ghi (giả định, chỉnh trên bộ ảnh mẫu).
  static const double autoAcceptThreshold = 0.9;

  /// Mục sự kiện đè lên lịch đã có → câu cảnh báo ngắn (D2).
  String? _clashFor(Extraction x, AppData data) {
    if (x.kind != 'event' || x.payload['weekly'] == true || x.payload['kind'] == EventKind.deadline.name) return null;
    final s = x.payload['start'];
    final e = x.payload['end'];
    if (s is! int || e is! int) return null;
    final r = TimeRange(DateTime.fromMillisecondsSinceEpoch(s), DateTime.fromMillisecondsSinceEpoch(e));
    for (final o in data.busyOccurrences(r.start.subtract(const Duration(hours: 1)), r.end)) {
      if (o.range.overlaps(r)) return 'Trùng ${o.event.title} ${hm(o.start)}–${hm(o.end)}';
    }
    return null;
  }

  /// Gõ nhanh (V3): câu tự nhiên → một mục trong hộp duyệt. [at] là ngày giờ chọn tay (ưu tiên hơn chữ).
  Future<Extraction?> fromQuick(String text, {DateTime? at}) async {
    final t = text.trim();
    if (t.isEmpty) return null;
    final repo = await ref.read(repoProvider.future);
    final data = await ref.read(appDataProvider.future);
    final now = DateTime.now();
    final q = QuickParser(VnDateTimeParser(periods: data.periods)).parse(t, now);
    final source = SourceDoc(id: newId(), kind: 'manual', anchorAt: now, ocrText: t, docType: 'manual', typeConf: 1);
    await repo.insertSource(source);
    final Map<String, dynamic> payload;
    const kind = 'event';
    final start = at ?? q.start;
    if (q.isDeadline || start == null) {
      payload = {
        'kind': (q.isDeadline ? EventKind.deadline : q.eventKind).name,
        'title': q.title,
        'location': q.location,
        'start': start?.millisecondsSinceEpoch,
        'end': start?.millisecondsSinceEpoch,
        'weekly': false,
        'quote': t,
      };
    } else {
      payload = {
        'kind': q.eventKind.name,
        'title': q.title,
        'location': q.location,
        'start': start.millisecondsSinceEpoch,
        'end': (at != null || q.end == null ? start.add(const Duration(hours: 1)) : q.end!).millisecondsSinceEpoch,
        'weekly': false,
        'quote': t,
      };
    }
    if (start == null) payload['ask'] = 'Chưa rõ ngày. Vuốt lên để chọn ngày.';
    var x = Extraction(
      id: newId(),
      sourceId: source.id,
      kind: kind,
      payload: {...payload, 'doc_type': 'manual'},
      confidence: at != null && q.confidence < 0.85 ? 0.85 : q.confidence,
      createdAt: now,
    );
    final warn = _clashFor(x, data);
    if (warn != null) x = x.withPayload({...x.payload, 'warn': warn});
    await repo.insertExtraction(x);
    ref.invalidate(appDataProvider);
    return x;
  }

  /// Nhận một mục đã duyệt: ghi thành sự kiện (kể cả hạn nộp) hoặc ngoại lệ. Trả về lỗi (nếu có).
  Future<String?> apply(Extraction x) async {
    final repo = await ref.read(repoProvider.future);
    final p = x.payload;
    DateTime? ms(Object? v) => v == null ? null : DateTime.fromMillisecondsSinceEpoch(v as int);
    String? createdId;
    String? createdKind;
    if (x.kind == 'event') {
      final kind = eventKindFrom(p['kind'] as String?);
      final start = ms(p['start']);
      final end = ms(p['end']) ?? (kind == EventKind.deadline ? start : null);
      if (start == null) return kind == EventKind.deadline ? 'Chưa có hạn. Vuốt lên để chọn ngày.' : 'Thiếu ngày giờ';
      if (end == null) return 'Thiếu giờ kết thúc';
      createdId = newId();
      createdKind = 'event';
      await repo.insertEvent(CalEvent(
        id: createdId,
        kind: kind,
        title: (p['title'] as String?) ?? eventKindLabel(kind),
        location: p['location'] as String?,
        start: start,
        end: end,
        weekly: p['weekly'] == true,
        until: ms(p['until']),
        sourceId: x.sourceId,
        lunar: p['lunar'] == true,
        pinned: p['pinned'] == true,
      ));
    } else if (x.kind == 'change') {
      final eventId = p['event_id'] as String?;
      final original = ms(p['original']);
      if (eventId == null || original == null) return 'Chưa khớp được buổi nào. Vuốt lên để chọn môn.';
      createdId = newId();
      createdKind = 'change';
      await repo.insertException(EventException(
        id: createdId,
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
    if (createdId != null && createdKind != null) {
      _undo[x.id] = _UndoRecord(createdKind, createdId);
    }
    final source = await repo.getSource(x.sourceId);
    final truth = _truthFor(x);
    if (source != null && truth != null && source.kind != 'manual') {
      final classifier = await _classifierFor(repo);
      classifier.learn(source.ocrText, truth);
      await repo.setSetting('clf_weights', classifier.encodeWeights());
    }
    ref.invalidate(appDataProvider);
    return null;
  }

  /// Bỏ một mục; hoàn tác được.
  Future<void> reject(Extraction x) async {
    final repo = await ref.read(repoProvider.future);
    await repo.setExtractionState(x.id, 'rejected');
    _undo[x.id] = const _UndoRecord('reject', '');
    ref.invalidate(appDataProvider);
  }

  Future<bool> undo(String extractionId) async {
    final record = _undo.remove(extractionId);
    if (record == null) return false;
    final repo = await ref.read(repoProvider.future);
    switch (record.kind) {
      case 'event':
        await repo.deleteEvent(record.id);
      case 'change':
        await repo.deleteException(record.id);
    }
    await repo.setExtractionState(extractionId, 'pending');
    ref.invalidate(appDataProvider);
    return true;
  }

  /// Bảng ca (V1): thêm các ca của hàng mình chọn; bỏ qua ca đã có cùng giờ.
  Future<int> addShifts(List<ShiftSlot> slots, {String? sourceId, String? place}) async {
    final repo = await ref.read(repoProvider.future);
    final data = await ref.read(appDataProvider.future);
    var n = 0;
    for (final s in slots) {
      final exists =
          data.events.any((e) => e.kind == EventKind.shift && !e.weekly && e.start == s.start && e.end == s.end);
      if (exists) continue;
      final h = s.startMin ~/ 60;
      await repo.insertEvent(CalEvent(
        id: newId(),
        kind: EventKind.shift,
        title: h < 11 ? 'Ca sáng' : (h < 17 ? 'Ca chiều' : 'Ca tối'),
        location: place,
        start: s.start,
        end: s.end,
        sourceId: sourceId,
      ));
      n++;
    }
    ref.invalidate(appDataProvider);
    return n;
  }

  /// Đối chiếu thay đổi (màn 6): ghi các ngoại lệ, trả về id để hoàn tác.
  Future<List<String>> applyExceptions(List<EventException> xs) async {
    final repo = await ref.read(repoProvider.future);
    await repo.transaction((r) async {
      for (final x in xs) {
        await r.insertException(x);
      }
    });
    ref.invalidate(appDataProvider);
    return xs.map((x) => x.id).toList();
  }

  Future<void> removeExceptions(List<String> ids) async {
    final repo = await ref.read(repoProvider.future);
    for (final id in ids) {
      await repo.deleteException(id);
    }
    ref.invalidate(appDataProvider);
  }

  DocType? _truthFor(Extraction x) {
    if (x.kind == 'change') return DocType.change;
    if (x.kind != 'event') return null;
    return switch (eventKindFrom(x.payload['kind'] as String?)) {
      EventKind.klass => DocType.timetable,
      EventKind.exam => DocType.exam,
      EventKind.shift => DocType.shift,
      EventKind.deadline => DocType.deadline,
      _ => DocType.event,
    };
  }

  static String guessTitle(String text) {
    final letters = RegExp(r'[A-Za-zÀ-ỹ]{3,}');
    for (final line in text.split('\n')) {
      final l = line.trim();
      if (letters.hasMatch(l)) return l.length > 60 ? '${l.substring(0, 60)}…' : l;
    }
    return 'Mục mới';
  }
}

class _UndoRecord {
  const _UndoRecord(this.kind, this.id);
  final String kind;
  final String id;
}
