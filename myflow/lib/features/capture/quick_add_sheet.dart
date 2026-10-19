import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../core/time_utils.dart';
import '../../domain/period_table.dart';
import '../../domain/quick_parser.dart';
import '../../domain/vn_datetime_parser.dart';
import '../../state/providers.dart';
import '../review/review_screen.dart';
import '../widgets/ui.dart';

const _examples = [
  'mai 7h tối họp nhóm ở thư viện',
  'CN tuần sau tiết 1-3 học bù KTL',
  'thứ 6 này 23h59 nộp tiểu luận'
];

Tone _toneOf(QuickKind k) => switch (k) {
      QuickKind.task || QuickKind.exam => Tone.deadline,
      QuickKind.meeting => Tone.group,
      QuickKind.klass => Tone.klass,
      QuickKind.event => Tone.suggest,
    };

IconData _iconOf(QuickKind k) => switch (k) {
      QuickKind.task => LucideIcons.clipboardList,
      QuickKind.exam => LucideIcons.squarePen,
      QuickKind.meeting => LucideIcons.users,
      QuickKind.klass => LucideIcons.graduationCap,
      QuickKind.event => LucideIcons.calendarClock,
    };

/// Gõ nhanh (A5): gõ như nhắn tin, app hiểu ngày giờ tiếng Việt ngay trên máy rồi đưa vào hộp duyệt.
Future<void> showQuickAddSheet(BuildContext context, WidgetRef ref, {String? initial}) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final data = await ref.read(appDataProvider.future);
  if (!context.mounted) return;
  final added = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) =>
        _QuickAdd(periods: data.periods, initial: initial, onSave: (t) => ref.read(captureProvider).fromQuick(t)),
  );
  if (added == true) {
    messenger.showSnackBar(SnackBar(
      content: const Text('Đã thêm vào hộp duyệt'),
      action: SnackBarAction(
        label: 'Mở',
        onPressed: () => navigator.push(MaterialPageRoute(builder: (_) => const ReviewScreen())),
      ),
    ));
  }
}

class _QuickAdd extends StatefulWidget {
  const _QuickAdd({required this.periods, required this.onSave, this.initial});
  final PeriodTable periods;
  final Future<Object?> Function(String) onSave;
  final String? initial;

  @override
  State<_QuickAdd> createState() => _QuickAddState();
}

class _QuickAddState extends State<_QuickAdd> {
  late final TextEditingController _text = TextEditingController(text: widget.initial ?? '');
  late final QuickParser _parser = QuickParser(VnDateTimeParser(periods: widget.periods));
  final DateTime _anchor = DateTime.now();
  bool _saving = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.flow;
    final txt = _text.text.trim();
    final r = txt.isEmpty ? null : _parser.parse(txt, _anchor);
    final s = r?.start;
    return Padding(
      padding: EdgeInsets.only(left: 20, right: 20, bottom: MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Gõ nhanh', style: context.text.titleLarge),
            Muted('Neo theo: ${weekdayName(_anchor)} ${dmy(_anchor)}, ${hm(_anchor)}'),
            const SizedBox(height: 10),
            TextField(
              controller: _text,
              autofocus: true,
              minLines: 2,
              maxLines: 4,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(hintText: 'Ví dụ: thứ 6 này 14h nộp báo cáo Marketing'),
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final e in _examples)
                PillButton(
                  label: e,
                  onTap: () => setState(() {
                    _text.text = e;
                    _text.selection = TextSelection.collapsed(offset: e.length);
                  }),
                ),
            ]),
            const SectionHeader('App hiểu được'),
            FlowCard(
              margin: EdgeInsets.zero,
              child: r == null
                  ? const Muted('Gõ một câu, app sẽ đoán loại mục, tên, ngày và giờ.')
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          ToneChip(quickKindLabel(r.kind), icon: _iconOf(r.kind), tone: _toneOf(r.kind)),
                          const Spacer(),
                          Text('tin cậy ${r.confidence.toStringAsFixed(2).replaceAll('.', ',')}',
                              style: TextStyle(fontFamily: 'monospace', fontSize: 12, color: p.ink2)),
                        ]),
                        const SizedBox(height: 8),
                        Text(r.title, style: context.text.titleMedium),
                        const SizedBox(height: 6),
                        KvList([
                          (
                            r.isTask ? 'Hạn' : 'Ngày',
                            s == null ? 'Chưa rõ, app sẽ hỏi lại' : '${weekdayName(s)}, ${dmy(s)}',
                          ),
                          (
                            'Giờ',
                            s == null || !r.hasTime
                                ? (r.isTask && s != null ? '23:59 (cuối ngày)' : '—')
                                : '${hm(s)}${r.end != null ? '–${hm(r.end!)}' : ''}'
                          ),
                          if (r.location != null) ('Ở đâu', r.location!),
                        ]),
                      ],
                    ),
            ),
            const SizedBox(height: 12),
            ToneButton(
              label: 'Thêm vào hộp duyệt',
              icon: LucideIcons.listPlus,
              expand: true,
              onPressed: txt.isEmpty || _saving
                  ? null
                  : () async {
                      setState(() => _saving = true);
                      await widget.onSave(txt);
                      if (context.mounted) Navigator.pop(context, true);
                    },
            ),
          ],
        ),
      ),
    );
  }
}
