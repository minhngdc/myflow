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

/// Bây giờ làm gì? (E1) và hiệu chỉnh ước lượng theo thời gian làm thật (E2 / mục 17H).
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
    await repo.upsertTask(t.copyWith(done: true, actualMin: actual));
    await repo.setSetting(
        'k',
        Planner.updateK(k, actual < 1 ? 1 : actual, t.estimateMin)
            .toStringAsFixed(3));
    await repo.setSetting(_settingKey, '');
    _stopTicker();
    setState(() {
      _runningId = null;
      _startedAt = null;
    });
    ref.invalidate(appDataProvider);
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
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (data) {
          if (!_restored) _restore(data);
          final now = DateTime.now();
          final theme = Theme.of(context);
          TaskItem? running;
          for (final t in data.tasks) {
            if (t.id == _runningId) running = t;
          }
          final busy = data
              .occurrences(now, now.add(const Duration(days: 2)))
              .map((o) => o.range)
              .toList();
          final planner = Planner();
          final slots =
              planner.freeSlots(busy, now, now.add(const Duration(days: 2)));
          final slot = slots.isEmpty ? null : slots.first;
          final ranked = slot == null
              ? <ScoredTask>[]
              : planner.nowWhat(
                  data.tasks.where((t) => t.id != _runningId).toList(),
                  slot,
                  now,
                  k: data.kFactor);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (running != null)
                Card(
                  color: FlowColors.suggest.withValues(alpha: 0.12),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Đang làm', style: theme.textTheme.labelMedium),
                        Text(running.title, style: theme.textTheme.titleMedium),
                        const SizedBox(height: 8),
                        Text(_elapsed(), style: theme.textTheme.displaySmall),
                        Text(
                            'Ước lượng ${minutesText((running.estimateMin * data.kFactor).round())}',
                            style: theme.textTheme.bodySmall),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            FilledButton(
                                onPressed: () =>
                                    _finish(running!, data.kFactor),
                                child: const Text('Xong')),
                            const SizedBox(width: 8),
                            TextButton(
                                onPressed: _cancel, child: const Text('Huỷ')),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              if (slot == null)
                const Text('Hôm nay không còn khoảng trống trong giờ thức.')
              else ...[
                Text('Khoảng trống kế tiếp', style: theme.textTheme.titleSmall),
                Text(
                    '${weekdayName(slot.start)} ${hm(slot.start)}–${hm(slot.end)} · ${minutesText(slot.duration.inMinutes)}',
                    style: theme.textTheme.headlineSmall),
                const SizedBox(height: 16),
                if (ranked.isEmpty)
                  const Text(
                      'Không có việc nào đang mở (việc quá hạn được bỏ qua).'),
                for (final r in ranked)
                  Card(
                    color: r == ranked.first
                        ? FlowColors.suggest.withValues(alpha: 0.10)
                        : null,
                    child: ListTile(
                      title: Text(r.task.title),
                      subtitle: Text([
                        'cần khoảng ${minutesText((r.task.estimateMin * data.kFactor).round())}',
                        if (!r.fits) 'làm một phần',
                        if (r.task.due != null)
                          'hạn ${dm(r.task.due!)} ${hm(r.task.due!)}',
                      ].join(' · ')),
                      trailing: OutlinedButton(
                        onPressed:
                            _runningId != null ? null : () => _start(r.task),
                        child: const Text('Bắt đầu'),
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 12),
              Card(
                child: ListTile(
                  leading: const Icon(LucideIcons.gauge),
                  title: Text(
                      'Hệ số ước lượng k = ${data.kFactor.toStringAsFixed(2)}'),
                  subtitle: Text(data.kFactor > 1.05
                      ? 'Bạn thường làm lâu hơn dự tính. Thời gian cần được nhân với k.'
                      : data.kFactor < 0.95
                          ? 'Bạn thường làm nhanh hơn dự tính.'
                          : 'Ước lượng của bạn khá sát thực tế. k học dần sau mỗi việc bấm Xong.'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
