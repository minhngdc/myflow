import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../data/app_data.dart';
import '../../domain/models.dart';
import '../../domain/planner.dart';
import '../../state/providers.dart';
import '../widgets/ui.dart';

/// Bây giờ làm gì? (E1): tìm khoảng trống kế tiếp trong giờ thức rồi xếp hạng việc vừa khít,
/// theo ưu tiên, độ gấp và độ vừa. Bấm giờ để học hệ số ước lượng k (mục 17H).
class NowScreen extends ConsumerStatefulWidget {
  const NowScreen({super.key});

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
    if (parts.length != 2) return;
    final ms = int.tryParse(parts[1]);
    final alive = data.tasks.any((t) => t.id == parts[0] && !t.done);
    if (ms == null || !alive) {
      if (parts[0].isNotEmpty) _saveRunning('');
      return;
    }
    _runningId = parts[0];
    _startedAt = DateTime.fromMillisecondsSinceEpoch(ms);
    _startTicker();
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
    if (mounted) showFlowSnack(context, 'Đã bắt đầu “${t.title}”. Bấm Xong khi làm xong để app học thời gian thật.');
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
    if (mounted) {
      showFlowSnack(
          context,
          'Xong sau ${minutesText(actual < 1 ? 1 : actual)}. k: ${k.toStringAsFixed(2)} → ${newK.toStringAsFixed(2)}.'
              .replaceAll('.', ','));
    }
  }

  String _elapsed() {
    final d = DateTime.now().difference(_startedAt ?? DateTime.now());
    final h = d.inHours;
    return '${h > 0 ? '${two(h)}:' : ''}${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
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
          final len = slot?.duration.inMinutes ?? 0;
          final firstMin = ranked.isEmpty ? 0 : (ranked.first.task.estimateMin * k).round();
          String f(double v) => v.toStringAsFixed(2).replaceAll('.', ',');

          return FlowList(bottom: 32, children: [
            if (running != null)
              FlowCard(
                tone: Tone.suggest,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Eyebrow('Đang làm', icon: LucideIcons.timer, tone: Tone.suggest),
                  const SizedBox(height: 4),
                  Text(running.title, style: context.text.titleMedium),
                  const SizedBox(height: 6),
                  Text(_elapsed(),
                      style: TextStyle(
                          fontSize: 40,
                          fontWeight: FontWeight.w700,
                          color: p.strong(Tone.suggest),
                          fontFeatures: const [FontFeature.tabularFigures()])),
                  Muted(
                      'Ước lượng ${minutesText(running.estimateMin)} × k = ${minutesText((running.estimateMin * k).round())}'),
                  const SizedBox(height: 10),
                  Row(children: [
                    ToneButton(
                        label: 'Xong', icon: LucideIcons.check, tone: Tone.group, onPressed: () => _finish(running!, k)),
                    const SizedBox(width: 8),
                    TextButton(onPressed: _cancel, child: const Text('Huỷ bấm giờ')),
                  ]),
                ]),
              ),
            if (slot == null)
              const EmptyState(
                icon: LucideIcons.moon,
                tone: Tone.suggest,
                title: 'Không còn khoảng trống',
                message: 'Hôm nay kín lịch trong giờ thức. Xem Kế hoạch tuần để dời việc sang tối nay hoặc mai.',
              )
            else ...[
              FlowCard(
                tone: Tone.suggest,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Eyebrow('Khoảng trống kế tiếp', icon: LucideIcons.clock, tone: Tone.suggest),
                  TitleL(
                      '${sameDay(slot.start, now) ? '' : '${weekdayName(slot.start)} '}${hm(slot.start)} – ${hm(slot.end)}'),
                  Muted(
                      '${minutesText(len)}${after == null ? '' : ' trước ${after.event.title} (${hm(after.start)}${after.location == null ? '' : ', ${after.location}'})'}'),
                  const SizedBox(height: 10),
                  FlowBar(
                    value: len == 0 ? 0 : (firstMin / len).clamp(0.0, 1.0).toDouble(),
                    color: overdue.isNotEmpty ? p.base(Tone.alert) : p.base(Tone.suggest),
                    height: 10,
                  ),
                  const SizedBox(height: 4),
                  Wrap(alignment: WrapAlignment.spaceBetween, spacing: 12, children: [
                    Muted(ranked.isEmpty ? 'Chưa có việc' : 'Việc #1: ${minutesText(firstMin)}', size: 12),
                    Muted('Khoảng trống ${minutesText(len)}', size: 12),
                  ]),
                ]),
              ),
              if (overdue.isNotEmpty) ...[
                const SectionHeader('Quá hạn · làm trước nếu còn kịp'),
                ListGroup(children: [
                  for (final t in overdue.take(2))
                    ListRow(
                      lead: const LeadIcon(LucideIcons.circleAlert, tone: Tone.alert),
                      title: t.title,
                      subtitle:
                          '${minutesText((t.estimateMin * k).round())} · quá hạn ${spanText(now.difference(t.due!).inMinutes)}',
                      trailing: ToneButton(
                        label: 'Bắt đầu',
                        small: true,
                        soft: true,
                        tone: Tone.alert,
                        onPressed: _runningId != null ? null : () => _start(t),
                      ),
                    ),
                ]),
              ],
              SectionHeader('${ranked.length} việc vừa khít'),
              if (ranked.isEmpty)
                NoteBox.text('Không có việc nào đang mở (việc quá hạn được tách riêng ở trên).',
                    icon: LucideIcons.info),
              for (var i = 0; i < ranked.length; i++)
                FlowCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      ToneChip('#${i + 1}', tone: i == 0 ? Tone.suggest : Tone.deadline),
                      const Spacer(),
                      Text('U = ${f(ranked[i].score)}',
                          style: TextStyle(fontFamily: 'monospace', fontSize: 13, color: p.ink)),
                    ]),
                    const SizedBox(height: 6),
                    Text(ranked[i].task.title, style: context.text.titleMedium),
                    Muted([
                      ranked[i].fits
                          ? minutesText((ranked[i].task.estimateMin * k).round())
                          : '$len phút trong ${(ranked[i].task.estimateMin * k).round()} · làm một khối',
                      if (ranked[i].task.due != null)
                        'hạn ${weekdayName(ranked[i].task.due!).replaceFirst('Thứ ', 'T')} ${hm(ranked[i].task.due!)}',
                    ].join(' · ')),
                    const SizedBox(height: 8),
                    Wrap(spacing: 12, children: [
                      Muted('ưu tiên ${f(ranked[i].priority)}', size: 12),
                      Muted('độ gấp ${f(ranked[i].urgency)}', size: 12),
                      Muted('độ vừa ${f(ranked[i].fit)}', size: 12),
                    ]),
                    const SizedBox(height: 10),
                    ToneButton(
                      label: 'Bắt đầu',
                      icon: LucideIcons.play,
                      tone: Tone.suggest,
                      soft: i != 0,
                      expand: i == 0,
                      small: i != 0,
                      onPressed: _runningId != null ? null : () => _start(ranked[i].task),
                    ),
                  ]),
                ),
            ],
            const SizedBox(height: 4),
            NoteBox.text(
              'U = 0,3·ưu tiên + 0,5·độ gấp + 0,2·độ vừa. Hệ số k = ${f(k)} học từ thời gian làm thật mỗi lần bạn bấm Xong. '
              'Cùng thứ tự với Kế hoạch tuần.',
              icon: LucideIcons.info,
            ),
          ]);
        },
      ),
    );
  }
}
