import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/ids.dart';
import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../domain/models.dart';
import '../../domain/planner.dart';
import '../../state/providers.dart';
import '../projects/projects_screen.dart';
import '../widgets/ui.dart';

/// Kế hoạch tuần (E2) và kế hoạch tính lùi (E3).
/// Kiểm tra kịp hạn theo EDF (mục 17G): R(D_i) = Σ_{j: D_j ≤ D_i} r_j ≤ A(now, D_i) với mọi i; thiếu = R − A.
class PlanScreen extends ConsumerStatefulWidget {
  const PlanScreen({super.key, this.backward = false});
  final bool backward;

  @override
  ConsumerState<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends ConsumerState<PlanScreen> {
  late bool _back = widget.backward;
  String? _targetId;
  double _hours = 24;

  String _h(int m) => (m / 60).toStringAsFixed(1).replaceAll('.', ',');

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appDataProvider);
    return Scaffold(
      appBar: AppBar(title: Text(_back ? 'Ôn thi tính lùi' : 'Kế hoạch tuần')),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(e),
        data: (data) => FlowList(bottom: 32, top: 0, children: [
          FlowSegmented<bool>(
            values: const [false, true],
            labels: const ['Có kịp hạn không', 'Ôn thi tính lùi'],
            selected: _back,
            onChanged: (v) => setState(() => _back = v),
          ),
          const SizedBox(height: 12),
          if (_back) ..._backward(context, data) else ..._edf(context, data),
        ]),
      ),
    );
  }

  // ---------------- EDF ----------------
  List<Widget> _edf(BuildContext context, AppData data) {
    final p = context.flow;
    final now = DateTime.now();
    final busy = data.occurrences(now, now.add(const Duration(days: 14))).map((o) => o.range).toList();
    final planner = Planner();
    final mine = data.myTasks;
    final checks = planner.edf(mine, busy, now, k: data.kFactor);
    if (checks.isEmpty) {
      return const [
        EmptyState(
          icon: LucideIcons.calendarCheck,
          title: 'Chưa có việc nào có hạn',
          message: 'Thêm việc có hạn để app so giờ cần làm với giờ trống.',
        ),
      ];
    }
    final over = checks.where((c) => c.overloaded).toList();
    final plan = planner.scheduleBlocks(mine, busy, now, k: data.kFactor);
    final shown = checks.take(5).toList();
    final maxV = shown.fold<int>(60, (m, c) => [m, c.requiredMin, c.availableMin].reduce((a, b) => a > b ? a : b));
    final maxH = ((maxV / 60) / 4).ceil() * 4;
    final scaleMax = (maxH == 0 ? 4 : maxH) * 60;

    Widget bar(double v, Color c) => SizedBox(
          height: 14,
          child: Stack(children: [
            Positioned.fill(
                child: Container(decoration: BoxDecoration(color: p.surface2, borderRadius: BorderRadius.circular(7)))),
            FractionallySizedBox(
              widthFactor: v.clamp(0.0, 1.0).toDouble(),
              child: Container(decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(7))),
            ),
          ]),
        );

    return [
      if (over.isNotEmpty)
        FlowCard(
          tone: Tone.alert,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Eyebrow('Không đủ giờ', icon: LucideIcons.triangleAlert, tone: Tone.alert),
            const SizedBox(height: 4),
            Text('Thiếu ${_h(over.first.deficitMin)} giờ trước ${over.first.task.title}',
                style: context.text.titleMedium),
            Muted(
                'Cần ${_h(over.first.requiredMin)} giờ, chỉ còn ${_h(over.first.availableMin)} giờ trống từ bây giờ đến '
                '${whenLabel(over.first.task.due!, now).toLowerCase()}. Dời bớt việc hoặc xin dời hạn.'),
          ]),
        )
      else
        FlowCard(
          tone: Tone.group,
          child: Row(children: [
            Icon(LucideIcons.circleCheck, color: p.strong(Tone.group)),
            const SizedBox(width: 10),
            const Expanded(
                child: Text('Tuần này ổn: hạn nào cũng đủ giờ trống.', style: TextStyle(fontWeight: FontWeight.w700))),
          ]),
        ),
      const SectionHeader('Giờ cần làm so với giờ trống'),
      FlowCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < shown.length; i++) ...[
            if (i > 0) Divider(color: p.line, height: 20),
            Row(children: [
              Expanded(
                  child: Text(shown[i].task.title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
              Muted(whenLabel(shown[i].task.due!, now), size: 12.5),
            ]),
            const SizedBox(height: 6),
            bar(shown[i].requiredMin / scaleMax, shown[i].overloaded ? p.base(Tone.alert) : p.base(Tone.deadline)),
            const SizedBox(height: 4),
            bar(shown[i].availableMin / scaleMax, p.base(Tone.group)),
            const SizedBox(height: 4),
            Row(children: [
              Text('Cần ${_h(shown[i].requiredMin)} giờ',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: shown[i].overloaded ? FontWeight.w700 : FontWeight.w400,
                      color: shown[i].overloaded ? p.strong(Tone.alert) : p.ink2)),
              const Spacer(),
              Muted('Trống ${_h(shown[i].availableMin)} giờ', size: 12),
            ]),
          ],
          const SizedBox(height: 8),
          Row(children: [
            for (var t = 0; t <= 4; t++) ...[
              if (t > 0) const Spacer(),
              Text('${(scaleMax / 60 / 4 * t).round()} giờ', style: TextStyle(fontSize: 10, color: p.ink3)),
            ],
          ]),
          const SizedBox(height: 6),
          Wrap(spacing: 12, children: [
            _legend(p.base(Tone.deadline), 'Cần làm (cộng dồn các hạn trước đó)'),
            _legend(p.base(Tone.group), 'Trống'),
          ]),
        ]),
      ),
      const SectionHeader('Lịch làm gợi ý · hạn sớm làm trước'),
      FlowCard(
        child: Column(children: [
          for (var i = 0; i < plan.blocks.length && i < 10; i++)
            _blockRow(
              context,
              whenLabel(plan.blocks[i].start, now).replaceFirst(' · ', ' '),
              '${plan.blocks[i].task.title} · ${minutesText(plan.blocks[i].minutes)}',
              (plan.blocks[i].task.due!.difference(now).inHours < 24) ? Tone.alert : Tone.deadline,
              first: i == 0,
            ),
          if (plan.blocks.length > 10) Muted('… và ${plan.blocks.length - 10} khối nữa', size: 12),
          for (final e in plan.unplaced.entries)
            _blockRow(context, 'Chưa có chỗ', '${e.key.title} · ${minutesText(e.value)}', Tone.alert, dashed: true),
          if (plan.blocks.isEmpty && plan.unplaced.isEmpty) const Muted('Không có việc nào cần xếp.'),
        ]),
      ),
      if (plan.unplaced.isNotEmpty) ...[
        const SectionHeader('Gỡ thế nào?'),
        ListGroup(children: [
          for (final e in plan.unplaced.entries.take(2))
            ListRow(
              lead: const LeadIcon(LucideIcons.handshake, tone: Tone.group),
              title: e.key.projectId != null
                  ? 'Xin dời hạn nội bộ “${e.key.title}”'
                  : 'Dời hạn hoặc chia nhỏ “${e.key.title}”',
              subtitle: 'Còn thiếu ${minutesText(e.value)} trước hạn ${whenLabel(e.key.due!, now).toLowerCase()}',
              chevron: true,
              onTap: e.key.projectId != null
                  ? () => pushScreen(context, const ProjectsScreen())
                  : () => _moveDue(context, e.key),
            ),
          const ListRow(
            lead: LeadIcon(LucideIcons.utensils, tone: Tone.klass),
            title: 'Dùng giờ trưa hoặc tối muộn',
            subtitle: 'App chỉ xếp trong giờ thức; bạn vẫn làm thêm ngoài khung này được',
          ),
        ]),
      ],
    ];
  }

  Widget _legend(Color c, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 4),
        Muted(t, size: 12),
      ]);

  Widget _blockRow(BuildContext context, String time, String text, Tone tone,
      {bool dashed = false, bool first = false}) {
    final p = context.flow;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: first ? null : BoxDecoration(border: Border(top: BorderSide(color: p.line))),
      child: Row(children: [
        SizedBox(
          width: 86,
          child: Text(time,
              style: TextStyle(
                  fontSize: 12,
                  color: dashed ? p.strong(Tone.alert) : p.ink2,
                  fontFeatures: const [FontFeature.tabularFigures()])),
        ),
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: dashed ? null : p.soft(tone),
              border: dashed ? Border.all(color: p.base(Tone.alert)) : null,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(text, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: p.strong(tone))),
          ),
        ),
      ]),
    );
  }

  Future<void> _moveDue(BuildContext context, TaskItem t) async {
    final d = await showDatePicker(
        context: context, initialDate: t.due!, firstDate: DateTime.now(), lastDate: DateTime(2100));
    if (d == null) return;
    final repo = await ref.read(repoProvider.future);
    await repo.upsertTask(t.copyWith(due: DateTime(d.year, d.month, d.day, t.due!.hour, t.due!.minute)));
    ref.invalidate(appDataProvider);
  }

  // ---------------- Tính lùi ----------------
  List<Widget> _backward(BuildContext context, AppData data) {
    final now = DateTime.now();
    final targets = <(String, String, DateTime)>[
      for (final o in data.occurrences(now, addDays(now, 200)))
        if (o.event.kind == EventKind.exam) (o.event.id, o.event.title, o.start),
      for (final t in data.myTasks)
        if (!t.done && t.due != null && t.due!.isAfter(addDays(now, 7)) && t.estimateMin >= 180)
          (t.id, t.title, t.due!),
    ];
    if (targets.isEmpty) {
      return const [
        EmptyState(
          icon: LucideIcons.flag,
          tone: Tone.deadline,
          title: 'Chưa có kỳ thi hay hạn lớn',
          message: 'Thêm ảnh lịch thi hoặc một việc lớn (từ 3 giờ) để chia mốc tính lùi.',
        ),
      ];
    }
    final target = targets.firstWhere((t) => t.$1 == _targetId, orElse: () => targets.last);
    final k = data.kFactor;
    final total = (_hours * 60 * k).round();
    final ms = Planner.backward(target.$3, total, now);
    final days = target.$3.difference(now).inDays;
    return [
      DropdownButtonFormField<String>(
        initialValue: target.$1,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Kỳ thi hoặc hạn lớn'),
        items: [
          for (final t in targets)
            DropdownMenuItem(value: t.$1, child: Text('${t.$2} · ${dm(t.$3)}', overflow: TextOverflow.ellipsis)),
        ],
        onChanged: (v) => setState(() => _targetId = v),
      ),
      const SizedBox(height: 12),
      FlowCard(
        tone: Tone.deadline,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Eyebrow(target.$2, icon: LucideIcons.flag, tone: Tone.deadline),
          TitleL('${dmy(target.$3)} · còn $days ngày'),
          Muted('Bạn định ôn ${_hours.round()} giờ. Theo thói quen làm thật của bạn, nên chừa khoảng ${_h(total)} giờ, '
              'chia lùi từ ngày thi, mốc cuối là tối hôm trước.'),
          Slider(
            value: _hours,
            min: 2,
            max: 60,
            divisions: 29,
            label: '${_hours.round()} giờ',
            onChanged: (v) => setState(() => _hours = v),
          ),
        ]),
      ),
      SectionHeader('Các mốc ôn', count: ms.length),
      ListGroup(children: [
        for (final m in ms)
          ListRow(
            lead: LeadIcon(null,
                tone: m.index == 0 ? Tone.deadline : Tone.neutral,
                child: Text(dm(m.due), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700))),
            title: m.index == ms.length - 1 && ms.length > 1
                ? 'Ôn nhẹ, xem lại lỗi'
                : 'Mốc ${m.index + 1}: ôn phần ${m.index + 1}/${ms.length > 1 ? ms.length - 1 : 1}',
            subtitleWidget: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Muted('${_h(m.minutes)} giờ · xong trước ${whenLabel(m.due, DateTime.now()).toLowerCase()}', size: 12.5),
              const SizedBox(height: 6),
              FlowBar(
                value: ms.isEmpty ? 0 : m.minutes / ms.map((x) => x.minutes).reduce((a, b) => a > b ? a : b),
                color: context.flow.base(Tone.deadline),
                height: 6,
              ),
            ]),
          ),
      ]),
      const SizedBox(height: 12),
      ToneButton(
        label: 'Thêm ${ms.length} mốc ôn vào Việc',
        icon: LucideIcons.calendarCheck,
        expand: true,
        onPressed: () async {
          final repo = await ref.read(repoProvider.future);
          for (final m in ms) {
            await repo.upsertTask(TaskItem(
              id: newId(),
              title: 'Ôn ${target.$2}: mốc ${m.index + 1}/${ms.length}',
              due: m.due,
              estimateMin: (m.minutes / k).round(),
              priority: 2,
            ));
          }
          ref.invalidate(appDataProvider);
          if (context.mounted) showFlowSnack(context, 'Đã thêm ${ms.length} mốc ôn vào Việc.');
        },
      ),
    ];
  }
}
