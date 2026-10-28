import 'dart:io';

import 'package:flutter/material.dart';
import '../../core/app_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/models.dart';
import '../widgets/kind_style.dart';
import '../widgets/ui.dart';
import 'source_viewer_screen.dart';

String extractionLabel(Extraction x) {
  if (x.kind == 'task') return 'Việc';
  if (x.kind == 'change') {
    switch (x.payload['action']) {
      case 'cancel':
        return 'Nghỉ buổi';
      case 'extra':
        return 'Học bù';
      default:
        return 'Đổi lịch';
    }
  }
  return eventKindLabel(eventKindFrom(x.payload['kind'] as String?));
}

Tone extractionTone(Extraction x) {
  if (x.kind == 'task') return Tone.deadline;
  if (x.kind == 'change') return Tone.suggest;
  return kindTone(eventKindFrom(x.payload['kind'] as String?));
}

IconData extractionIcon(Extraction x) {
  if (x.kind == 'task') return LucideIcons.clipboardList;
  if (x.kind == 'change') {
    return switch (x.payload['action']) {
      'cancel' => AppIcons.calendarX,
      'extra' => AppIcons.circlePlus,
      _ => AppIcons.mapPin,
    };
  }
  return kindIcon(eventKindFrom(x.payload['kind'] as String?));
}

String confidenceLabel(double c) =>
    c >= 0.8 ? 'Độ tin cậy cao' : (c >= 0.5 ? 'Độ tin cậy vừa' : 'Độ tin cậy thấp, nên kiểm');

String sourceLabel(String? docType) => switch (docType) {
      'timetable' => 'Ảnh TKB',
      'exam' => 'Ảnh lịch thi',
      'deadline' => 'Tin nhắn nhóm lớp',
      'change' => 'Tin đổi lịch',
      'shift' => 'Ảnh bảng ca',
      'event' => 'Poster, thông báo',
      'manual' => 'Gõ nhanh',
      _ => 'Ảnh hoặc chữ',
    };

/// Thẻ trong hộp Duyệt nhanh (giống thẻ của prototype).
class ReviewCard extends StatelessWidget {
  const ReviewCard({super.key, required this.item, this.k = 1.0, this.dx = 0, this.dy = 0});
  final Extraction item;
  final double k;

  /// Phần trăm vuốt ngang/dọc (âm là trái/lên) để hiện dấu NHẬN, BỎ, SỬA.
  final int dx;
  final int dy;

  DateTime? _ms(Object? v) => v is int ? DateTime.fromMillisecondsSinceEpoch(v) : null;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final pl = item.payload;
    final rows = <(String, String)>[];
    if (item.kind == 'event') {
      final s = _ms(pl['start']);
      final e = _ms(pl['end']);
      if (s != null && e != null) {
        if (pl['weekly'] == true) {
          rows.add(('Thứ', '${weekdayName(s)}, ${hm(s)}–${hm(e)}'));
        } else {
          rows.add(('Ngày', '${weekdayName(s)} ${dmy(s)}, ${hm(s)}–${hm(e)}'));
        }
      }
      rows.add((
        eventKindFrom(pl['kind'] as String?) == EventKind.shift ? 'Chi nhánh' : 'Phòng',
        (pl['location'] as String?) ?? '—'
      ));
      if (pl['weekly'] == true) {
        final u = _ms(pl['until']);
        rows.add(('Lặp', 'Hằng tuần${s == null || u == null ? '' : ', ${dmy(s)} → ${dmy(u)}'}'));
      }
    } else if (item.kind == 'task') {
      final d = _ms(pl['due']);
      rows.add(('Hạn', d == null ? 'Chưa rõ' : '${weekdayName(d)} ${dm(d)}, ${hm(d)}'));
      if (pl['quote'] != null) rows.add(('Từ chữ', '“${pl['quote']}”'));
      final est = (pl['estimate'] as int?) ?? 60;
      rows.add((
        'Ước lượng',
        '${minutesText(est)} × k ${k.toStringAsFixed(1).replaceAll('.', ',')} = ${minutesText((est * k).round())}'
      ));
    } else if (item.kind == 'change') {
      rows.add(('Buổi', (pl['event_title'] as String?) ?? 'Chưa khớp được buổi nào'));
      final old = _ms(pl['old_start']);
      if (old != null) {
        rows.add((
          'Trước',
          '${weekdayName(old)} ${dm(old)} ${hm(old)}${pl['old_location'] == null ? '' : ' · ${pl['old_location']}'}'
        ));
      }
      final ns = _ms(pl['new_start']);
      if (pl['action'] == 'cancel') {
        rows.add(('Sau', 'Nghỉ buổi này'));
      } else if (ns != null || pl['new_location'] != null) {
        rows.add((
          'Sau',
          '${ns == null ? '' : '${weekdayName(ns)} ${dm(ns)} ${hm(ns)} · '}${pl['new_location'] ?? pl['old_location'] ?? ''}'
        ));
      }
    }
    final title =
        item.kind == 'change' ? (pl['event_title'] as String? ?? 'Thông báo đổi lịch') : (pl['title'] as String? ?? '');
    final uri = pl['source_uri'] as String?;
    final hasImage = uri != null && File(uri).existsSync();
    final c = item.confidence;
    final cc = c >= 0.8 ? p.base(Tone.group) : (c >= 0.6 ? p.base(Tone.deadline) : p.base(Tone.alert));
    final warn = pl['warn'] as String?;
    final ask = pl['ask'] as String?;
    final box = (pl['bbox'] as List?)?.whereType<num>().map((v) => v.toDouble()).toList();

    Widget stamp(String text, Color color, double opacity, Alignment align, double angle) => Align(
          alignment: align,
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Opacity(
              opacity: opacity.clamp(0.0, 1.0),
              child: Transform.rotate(
                angle: angle,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: p.surface,
                    border: Border.all(color: color, width: 3),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(text,
                      style: TextStyle(color: color, fontWeight: FontWeight.w700, letterSpacing: 1, fontSize: 16)),
                ),
              ),
            ),
          ),
        );

    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: p.line),
        boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 14, offset: Offset(0, 4))],
      ),
      padding: const EdgeInsets.all(14),
      child: Stack(children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GestureDetector(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => SourceViewerScreen(sourceId: item.sourceId, highlightBox: box)),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                height: 118,
                width: double.infinity,
                child: Stack(fit: StackFit.expand, children: [
                  if (hasImage)
                    Image.file(File(uri), fit: BoxFit.cover)
                  else
                    Container(
                      color: p.surface2,
                      padding: const EdgeInsets.all(14),
                      child: Column(children: [
                        for (var i = 0; i < 5; i++)
                          Container(
                            height: 7,
                            margin: const EdgeInsets.only(bottom: 9),
                            decoration: BoxDecoration(color: p.surface3, borderRadius: BorderRadius.circular(3)),
                          ),
                      ]),
                    ),
                  if (!hasImage && box != null)
                    Positioned(
                      left: 24,
                      top: 30,
                      width: 120,
                      height: 44,
                      child: Container(
                        decoration: BoxDecoration(
                          color: p.base(Tone.suggest).withValues(alpha: 0.12),
                          border: Border.all(color: p.base(Tone.suggest), width: 2),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 10,
                    bottom: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(8)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(AppIcons.image, size: 14, color: p.ink2),
                        const SizedBox(width: 4),
                        Text(sourceLabel(pl['doc_type'] as String?),
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: p.ink2)),
                      ]),
                    ),
                  ),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(children: [
            ToneChip(extractionLabel(item), icon: extractionIcon(item), tone: extractionTone(item)),
            const Spacer(),
            if (warn != null) const ToneChip('Trùng', icon: AppIcons.triangleAlert, tone: Tone.alert),
          ]),
          Expanded(
            child: ClipRect(
              child: SingleChildScrollView(
                physics: const NeverScrollableScrollPhysics(),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const SizedBox(height: 6),
                  Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.titleLarge),
                  const SizedBox(height: 8),
                  KvList(rows),
                  if (warn != null)
                    NoteBox.text(warn,
                        icon: AppIcons.triangleAlert, tone: Tone.alert, margin: const EdgeInsets.only(top: 4)),
                  if (ask != null)
                    NoteBox.text(ask,
<<<<<<< Updated upstream
                        icon: LucideIcons.circleQuestionMark, tone: Tone.deadline, margin: const EdgeInsets.only(top: 8)),
=======
                        icon: AppIcons.circleQuestionMark, tone: Tone.deadline, margin: const EdgeInsets.only(top: 8)),
>>>>>>> Stashed changes
                ]),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(children: [
<<<<<<< Updated upstream
            Text('Độ tin cậy', style: TextStyle(fontSize: 12, color: p.ink2)),
            const SizedBox(width: 8),
=======
            Icon(c >= 0.8 ? AppIcons.badgeCheck : AppIcons.circleHelp, size: 16, color: cc),
            const SizedBox(width: 6),
            Text(confidenceLabel(c), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.ink2)),
            const SizedBox(width: 10),
>>>>>>> Stashed changes
            Expanded(child: FlowBar(value: c, color: cc, height: 6)),
            const SizedBox(width: 8),
            Text(c.toStringAsFixed(2).replaceAll('.', ','),
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.ink)),
          ]),
          Text(confidenceLabel(c), style: TextStyle(fontSize: 11, color: p.ink3)),
        ]),
        IgnorePointer(child: stamp('NHẬN', p.strong(Tone.group), dx / 60, Alignment.topLeft, -0.2)),
        IgnorePointer(child: stamp('BỎ', p.strong(Tone.alert), -dx / 60, Alignment.topRight, 0.2)),
        IgnorePointer(
            child: stamp('SỬA', p.strong(Tone.suggest), dx.abs() < 40 ? -dy / 60 : 0, Alignment.bottomCenter, 0)),
      ]),
    );
  }
}
