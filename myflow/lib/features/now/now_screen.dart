import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../domain/models.dart';
import '../../domain/planner.dart';
import '../../state/providers.dart';
import '../plan/plan_screen.dart';
import '../widgets/task_tile.dart';
import '../widgets/ui.dart';

/// Bây giờ làm gì? (E1): tìm khoảng trống kế tiếp rồi gợi ý việc nên làm, theo hạn, mức ưu tiên và độ vừa.
/// Bấm giờ khi làm để app học thời gian thật của bạn (hệ số k, mục 17H) — người dùng không cần biết công thức.
class NowScreen extends ConsumerStatefulWidget {
  const NowScreen({super.key, this.startTaskId});

  /// Mở màn và bắt đầu bấm giờ ngay cho việc này (từ nút Bắt đầu ở nơi khác).
  final String? startTaskId;

  @override
  ConsumerState<NowScreen> createState() => _NowScreenState();
}

class _NowScreenState extends ConsumerState<NowScreen> {
  static const _settingKey = 'running_task';

  String? _runningId;
  DateTime? _startedAt;
  bool _restored = false;
  Timer? _ticker;

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  /// Khôi phục việc đang làm dở khi mở lại màn hoặc app ("id|mili giây bắt đầu").
  void _restore(AppData data) {
    _restored = true;
    final parts = (data.settings[_settingKey] ?? '').split('|');
    final ms = parts.length == 2 ? int.tryParse(parts[1]) : null;
    final alive = parts.length == 2 && data.tasks.any((t) => t.id == parts[0] && !t.done);
    if (ms != null && alive) {
      _runningId = parts[0];
      _startedAt = DateTime.fromMillisecondsSinceEpoch(ms);
      _startTicker();
      return;
    }
    if (parts.first.isNotEmpty) _saveRunning('');
    final want = widget.startTaskId;
    if (want != null) {
      for (final t in data.tasks) {
        if (t.id == want && !t.done) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _start(t));
          break;
        }
      }
    }
  }

  Future<void> _saveRunning(String value) async {
    final repo = await ref.read(repoProvider.future);
    await repo.setSetting(_settingKey, value);
  }

  Future<void> _start(TaskItem t) async {
    final now = DateTime.now();
    setState(() {
      _runningId = t.id;
      _startedAt = now;
    });
    _startTicker();
    await _saveRunning('${t.id}|${now.millisecondsSinceEpoch}');
  }

  Future<void> _cancel() async {
    _stopTicker();
    setState(() {
      _runningId = null;
      _startedAt = null;
    });
    await _saveRunning('');
  }

  Future<void> _finish(TaskItem t, double k) async {
    final started = _startedAt;
    if (started == null) return;
    final actual = DateTime.now().difference(started).inMinutes;
    final repo = await ref.read(repoProvider.future);
    final newK = Planner.updateK(k, actual < 1 ? 1 : actual, t.estimateMin);
    await repo.upsertTask(t.copyWith(done: true, actualMin: actual));
    await repo.setSetting('k', newK.toStringAsFixed(3));
    await repo.setSetting(_settingKey, '');
    _stopTicker();
    setState(() {
      _runningId = null;
      _startedAt = null;
    });
    ref.invalidate(appDataProvider);
    if (!mounted) return;
    final est = t.estimateMin;
    final a = actual < 1 ? 1 : actual;
    final how = a > est * 1.15
        ? 'lâu hơn dự kiến, lần sau app sẽ chừa thêm giờ'
        : (a < est * 0.85 ? 'nhanh hơn dự kiến' : 'đúng như dự kiến');
    showFlowSnack(context, 'Xong “${t.title}” sau ${minutesText(a)}, $how.');
  }

  String _elapsed() {
    final d = DateTime.now().difference(_startedAt ?? DateTime.now());
    final h = d.inHours;
    return '${h > 0 ? '$h:' : ''}${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
  }

  /// Lý do gợi ý bằng lời: từ ba thành phần của điểm (gấp, ưu tiên, vừa khoảng trống).
  List<(String, Tone)> _reasons(ScoredTask s, DateTime now) {
    final out = <(String, Tone)>[];
    final due = s.task.due;
    if (due != null && s.urgency >= 0.5) out.add(('Gấp · hạn ${dueShort(due, now).toLowerCase()}', Tone.alert));
    if (s.task.priority >= 3) out.add(('Ưu tiên cao', Tone.deadline));
    if (s.fits && s.fit >= 0.6) out.add(('Vừa khoảng trống', Tone.group));
    if (!s.fits) out.add(('Làm trước một phần', Tone.neutral));
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(appDataProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Bây giờ làm gì?')),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(e),
        data: (data) {
          if (!_restored) _restore(data);
          final p = context.flow;
          final now = DateTime.now();
          TaskItem? running;
          for (final t in data.tasks) {
            if (t.id == _runningId) running = t;
          }
          final occ = data.occurrences(now, now.add(const Duration(days: 2)));
          final busy = occ.map((o) => o.range).toList();
          final planner = Planner();
          final slots = planner.freeSlots(busy, now, now.add(const Duration(days: 2)));
          final slot = slots.isEmpty ? null : slots.first;
          Occurrence? after;
          if (slot != null) {
            for (final o in occ) {
              if (!o.start.isBefore(slot.end)) {
                after = o;
                break;
              }
            }
          }
          final mine = data.myTasks;
          final overdue =
              mine.where((t) => !t.done && t.due != null && t.due!.isBefore(now) && t.id != _runningId).toList();
          final ranked = slot == null
              ? <ScoredTask>[]
              : planner.nowWhat(mine.where((t) => t.id != _runningId).toList(), slot, now, k: data.kFactor);
          final k = data.kFactor;

          return FlowList(bottom: 32, children: [
            if (running != null) _runningCard(context, running, k),
            if (slot == null)
              EmptyState(
                icon: LucideIcons.moon,
                tone: Tone.suggest,
                title: 'Không còn khoảng trống',
                message: 'Hai ngày tới đã kín lịch. Xem kế hoạch tuần để dời bớt việc.',
                actions: [
                  ToneButton(
                    label: 'Kế hoạch tuần',
                    icon: LucideIcons.chartColumn,
                    soft: true,
                    tone: Tone.suggest,
                    onPressed: () => pushScreen(context, const PlanScreen()),
                  ),
                ],
              )
            else ...[
              FlowCard(
                tone: Tone.suggest,
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  LeadIcon(LucideIcons.clock, tone: Tone.suggest, background: p.surface),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(
                          !slot.start.isAfter(now.add(const Duration(minutes: 5)))
                              ? 'Bạn đang rảnh tới ${hm(slot.end)}'
                              : 'Rảnh ${whenLabel(slot.start, now).toLowerCase()}–${hm(slot.end)}',
                          style: context.text.titleMedium),
                      const SizedBox(height: 2),
                      Muted('${minutesText(slot.duration.inMinutes)}'
                          '${after == null ? '' : ', trước ${after.event.title} lúc ${hm(after.start)}'}'),
                    ]),
                  ),
                ]),
              ),
              if (overdue.isNotEmpty) ...[
                SectionHeader('Quá hạn, làm trước nếu còn kịp', count: overdue.length),
                ListGroup(inset: 48, children: [
                  for (final t in overdue.take(3))
                    _SuggestRow(
                      task: t,
                      sub:
                          'Quá hạn ${spanText(now.difference(t.due!).inMinutes)} · khoảng ${estimateText(t.estimateMin, k)}',
                      reasons: const [],
                      tone: Tone.alert,
                      onStart: _runningId != null ? null : () => _start(t),
                    ),
                ]),
              ],
              SectionHeader('Nên làm bây giờ', count: ranked.isEmpty ? null : ranked.length),
              if (ranked.isEmpty)
                const NoteBox(
                    icon: LucideIcons.partyPopper, child: Text('Không còn việc nào đang mở. Nghỉ ngơi chút nhé!'))
              else
                ListGroup(inset: 48, children: [
                  for (var i = 0; i < ranked.length; i++)
                    _SuggestRow(
                      task: ranked[i].task,
                      highlight: i == 0,
                      sub: [
                        'Khoảng ${estimateText(ranked[i].task.estimateMin, k)}',
                        if (ranked[i].task.due != null) 'hạn ${whenLabel(ranked[i].task.due!, now).toLowerCase()}',
                      ].join(' · '),
                      reasons: _reasons(ranked[i], now),
                      tone: Tone.suggest,
                      onStart: _runningId != null ? null : () => _start(ranked[i].task),
                    ),
                ]),
            ],
            const SizedBox(height: 14),
            const NoteBox(
              icon: LucideIcons.lightbulb,
              child:
                  Text('Thứ tự dựa trên hạn, mức ưu tiên và độ vừa với khoảng trống. Mỗi lần bạn bấm Bắt đầu rồi Xong, '
                      'app học thời gian làm thật để ước tính sát hơn.'),
            ),
          ]);
        },
      ),
    );
  }

  Widget _runningCard(BuildContext context, TaskItem running, double k) {
    final p = context.flow;
    final target = (running.estimateMin * k).round().clamp(5, 24 * 60);
    final elapsed = DateTime.now().difference(_startedAt ?? DateTime.now());
    final progress = elapsed.inSeconds / (target * 60);
    final over = progress > 1;
    return FlowCard(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      child: Column(children: [
        Eyebrow('Đang làm',
            icon: LucideIcons.timer, tone: Tone.suggest, trailing: Muted('dự kiến ${minutesText(target)}', size: 12.5)),
        const SizedBox(height: 14),
        SizedBox(
          width: 210,
          height: 210,
          child: CustomPaint(
            painter: _RingPainter(
              progress: progress.clamp(0.0, 1.0),
              color: over ? p.base(Tone.deadline) : p.base(Tone.suggest),
              track: p.surface2,
            ),
            child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(_elapsed(),
                    style: TextStyle(
                        fontSize: 44,
                        fontWeight: FontWeight.w800,
                        color: p.ink,
                        fontFeatures: const [FontFeature.tabularFigures()])),
                Text(over ? 'quá dự kiến' : 'còn ${minutesText((target - elapsed.inMinutes).clamp(1, 24 * 60))}',
                    style: TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700, color: over ? p.strong(Tone.deadline) : p.ink3)),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(running.title, textAlign: TextAlign.center, style: context.text.titleMedium),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: OutlinedButton(onPressed: _cancel, child: const Text('Dừng'))),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: ToneButton(
                label: 'Xong',
                icon: LucideIcons.check,
                tone: Tone.group,
                expand: true,
                onPressed: () => _finish(running, k)),
          ),
        ]),
      ]),
    );
  }
}

class _SuggestRow extends StatelessWidget {
  const _SuggestRow({
    required this.task,
    required this.sub,
    required this.reasons,
    required this.tone,
    required this.onStart,
    this.highlight = false,
  });
  final TaskItem task;
  final String sub;
  final List<(String, Tone)> reasons;
  final Tone tone;
  final VoidCallback? onStart;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    return Container(
      color: highlight ? p.soft(Tone.suggest).withValues(alpha: 0.5) : null,
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      child: Row(children: [
        Container(
          width: 8,
          height: 8,
          margin: const EdgeInsets.only(right: 12),
          decoration: BoxDecoration(color: TaskCheck.colorFor(context, task.priority), shape: BoxShape.circle),
        ),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(task.title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.ink)),
            const SizedBox(height: 2),
            Muted(sub, size: 12.5),
            if (reasons.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 4, children: [for (final (t, tone) in reasons) ToneChip(t, tone: tone)]),
            ],
          ]),
        ),
        const SizedBox(width: 8),
        ToneButton(label: 'Bắt đầu', small: true, soft: !highlight, tone: tone, onPressed: onStart),
      ]),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.progress, required this.color, required this.track});
  final double progress;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 14.0;
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2);
    final bg = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    final fg = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke;
    canvas.drawArc(r, 0, 2 * math.pi, false, bg);
    if (progress > 0) canvas.drawArc(r, -math.pi / 2, 2 * math.pi * progress, false, fg);
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => old.progress != progress || old.color != color;
}
