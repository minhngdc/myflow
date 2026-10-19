import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/models.dart';
import 'source_viewer_screen.dart';

String extractionLabel(Extraction x) {
  if (x.kind == 'task') return 'Hạn nộp';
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

String confidenceLabel(double c) => c >= 0.8 ? 'Độ tin cậy cao' : (c >= 0.5 ? 'Độ tin cậy vừa' : 'Độ tin cậy thấp, nên kiểm');

/// Thẻ trong hộp Duyệt nhanh.
class ReviewCard extends StatelessWidget {
  const ReviewCard({super.key, required this.item});
  final Extraction item;

  DateTime? _ms(Object? v) => v == null ? null : DateTime.fromMillisecondsSinceEpoch(v as int);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = item.payload;
    final uri = p['source_uri'] as String?;
    final lines = <String>[];
    if (item.kind == 'event') {
      final s = _ms(p['start']);
      final e = _ms(p['end']);
      if (s != null && e != null) {
        lines.add('${p['weekly'] == true ? 'Mỗi ${weekdayName(s)}' : '${weekdayName(s)} ${dm(s)}'} · ${hm(s)}–${hm(e)}');
      }
      if (p['location'] != null) lines.add('Phòng: ${p['location']}');
    } else if (item.kind == 'task') {
      final d = _ms(p['due']);
      if (d != null) lines.add('Hạn: ${weekdayName(d)} ${dm(d)} lúc ${hm(d)}');
    } else if (item.kind == 'change') {
      lines.add(p['event_title'] != null ? 'Buổi: ${p['event_title']}' : 'Chưa khớp được buổi nào');
      final old = _ms(p['old_start']);
      if (old != null) lines.add('Trước: ${weekdayName(old)} ${dm(old)} ${hm(old)} · ${p['old_location'] ?? ''}');
      final ns = _ms(p['new_start']);
      if (p['action'] != 'cancel' && ns != null) {
        lines.add('Sau: ${weekdayName(ns)} ${dm(ns)} ${hm(ns)} · ${p['new_location'] ?? p['old_location'] ?? ''}');
      }
    }
    final title = item.kind == 'change' ? (p['event_title'] as String? ?? 'Thông báo đổi lịch') : (p['title'] as String? ?? '');
    final imagePath = uri;
    final hasImage = imagePath != null && File(imagePath).existsSync();

    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Chip(label: Text(extractionLabel(item))),
                const Spacer(),
                Text(confidenceLabel(item.confidence),
                    style: theme.textTheme.bodySmall?.copyWith(
                        color: item.confidence < 0.5 ? FlowColors.alert : theme.colorScheme.onSurfaceVariant)),
              ],
            ),
            const SizedBox(height: 8),
            Text(title, style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            for (final l in lines) Text(l, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 12),
            if (hasImage)
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.file(File(imagePath), fit: BoxFit.cover, width: double.infinity),
                ),
              )
            else
              const Spacer(),
            TextButton.icon(
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => SourceViewerScreen(sourceId: item.sourceId))),
              icon: const Icon(LucideIcons.imageUp),
              label: const Text('Xem nguồn'),
            ),
          ],
        ),
      ),
    );
  }
}
