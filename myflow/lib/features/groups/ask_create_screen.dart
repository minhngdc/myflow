import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/ids.dart';
import '../../core/time_utils.dart';
import '../../domain/ask_protocol.dart';
import '../../domain/availability_codec.dart';
import '../../domain/models.dart';
import '../../state/providers.dart';
import '../widgets/code_share_sheet.dart';

/// Tạo lời hỏi (C1): tối đa 5 khung giờ, có thể kèm lựa chọn kèo, chế độ ẩn danh.
class AskCreateScreen extends ConsumerStatefulWidget {
  const AskCreateScreen({super.key, required this.teamId, required this.heat, required this.weekStart});
  final String teamId;
  final List<double> heat;
  final DateTime weekStart;

  @override
  ConsumerState<AskCreateScreen> createState() => _AskCreateScreenState();
}

class _AskCreateScreenState extends ConsumerState<AskCreateScreen> {
  final _title = TextEditingController(text: 'Họp nhóm');
  final _options = TextEditingController();
  final List<TimeRange> _slots = [];
  int _minutes = 60;
  bool _anonymous = false;
  String _kind = 'meet';

  void _suggest() {
    final s = AvailabilityCodec.suggest(widget.heat, widget.weekStart,
        lenSlots: (_minutes / WeekAvailability.step).ceil(), count: 3, after: DateTime.now());
    setState(() {
      for (final r in s) {
        if (_slots.length < AskProtocol.maxSlots && !_slots.any((x) => x.overlaps(r))) _slots.add(r);
      }
      _slots.sort((a, b) => a.start.compareTo(b.start));
    });
  }

  Future<void> _addSlot() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: dateOnly(now),
      lastDate: now.add(const Duration(days: 60)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 19, minute: 0));
    if (time == null) return;
    final start = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    setState(() {
      if (_slots.length < AskProtocol.maxSlots) _slots.add(TimeRange(start, start.add(Duration(minutes: _minutes))));
      _slots.sort((a, b) => a.start.compareTo(b.start));
    });
  }

  Future<void> _create() async {
    if (_slots.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Thêm ít nhất một khung giờ')));
      return;
    }
    final repo = await ref.read(repoProvider.future);
    final createdToday = await repo.asksCreatedOn(widget.teamId, DateTime.now());
    if (createdToday >= 3) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Mỗi nhóm chỉ được tạo tối đa 3 lời hỏi trong một ngày.')),
        );
      }
      return;
    }
    final invite = AskInvite(
      id: newId(),
      title: _title.text.trim().isEmpty ? 'Hẹn nhóm' : _title.text.trim(),
      kind: _kind,
      slots: _slots,
      options: _options.text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).take(AskProtocol.maxOptions).toList(),
      anonymous: _anonymous,
      expires: DateTime.now().add(const Duration(days: 3)),
    );
    final code = AskProtocol.encodeInvite(invite);
    await repo.insertAsk(AskRecord(id: invite.id, teamId: widget.teamId, code: code, createdAt: DateTime.now()));
    ref.invalidate(appDataProvider);
    if (!mounted) return;
    await showCodeShareSheet(
      context,
      title: 'Gửi lời hỏi cho nhóm',
      code: code,
      message: '${invite.title}: bạn rảnh khung nào? Mở MyFlow → Nhóm → Quét mã (hoặc Dán mã):\n$code',
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Hỏi giờ')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(controller: _title, decoration: const InputDecoration(labelText: 'Nội dung')),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'meet', label: Text('Hẹn')),
              ButtonSegment(value: 'quick', label: Text('Hỏi nhanh')),
              ButtonSegment(value: 'swap', label: Text('Nhờ đổi ca')),
            ],
            selected: {_kind},
            onSelectionChanged: (s) => setState(() => _kind = s.first),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Text('Độ dài mỗi khung'),
              const SizedBox(width: 12),
              DropdownButton<int>(
                value: _minutes,
                items: const [30, 60, 90, 120, 180]
                    .map((m) => DropdownMenuItem(value: m, child: Text(minutesText(m))))
                    .toList(),
                onChanged: (v) => setState(() => _minutes = v ?? 60),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text('Khung giờ (${_slots.length}/${AskProtocol.maxSlots}). Hỏi ít khung để lộ ít thông tin.',
              style: Theme.of(context).textTheme.bodySmall),
          for (var i = 0; i < _slots.length; i++)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${weekdayName(_slots[i].start)} ${dm(_slots[i].start)} · ${hm(_slots[i].start)}–${hm(_slots[i].end)}'),
              trailing: IconButton(icon: const Icon(LucideIcons.x), onPressed: () => setState(() => _slots.removeAt(i))),
            ),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(onPressed: _addSlot, icon: const Icon(LucideIcons.plus), label: const Text('Thêm khung')),
              OutlinedButton.icon(
                  onPressed: _suggest, icon: const Icon(LucideIcons.sparkles), label: const Text('Gợi ý từ bản đồ giờ rảnh')),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _options,
            decoration: const InputDecoration(
                labelText: 'Lựa chọn kèo (tuỳ chọn, cách nhau bởi dấu phẩy)', hintText: 'Cà phê, Thư viện, Online'),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _anonymous,
            onChanged: (v) => setState(() => _anonymous = v),
            title: const Text('Ẩn danh'),
            subtitle: const Text('Chỉ hiện số người được ở mỗi khung, không hiện tên'),
          ),
          const SizedBox(height: 12),
          FilledButton(onPressed: _create, child: const Text('Tạo mã mời')),
        ],
      ),
    );
  }
}
