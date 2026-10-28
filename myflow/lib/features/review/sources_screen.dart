import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/doc_classifier.dart';
import '../../domain/models.dart';
import '../../state/providers.dart';
import '../capture/capture_actions.dart';
import '../widgets/ui.dart';
import 'source_viewer_screen.dart';

final _sourcesProvider = FutureProvider<List<SourceDoc>>((ref) async {
  ref.watch(appDataProvider);
  final repo = await ref.watch(repoProvider.future);
  return repo.sources();
});

/// Mọi ảnh và chữ đã đưa vào app; chạm để mở lại ảnh gốc có khung chữ.
class SourcesScreen extends ConsumerWidget {
  const SourcesScreen({super.key});

  static IconData _icon(DocType t) => switch (t) {
<<<<<<< Updated upstream
        DocType.timetable => LucideIcons.calendarRange,
        DocType.exam => LucideIcons.squarePen,
        DocType.deadline => LucideIcons.clipboardList,
        DocType.change => LucideIcons.refreshCw,
        DocType.shift => LucideIcons.table,
        DocType.event => LucideIcons.megaphone,
        DocType.other => LucideIcons.image,
=======
        DocType.timetable => AppIcons.calendarRange,
        DocType.exam => AppIcons.squarePen,
        DocType.deadline => AppIcons.clipboardList,
        DocType.change => AppIcons.refreshCw,
        DocType.shift => AppIcons.table,
        DocType.event => AppIcons.megaphone,
        DocType.ticket => AppIcons.ticket,
        DocType.delivery => AppIcons.package,
        DocType.bill => AppIcons.receipt,
        DocType.appointment => AppIcons.stethoscope,
        DocType.invite => AppIcons.mailOpen,
        DocType.other => AppIcons.image,
>>>>>>> Stashed changes
      };

  static Tone _tone(DocType t) => switch (t) {
        DocType.timetable => Tone.klass,
        DocType.exam || DocType.deadline => Tone.deadline,
        DocType.change => Tone.suggest,
        DocType.shift => Tone.shift,
<<<<<<< Updated upstream
=======
        DocType.ticket ||
        DocType.delivery ||
        DocType.bill ||
        DocType.appointment ||
        DocType.invite ||
        DocType.event =>
          Tone.event,
>>>>>>> Stashed changes
        _ => Tone.neutral,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(_sourcesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Ảnh gốc & bảng ca')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'sources-fab',
        onPressed: () => pickAndCapture(context, ref),
        icon: const Icon(AppIcons.imagePlus),
        label: const Text('Thêm ảnh'),
      ),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(e),
        data: (list) {
          final shown = list.where((s) => s.kind != 'manual').toList();
          if (shown.isEmpty) {
            return const EmptyState(
              icon: AppIcons.images,
              tone: Tone.klass,
              title: 'Chưa có ảnh nào',
              message: 'Chia sẻ ảnh thời khoá biểu, bảng ca, lịch thi vào MyFlow. Ảnh được đọc ngay trên máy.',
            );
          }
          return FlowList(children: [
            NoteBox.text('Ảnh và chữ chỉ nằm trên máy này. Xoá toàn bộ trong Cài đặt → Xoá dữ liệu.',
                icon: AppIcons.lock),
            const SizedBox(height: 12),
            ListGroup(children: [
              for (final s in shown)
                () {
                  final t = docTypeFromName(s.docType);
                  return ListRow(
                    lead: LeadIcon(_icon(t), tone: _tone(t)),
                    title: '${docTypeLabel(t)}${s.kind == 'text' ? ' · chữ chia sẻ' : ''}',
                    subtitle:
                        '${dm(s.anchorAt)} ${hm(s.anchorAt)} · ${s.blocks.isEmpty ? s.ocrText.replaceAll('\n', ' ') : '${s.blocks.length} khung chữ'}',
                    trailing: t == DocType.shift ? const ToneChip('Chạm tên', tone: Tone.shift) : null,
                    chevron: true,
                    onTap: () => pushScreen(context, SourceViewerScreen(sourceId: s.id, shiftMode: t == DocType.shift)),
                  );
                }(),
            ]),
          ]);
        },
      ),
    );
  }
}
