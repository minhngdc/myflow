import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';

import '../core/kit.dart';
import '../core/time_utils.dart';
import '../data/app_data.dart';
import '../domain/conflict_detector.dart';
import '../domain/models.dart';
import '../features/widgets/scene_view.dart';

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
    final dues = data.taskOccurrences(now, addDays(today, 14)).where((o) => !o.done && o.due.isAfter(now)).toList();
    final due = dues.isEmpty ? null : dues.first;
    final clashes = ConflictDetector().find(data.occurrences(now, addDays(today, 7)));
    final cd = data.nextCountdown(now);
    final countdown = cd == null ? null : '${untilText(cd.start.difference(now).inMinutes)} · ${cd.event.title}';
    final c = clashes.isEmpty ? null : clashes.first;
    String when(DateTime d) => sameDay(d, now) ? hm(d) : '${weekdayName(d).replaceFirst('Thứ ', 'T')} ${hm(d)}';
    if (next == null) {
      return WidgetSnapshot(
        label: 'MyFlow',
        title: due?.task.title ?? 'Không có lịch sắp tới',
        time: due == null ? '' : 'Hạn ${when(due.due)}',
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
      deadline: due == null ? null : '${due.task.title} · ${when(due.due)}',
      alert: c == null ? null : '${weekdayName(c.a.start)}: ${c.a.event.title} trùng ${c.b.event.title}',
      countdown: countdown,
    );
  }
}

class HomeWidgetService {
  static const androidProvider = 'vn.myflow.myflow.MyFlowWidgetProvider';

  static String? _lastScene;

  /// Ghép khung cảnh tuần (cảnh nền + nhân vật PNG) thành một ảnh ngay trên máy cho widget native. Chỉ vẽ lại khi
  /// cảnh, nhân vật hoặc tư thế đổi.
  static Future<void> _scene(AppData data, DateTime now) async {
    if (!data.sceneOn) {
      await HomeWidget.saveWidgetData<String>('mf_scene', '');
      _lastScene = null;
      return;
    }
    final r = data.scene(now);
    final pose = poseOfResult(r, now);
    final key = '${r.bg.name}|${data.avatarSpecies}|${pose.name}';
    if (key == _lastScene) return;
    const w = 960.0, h = 480.0, cs = h * 0.92;
    final bg = await _decode(sceneAsset(r.bg), w.round());
    final ch = await _decode(Kit.mascot(data.avatarSpecies, pose), cs.round());
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    paintImage(canvas: canvas, rect: const ui.Rect.fromLTWH(0, 0, w, h), image: bg, fit: BoxFit.cover);
    paintImage(
        canvas: canvas,
        rect: const ui.Rect.fromLTWH(w - w * 0.07 - cs, h - cs, cs, cs),
        image: ch,
        fit: BoxFit.contain,
        filterQuality: ui.FilterQuality.medium);
    final image = await recorder.endRecording().toImage(w.round(), h.round());
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    bg.dispose();
    ch.dispose();
    image.dispose();
    if (bytes == null) return;
    await HomeWidget.saveFile('mf_scene', bytes.buffer.asUint8List(), extension: 'png');
    _lastScene = key;
  }

  static Future<ui.Image> _decode(String asset, int width) async {
    final data = await rootBundle.load(asset);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List(), targetWidth: width);
    return (await codec.getNextFrame()).image;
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
