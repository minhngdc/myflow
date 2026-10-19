import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/ids.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../domain/models.dart';
import '../../domain/vn_datetime_parser.dart';
import '../../services/ocr_service.dart';
import '../../services/picker_service.dart';
import '../../state/providers.dart';
import '../capture/capture_controller.dart';
import '../widgets/ui.dart';
import 'project_detail_screen.dart';

/// Việc nhóm (D1): ảnh đề bài hoặc nhập tay → dự án có hạn chính; chia việc, hạn nội bộ tính lùi (D2).
class ProjectsScreen extends ConsumerWidget {
  const ProjectsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(appDataProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Dự án nhóm')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'project-fab',
        onPressed: () => createProject(context, ref),
        icon: const Icon(LucideIcons.folderPlus),
        label: const Text('Dự án mới'),
      ),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(e),
        data: (data) {
          if (data.projects.isEmpty) {
            return EmptyState(
              icon: LucideIcons.folderOpen,
              tone: Tone.shift,
              title: 'Chưa có dự án nhóm',
              message: 'Chụp ảnh đề bài hoặc kế hoạch, MyFlow tạo dự án có hạn chính rồi chia việc tính lùi.',
              actions: [ToneButton(label: 'Tạo dự án', onPressed: () => createProject(context, ref))],
            );
          }
          return FlowList(children: [
            for (final pr in data.projects) _ProjectCard(project: pr, data: data),
            FlowCard(
              borderColor: context.flow.line,
              child: Row(children: [
                Icon(LucideIcons.stickyNote, size: 20, color: context.flow.ink2),
                const SizedBox(width: 8),
                const Expanded(
                    child: Text('Chụp ghi chú buổi họp → việc',
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
                const ToneChip('Cắt đầu tiên', tone: Tone.alert, outline: true),
              ]),
            ),
            const Muted('D3 nằm cuối thứ tự ưu tiên của kế hoạch; chỉ làm khi còn thời gian sau G3.', size: 12),
          ]);
        },
      ),
    );
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({required this.project, required this.data});
  final Project project;
  final AppData data;

  @override
  Widget build(BuildContext context) {
    final subs = data.tasks.where((t) => t.projectId == project.id).toList();
    final done = subs.where((t) => t.done).length;
    final team = project.teamId == null ? null : data.team(project.teamId!);
    final left = project.due.difference(DateTime.now()).inDays;
    TaskItem? mine;
    for (final t in subs..sort((a, b) => (a.due ?? project.due).compareTo(b.due ?? project.due))) {
      if (!t.done && t.isMine) {
        mine = t;
        break;
      }
    }
    return FlowCard(
      tone: Tone.shift,
      onTap: () => pushScreen(context, ProjectDetailScreen(projectId: project.id)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Eyebrow(project.course ?? team?.name ?? 'Dự án', icon: LucideIcons.folderOpen, tone: Tone.shift),
        TitleL(project.title),
        Muted('Hạn chính ${weekdayName(project.due)} ${dm(project.due)}, ${hm(project.due)}'
            '${team == null ? '' : ' · ${team.members.length + 1} người'} · ${left < 0 ? 'đã qua hạn' : 'còn $left ngày'}'),
        const SizedBox(height: 10),
        FlowBar(value: subs.isEmpty ? 0 : done / subs.length, color: context.flow.base(Tone.shift)),
        const SizedBox(height: 4),
        Row(children: [
          Muted('$done/${subs.length} việc con xong', size: 12),
          if (mine != null) ...[
            const SizedBox(width: 12),
            Expanded(
              child: Text('Việc của bạn: ${mine.title}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: TextStyle(fontSize: 12, color: context.flow.ink2, height: 1.4)),
            ),
          ],
        ]),
      ]),
    );
  }
}

/// Tạo dự án: nhập tay, hoặc chọn ảnh đề bài để app đọc tên và hạn chính.
Future<void> createProject(BuildContext context, WidgetRef ref) async {
  final data = await ref.read(appDataProvider.future);
  if (!context.mounted) return;
  final title = TextEditingController();
  final course = TextEditingController();
  String? teamId = data.teams.isEmpty ? null : data.teams.first.id;
  DateTime due = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day + 14, 23, 59);
  String? sourceId;
  var reading = false;
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => Padding(
        padding: EdgeInsets.only(left: 20, right: 20, bottom: MediaQuery.of(ctx).viewInsets.bottom + 20),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Dự án mới', style: ctx.text.titleLarge),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: reading
                  ? null
                  : () async {
                      final path = await PickerService().pickOne();
                      if (path == null) return;
                      setState(() => reading = true);
                      final ocr = OcrService();
                      try {
                        final r = await ocr.read(path);
                        final when = VnDateTimeParser(periods: data.periods).parse(r.text, DateTime.now());
                        final s = when.start;
                        final repo = await ref.read(repoProvider.future);
                        final src = SourceDoc(
                          id: newId(),
                          kind: 'photo',
                          uri: path,
                          anchorAt: DateTime.now(),
                          ocrText: r.text,
                          blocks: r.blocks,
                          docType: 'deadline',
                          typeConf: 0.7,
                        );
                        await repo.insertSource(src);
                        setState(() {
                          sourceId = src.id;
                          title.text = CaptureController.guessTitle(r.text);
                          if (s != null) due = when.hasTime ? s : DateTime(s.year, s.month, s.day, 23, 59);
                        });
                      } catch (e) {
                        if (ctx.mounted) showFlowSnack(ctx, 'Không đọc được ảnh: $e');
                      } finally {
                        await ocr.dispose();
                        setState(() => reading = false);
                      }
                    },
              icon: reading
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(LucideIcons.imageUp),
              label: Text(sourceId == null ? 'Đọc từ ảnh đề bài' : 'Đã đọc ảnh đề bài · chọn ảnh khác'),
            ),
            const SizedBox(height: 12),
            TextField(
                controller: title,
                decoration: const InputDecoration(labelText: 'Tên dự án', hintText: 'Ví dụ: Kế hoạch ra mắt sản phẩm')),
            const SizedBox(height: 10),
            TextField(controller: course, decoration: const InputDecoration(labelText: 'Môn / nơi làm (tuỳ chọn)')),
            const SizedBox(height: 10),
            if (data.teams.isNotEmpty)
              DropdownButtonFormField<String>(
                initialValue: teamId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Nhóm'),
                items: [for (final t in data.teams) DropdownMenuItem(value: t.id, child: Text(t.name))],
                onChanged: (v) => setState(() => teamId = v),
              ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              icon: const Icon(LucideIcons.flag, size: 18),
              label: Text('Hạn chính ${weekdayName(due)} ${dmy(due)}, ${hm(due)}'),
              onPressed: () async {
                final d = await showDatePicker(
                    context: ctx, initialDate: due, firstDate: DateTime(2020), lastDate: DateTime(2100));
                if (d == null || !ctx.mounted) return;
                final t = await showTimePicker(context: ctx, initialTime: TimeOfDay.fromDateTime(due));
                setState(() => due = DateTime(d.year, d.month, d.day, t?.hour ?? due.hour, t?.minute ?? due.minute));
              },
            ),
            const SizedBox(height: 8),
            const Muted('App tạo sẵn 3 việc con: nội dung (−4 ngày), ghép bài (−2 ngày), nộp. Sửa được sau.', size: 12),
            const SizedBox(height: 14),
            ToneButton(label: 'Tạo dự án', tone: Tone.shift, expand: true, onPressed: () => Navigator.pop(ctx, true)),
          ]),
        ),
      ),
    ),
  );
  if (ok != true) return;
  final repo = await ref.read(repoProvider.future);
  final id = newId();
  await repo.upsertProject(Project(
    id: id,
    title: title.text.trim().isEmpty ? 'Dự án nhóm' : title.text.trim(),
    teamId: teamId,
    due: due,
    course: course.text.trim().isEmpty ? null : course.text.trim(),
    sourceId: sourceId,
    createdAt: DateTime.now(),
  ));
  for (final (t, off, who) in const [
    ('Phân tích và nội dung', 4, 'Cả nhóm'),
    ('Ghép bài và tập thuyết trình', 2, 'Cả nhóm')
  ]) {
    await repo.upsertTask(TaskItem(
      id: newId(),
      title: t,
      due: addDays(due, -off),
      estimateMin: 120,
      teamId: teamId,
      projectId: id,
      assignee: who,
      offsetDays: off,
    ));
  }
  await repo.upsertTask(
      TaskItem(id: newId(), title: 'Nộp bài', due: due, estimateMin: 15, teamId: teamId, projectId: id, offsetDays: 0));
  ref.invalidate(appDataProvider);
  if (context.mounted) await pushScreen(context, ProjectDetailScreen(projectId: id));
}
