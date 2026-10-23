import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../services/home_widget_service.dart';
import '../../state/providers.dart';
import '../capture/capture_actions.dart';
import '../capture/quick_add_sheet.dart';
import '../widgets/scene_svg.dart';
import '../widgets/scene_view.dart';
import '../widgets/ui.dart';

/// Widget khung cảnh (N4): nhân vật, sự kiện kế tiếp kèm phòng mới nếu vừa đổi, nút Chụp và Nói để thêm ngay từ
/// màn hình chính (như widget thêm nhanh của TickTick). Finch cho thấy giữ nhân vật trên màn hình chính là điểm chạm
/// mỗi ngày mà không cần mở app. Widget chỉ đọc dữ liệu app ghi.
class WidgetPreviewScreen extends ConsumerWidget {
  const WidgetPreviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(appDataProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Widget')),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(e),
        data: (data) {
          final p = context.flow;
          final s = WidgetSnapshot.build(data, DateTime.now());
          return FlowList(bottom: 32, children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(26),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [p.soft(Tone.klass), p.soft(Tone.shift)],
                ),
              ),
              child: Column(children: [
                Muted('Màn hình chính Android', size: 12),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: const [BoxShadow(color: Color(0x1A000000), blurRadius: 14, offset: Offset(0, 4))],
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (data.sceneOn) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: SceneArt(sceneSvg(
                          mood: data.scene(DateTime.now()).mood,
                          bg: data.scene(DateTime.now()).bg,
                          species: data.avatarSpecies,
                          color: data.avatarColor,
                          dream: data.scene(DateTime.now()).dream,
                          ghim: false,
                        )),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Row(children: [
                      Expanded(child: Eyebrow(s.label, icon: LucideIcons.camera, tone: Tone.klass)),
                      Muted(s.time, size: 12),
                    ]),
                    const SizedBox(height: 6),
                    Text(s.title, style: context.text.titleMedium),
                    if (s.room != null && s.room!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      ChangePair(before: s.oldRoom, after: s.room!),
                    ],
                    if (s.deadline != null) ...[
                      Divider(color: p.line, height: 20),
                      Row(children: [
                        const Muted('Hạn gần nhất', size: 12),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(s.deadline!,
                              textAlign: TextAlign.right,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.strong(Tone.deadline))),
                        ),
                      ]),
                    ],
                    if (s.alert != null) ...[
                      const SizedBox(height: 4),
                      Text('⚠ ${s.alert!}', style: TextStyle(fontSize: 12, color: p.strong(Tone.alert))),
                    ],
                    const SizedBox(height: 10),
                    Row(children: [
                      Expanded(
                        child: ToneButton(
                            label: 'Chụp',
                            icon: LucideIcons.camera,
                            soft: true,
                            small: true,
                            onPressed: () => showCaptureSheet(context, ref)),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ToneButton(
                            label: 'Nói',
                            icon: LucideIcons.mic,
                            soft: true,
                            small: true,
                            onPressed: () => showQuickAddSheet(context, ref, voice: true)),
                      ),
                    ]),
                  ]),
                ),
                const SizedBox(height: 24),
                Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
                  for (final (i, l) in const [
                    (LucideIcons.phone, 'Điện thoại'),
                    (LucideIcons.messageCircle, 'Tin nhắn'),
                    (LucideIcons.images, 'Ảnh'),
                    (LucideIcons.camera, 'MyFlow')
                  ])
                    Column(children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(16)),
                        child: Icon(i, color: p.ink2),
                      ),
                      const SizedBox(height: 4),
                      Text(l, style: TextStyle(fontSize: 11, color: p.ink)),
                    ]),
                ]),
              ]),
            ),
            const SizedBox(height: 14),
            NoteBox.text(
              'Thêm widget: giữ màn hình chính → Tiện ích (Widgets) → MyFlow. Widget tự cập nhật mỗi khi lịch đổi; '
              'nút Chụp và Nói mở thẳng luồng thêm.',
              icon: LucideIcons.layoutGrid,
            ),
            const SizedBox(height: 10),
            ToneButton(
              label: 'Đặt widget lên màn hình chính',
              icon: LucideIcons.smartphone,
              expand: true,
              onPressed: () async {
                await HomeWidgetService.update(data);
                try {
                  if (await HomeWidget.isRequestPinWidgetSupported() == true) {
                    await HomeWidget.requestPinWidget(qualifiedAndroidName: HomeWidgetService.androidProvider);
                    return;
                  }
                } catch (_) {}
                if (context.mounted) {
                  showFlowSnack(context, 'Máy không hỗ trợ ghim tự động. Thêm từ danh sách Tiện ích.');
                }
              },
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                await HomeWidgetService.update(data);
                if (context.mounted) showFlowSnack(context, 'Đã cập nhật widget.');
              },
              icon: const Icon(LucideIcons.refreshCw),
              label: const Text('Cập nhật widget ngay'),
            ),
          ]);
        },
      ),
    );
  }
}
