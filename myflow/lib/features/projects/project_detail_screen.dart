import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/ids.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../domain/models.dart';
import '../../state/providers.dart';
import '../review/source_viewer_screen.dart';
import '../widgets/ui.dart';

/// Chi tiết dự án nhóm (D2): hạn nội bộ_i = hạn chính − số ngày đặt trước của bước i.
/// Ví dụ: nộp 25/10 → ghép 23/10 (−2) → nội dung 21/10 (−4) → khảo sát 18/10 (−7) → nháp 16/10 (−9).
class ProjectDetailScreen extends ConsumerWidget {
  const ProjectDetailScreen({super.key, required this.projectId});
  final String projectId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(appDataProvider);
    return async.when(
      loading: () => const Scaffold(body: LoadingView()),
      error: (e, _) => Scaffold(body: ErrorView(e)),
      data: (data) {
        final pr = data.project(projectId);
        if (pr == null) {
          return Scaffold(
              appBar: AppBar(), body: const EmptyState(icon: LucideIcons.folderX, title: 'Dự án không còn'));
        }
        return _Body(pr: pr, data: data);
      },
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.pr, required this.data});
  final Project pr;
  final AppData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.flow;
    final now = DateTime.now();
    final team = pr.teamId == null ? null : data.team(pr.teamId!);
    final subs = data.tasks.where((t) => t.projectId == pr.id).toList()
      ..sort((a, b) => (b.offsetDays ?? 0).compareTo(a.offsetDays ?? 0));
    final start = pr.createdAt.isBefore(now) ? pr.createdAt : now;
    final span = pr.due.difference(start).inMinutes.clamp(1, 1 << 30);
    double pos(DateTime d) => (d.difference(start).inMinutes / span).clamp(0.0, 1.0).toDouble();
    final left = pr.due.difference(now).inDays;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Việc nhóm'),
          Text(pr.course ?? team?.name ?? '',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: p.ink2)),
        ]),
        actions: [
          IconButton(
            tooltip: 'Gửi danh sách việc qua Zalo',
            icon: const Icon(LucideIcons.share),
            onPressed: () => _share(context, subs),
          ),
          PopupMenuButton<String>(
            onSelected: (v) => v == 'due' ? _changeDue(context, ref, subs) : _delete(context, ref),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'due', child: Text('Đổi hạn chính')),
              PopupMenuItem(value: 'delete', child: Text('Xoá dự án')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'sub-fab',
        onPressed: () => _editSub(context, ref, null),
        icon: const Icon(LucideIcons.listPlus),
        label: const Text('Việc con'),
      ),
      body: FlowList(children: [
        FlowCard(
          tone: Tone.shift,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (pr.sourceId != null)
              InkWell(
                onTap: () => pushScreen(context, SourceViewerScreen(sourceId: pr.sourceId!)),
                child:
                    Eyebrow('Từ ảnh đề bài · chụp ${dm(pr.createdAt)}', icon: LucideIcons.image, tone: Tone.shift),
              )
            else
              Eyebrow('Tạo ${dm(pr.createdAt)}', icon: LucideIcons.folderOpen, tone: Tone.shift),
            TitleL(pr.title),
            Muted('Hạn chính ${weekdayName(pr.due)} ${dm(pr.due)}, ${hm(pr.due)}'
                '${team == null ? '' : ' · ${team.members.length + 1} người'} · ${left < 0 ? 'đã qua hạn' : 'còn $left ngày'}'),
            const SizedBox(height: 8),
            SizedBox(
              height: 56,
              child: LayoutBuilder(builder: (context, c) {
                final w = c.maxWidth - 20;
                final marks = [
                  for (final t in subs)
                    if (t.due != null)
                      (
                        pos(t.due!),
                        dm(t.due!),
                        t.done ? p.base(Tone.group) : (t.isMine ? p.base(Tone.deadline) : p.ink3)
                      ),
                  (pos(pr.due), dm(pr.due), p.base(Tone.alert)),
                ];
                return Stack(children: [
                  Positioned(
                    left: 10,
                    right: 10,
                    top: 22,
                    child: Container(
                        height: 4,
                        decoration: BoxDecoration(color: p.surface3, borderRadius: BorderRadius.circular(2))),
                  ),
                  Positioned(
                    left: 10 + pos(now) * w - 1,
                    top: 14,
                    child: Container(width: 2, height: 20, color: p.base(Tone.klass)),
                  ),
                  for (final m in marks) ...[
                    Positioned(
                      left: m.$1 * w,
                      top: 14,
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                            color: m.$3, shape: BoxShape.circle, border: Border.all(color: p.surface, width: 3)),
                      ),
                    ),
                    Positioned(
                      left: (m.$1 * w - 8).clamp(0, w - 20).toDouble(),
                      top: 38,
                      child: Text(m.$2, style: TextStyle(fontSize: 10, color: p.ink2)),
                    ),
                  ],
                ]);
              }),
            ),
          ]),
        ),
        const SectionHeader('Việc con · hạn nội bộ tính lùi'),
        if (subs.isEmpty)
          const Muted('Chưa có việc con. Bấm “Việc con” để chia việc.')
        else
          ListGroup(children: [
            for (var i = 0; i < subs.length; i++)
              () {
                final t = subs[i];
                final who = t.isMine ? data.myName : t.assignee!;
                final overdue = !t.done && t.due != null && t.due!.isBefore(now);
                final chip = t.done
                    ? const ToneChip('Xong', icon: LucideIcons.check, tone: Tone.group)
                    : overdue
                        ? const ToneChip('Quá hạn', tone: Tone.alert)
                        : t.due == null
                            ? null
                            : ToneChip(
                                t.due!.difference(now).inHours < 24
                                    ? '${t.due!.difference(now).inHours} giờ'
                                    : '${(t.due!.difference(now).inHours / 24).ceil()} ngày',
                                tone: t.isMine ? Tone.deadline : Tone.neutral);
                return ListRow(
                  lead: LetterAvatar(who, tone: t.isMine ? Tone.klass : LetterAvatar.toneFor(i + 1)),
                  title: '${t.title}${t.isMine ? ' (của bạn)' : ''}',
                  strike: t.done,
                  subtitle: [
                    if (t.due != null) '${weekdayName(t.due!).replaceFirst('Thứ ', 'T')} ${dm(t.due!)} ${hm(t.due!)}',
                    if ((t.offsetDays ?? 0) > 0) '−${t.offsetDays} ngày',
                    if (!t.isMine) t.assignee!,
                    minutesText(t.estimateMin),
                  ].join(' · '),
                  trailing: chip,
                  onTap: () => _editSub(context, ref, t),
                );
              }(),
          ]),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => _share(context, subs),
          icon: const Icon(LucideIcons.send),
          label: const Text('Gửi danh sách việc qua Zalo'),
        ),
        const SizedBox(height: 8),
        NoteBox.text(
          'Việc của bạn vào thẳng Việc và Kế hoạch tuần. Việc của bạn khác chỉ hiện ở đây và ở bộ lọc Nhóm.',
          icon: LucideIcons.info,
        ),
      ]),
    );
  }

  Future<void> _share(BuildContext context, List<TaskItem> subs) async {
    final lines = [
      '📌 ${pr.title} · hạn chính ${weekdayName(pr.due)} ${dm(pr.due)} ${hm(pr.due)}',
      for (final t in subs)
        '${t.done ? '✅' : '▫️'} ${t.title} · ${t.isMine ? data.myName : t.assignee} · hạn ${t.due == null ? '?' : '${dm(t.due!)} ${hm(t.due!)}'}',
      '(gửi từ MyFlow)',
    ];
    await Clipboard.setData(ClipboardData(text: lines.join('\n')));
    if (context.mounted) showFlowSnack(context, 'Đã chép danh sách việc. Dán vào nhóm Zalo.');
  }

  Future<void> _changeDue(BuildContext context, WidgetRef ref, List<TaskItem> subs) async {
    final d = await showDatePicker(
        context: context, initialDate: pr.due, firstDate: DateTime(2020), lastDate: DateTime(2100));
    if (d == null) return;
    final due = DateTime(d.year, d.month, d.day, pr.due.hour, pr.due.minute);
    final repo = await ref.read(repoProvider.future);
    await repo.upsertProject(Project(
        id: pr.id,
        title: pr.title,
        teamId: pr.teamId,
        due: due,
        course: pr.course,
        sourceId: pr.sourceId,
        createdAt: pr.createdAt));
    for (final t in subs) {
      await repo.upsertTask(t.copyWith(due: addDays(due, -(t.offsetDays ?? 0))));
    }
    ref.invalidate(appDataProvider);
    if (context.mounted) showFlowSnack(context, 'Đã dời hạn chính và tính lại ${subs.length} hạn nội bộ.');
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final nav = Navigator.of(context);
    final ok = await confirmDialog(context, 'Xoá dự án “${pr.title}”?',
        message: 'Xoá cả các việc con.', ok: 'Xoá', danger: true);
    if (!ok) return;
    final repo = await ref.read(repoProvider.future);
    await repo.deleteProject(pr.id);
    ref.invalidate(appDataProvider);
    nav.pop();
  }

  Future<void> _editSub(BuildContext context, WidgetRef ref, TaskItem? t) async {
    final team = pr.teamId == null ? null : data.team(pr.teamId!);
    final people = ['', ...?team?.members.map((m) => m.name), 'Cả nhóm'];
    final title = TextEditingController(text: t?.title ?? '');
    final est = TextEditingController(text: '${t?.estimateMin ?? 120}');
    var who = t?.assignee ?? '';
    if (!people.contains(who)) people.add(who);
    var offset = t?.offsetDays ?? 3;
    var done = t?.done ?? false;
    final ok = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => Padding(
          padding: EdgeInsets.only(left: 20, right: 20, bottom: MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(t == null ? 'Việc con mới' : 'Sửa việc con', style: ctx.text.titleLarge),
            const SizedBox(height: 12),
            TextField(controller: title, autofocus: t == null, decoration: const InputDecoration(labelText: 'Việc')),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: who,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Người phụ trách'),
              items: [
                for (final n in people) DropdownMenuItem(value: n, child: Text(n.isEmpty ? '${data.myName} (bạn)' : n))
              ],
              onChanged: (v) => setState(() => who = v ?? who),
            ),
            const SizedBox(height: 10),
            Row(children: [
              const Expanded(child: Text('Trước hạn chính', style: TextStyle(fontWeight: FontWeight.w600))),
              IconButton(
                  onPressed: offset > 0 ? () => setState(() => offset--) : null,
                  icon: const Icon(LucideIcons.circleMinus)),
              Text('$offset ngày', style: const TextStyle(fontWeight: FontWeight.w700)),
              IconButton(onPressed: () => setState(() => offset++), icon: const Icon(LucideIcons.circlePlus)),
            ]),
            Muted('Hạn nội bộ: ${weekdayName(addDays(pr.due, -offset))} ${dm(addDays(pr.due, -offset))} ${hm(pr.due)}',
                size: 12),
            const SizedBox(height: 10),
            TextField(
                controller: est,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Ước lượng (phút)')),
            if (t != null)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: done,
                onChanged: (v) => setState(() => done = v),
                title: const Text('Đã xong'),
              ),
            const SizedBox(height: 12),
            Row(children: [
              if (t != null) TextButton(onPressed: () => Navigator.pop(ctx, 'delete'), child: const Text('Xoá')),
              const Spacer(),
              ToneButton(label: 'Lưu', tone: Tone.shift, onPressed: () => Navigator.pop(ctx, 'save')),
            ]),
          ]),
        ),
      ),
    );
    if (ok == null) return;
    final repo = await ref.read(repoProvider.future);
    if (ok == 'delete' && t != null) {
      await repo.deleteTask(t.id);
    } else if (title.text.trim().isNotEmpty) {
      await repo.upsertTask(TaskItem(
        id: t?.id ?? newId(),
        title: title.text.trim(),
        due: addDays(pr.due, -offset),
        estimateMin: int.tryParse(est.text) ?? 120,
        priority: t?.priority ?? 2,
        done: done,
        teamId: pr.teamId,
        projectId: pr.id,
        assignee: who.isEmpty ? null : who,
        offsetDays: offset,
        actualMin: t?.actualMin,
        sourceId: t?.sourceId,
      ));
    }
    ref.invalidate(appDataProvider);
  }
}
