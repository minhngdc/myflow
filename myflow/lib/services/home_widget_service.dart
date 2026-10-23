import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:home_widget/home_widget.dart';

import '../core/time_utils.dart';
import '../data/app_data.dart';
import '../domain/conflict_detector.dart';
import '../domain/models.dart';
import '../features/widgets/scene_svg.dart';

/// Nội dung widget màn hình chính (N4): lớp hoặc ca kế tiếp kèm phòng mới nếu vừa đổi, hạn gần nhất, đếm ngược.
class WidgetSnapshot {
  const WidgetSnapshot({
    required this.label,
    required this.title,
    required this.time,
    this.room,
    this.oldRoom,
    this.deadline,
    this.alert,
    this.countdown,
  });
  final String label;
  final String title;
  final String time;
  final String? room;
  final String? oldRoom;
  final String? deadline;
  final String? alert;

  /// "Còn 3 ngày · Sinh nhật Hằng".
  final String? countdown;

  static WidgetSnapshot build(AppData data, DateTime now) {
    final today = dateOnly(now);
    final occ = data
        .occurrences(now, addDays(today, 7))
        .where((o) => o.end.isAfter(now) && !o.event.isPrivate && o.event.blocksTime)
        .toList();
    Occurrence? next;
    for (final o in occ) {
      if (o.event.kind == EventKind.klass || o.event.kind == EventKind.shift || o.event.kind == EventKind.exam) {
        next = o;
        break;
      }
    }
    next ??= occ.isEmpty ? null : occ.first;
    final dues = data.deadlines(now, addDays(today, 14)).where((o) => o.start.isAfter(now)).toList();
    final due = dues.isEmpty ? null : dues.first;
    final clashes = ConflictDetector().find(data.occurrences(now, addDays(today, 7)));
    final cd = data.nextCountdown(now);
    final countdown = cd == null ? null : '${untilText(cd.start.difference(now).inMinutes)} · ${cd.event.title}';
    final c = clashes.isEmpty ? null : clashes.first;
    String when(DateTime d) => sameDay(d, now) ? hm(d) : '${weekdayName(d).replaceFirst('Thứ ', 'T')} ${hm(d)}';
    if (next == null) {
      return WidgetSnapshot(
        label: 'MyFlow',
        title: due?.event.title ?? 'Không có lịch sắp tới',
        time: due == null ? '' : 'Hạn ${when(due.start)}',
        countdown: countdown,
      );
    }
    final kindLabel = switch (next.event.kind) {
      EventKind.shift => 'Ca kế tiếp',
      EventKind.exam => 'Lịch thi',
      EventKind.klass => 'Lớp kế tiếp',
      _ => 'Sắp tới',
    };
    final moved = next.changed && (next.location ?? '') != (next.event.location ?? '');
    return WidgetSnapshot(
      label: 'MyFlow · $kindLabel',
      title: next.event.title,
      time: when(next.start),
      room: next.location,
      oldRoom: moved ? next.event.location : null,
      deadline: due == null ? null : '${due.event.title} · ${when(due.start)}',
      alert: c == null ? null : '${weekdayName(c.a.start)}: ${c.a.event.title} trùng ${c.b.event.title}',
      countdown: countdown,
    );
  }
}

class HomeWidgetService {
  static const androidProvider = 'vn.myflow.myflow.MyFlowWidgetProvider';

  static String? _lastScene;

  /// Vẽ khung cảnh tuần thành ảnh PNG ngay trên máy (widget native không vẽ SVG được). Chỉ vẽ lại khi cảnh đổi.
  static Future<void> _scene(AppData data, DateTime now) async {
    if (!data.sceneOn) {
      await HomeWidget.saveWidgetData<String>('mf_scene', '');
      _lastScene = null;
      return;
    }
    final r = data.scene(now);
    final svg = sceneSvg(
        mood: r.mood,
        bg: r.bg,
        species: data.avatarSpecies,
        color: data.avatarColor,
        dream: r.dream,
        ghim: data.mascot);
    if (svg == _lastScene) return;
    final info = await vg.loadPicture(SvgStringLoader(svg), null);
    const scale = 3.0;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)..scale(scale);
    canvas.drawPicture(info.picture);
    final image = await recorder.endRecording().toImage((320 * scale).round(), (150 * scale).round());
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    info.picture.dispose();
    if (bytes == null) return;
    await HomeWidget.saveFile('mf_scene', bytes.buffer.asUint8List(), extension: 'png');
    _lastScene = svg;
  }

  /// Ghi dữ liệu cho widget sau mỗi lần dữ liệu đổi; widget chỉ đọc.
  static Future<void> update(AppData data, {DateTime? now}) async {
    if (!Platform.isAndroid) return;
    final t = now ?? DateTime.now();
    final s = WidgetSnapshot.build(data, t);
    try {
      await _scene(data, t);
      await HomeWidget.saveWidgetData<String>('mf_label', s.label);
      await HomeWidget.saveWidgetData<String>('mf_title', s.title);
      await HomeWidget.saveWidgetData<String>('mf_time', s.time);
      await HomeWidget.saveWidgetData<String>('mf_room', s.room ?? '');
      await HomeWidget.saveWidgetData<String>('mf_old_room', s.oldRoom ?? '');
      await HomeWidget.saveWidgetData<String>('mf_deadline', s.deadline ?? '');
      await HomeWidget.saveWidgetData<String>('mf_alert', s.alert ?? '');
      await HomeWidget.saveWidgetData<String>('mf_countdown', s.countdown ?? '');
      await HomeWidget.updateWidget(qualifiedAndroidName: androidProvider);
    } catch (_) {
      // Widget thuộc phần nên làm; lỗi ở đây không được làm hỏng app.
    }
  }
}
