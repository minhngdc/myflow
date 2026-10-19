import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/time_utils.dart';
import '../../domain/availability_codec.dart';
import '../../domain/models.dart';
import '../../state/busy.dart';
import '../../state/providers.dart';
import '../widgets/code_share_sheet.dart';
import '../widgets/heatmap.dart';

/// Mã lịch của tôi (C3): chọn mức chia sẻ, xem đúng thứ nhóm sẽ thấy, rồi mới tạo mã.
class MyCodeScreen extends ConsumerStatefulWidget {
  const MyCodeScreen({super.key});

  @override
  ConsumerState<MyCodeScreen> createState() => _MyCodeScreenState();
}

class _MyCodeScreenState extends ConsumerState<MyCodeScreen> {
  int _level = 0; // 0 chỉ trả lời; 1 bận/rảnh, 2/3 làm mờ
  List<TimeRange>? _busy;
  String? _issuedCode;
  late final DateTime _monday = startOfWeek(DateTime.now());

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final data = await ref.read(appDataProvider.future);
    final busy = await myBusy(
        data, _monday, DateTime(_monday.year, _monday.month, _monday.day + 7));
    if (mounted) {
      setState(() => _busy = busy);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _busy;
    return Scaffold(
      appBar: AppBar(title: const Text('Mã lịch của tôi')),
      body: busy == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                    'Mã chỉ chứa ô bận hoặc rảnh trong tuần này, không có tên môn hay nội dung. '
                    'Nếu không muốn lộ cả tuần, hãy để trưởng nhóm dùng Hỏi giờ: máy bạn chỉ trả lời được/không.'),
                const SizedBox(height: 16),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 0, label: Text('Chỉ trả lời')),
                    ButtonSegment(value: 1, label: Text('Bận/rảnh')),
                    ButtonSegment(value: 2, label: Text('Mờ 1 giờ')),
                    ButtonSegment(value: 3, label: Text('Mờ 2 giờ')),
                  ],
                  selected: {_level},
                  onSelectionChanged: (s) => setState(() => _level = s.first),
                ),
                const SizedBox(height: 16),
                if (_level == 0)
                  const Text(
                      'Chế độ này không tạo mã lịch. Bạn chỉ trả lời được/không khi nhận mã Hỏi giờ.')
                else ...[
                  Text('Xem như nhóm thấy',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  AvailabilityHeatmap(
                      heat: AvailabilityCodec.heat([_bits(busy)])),
                ],
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _level == 0
                      ? null
                      : () async {
                          final currentContext = context;
                          final code = AvailabilityCodec.encode(
                              _bits(busy), _monday,
                              level: _level);
                          final expires = _monday.add(const Duration(days: 7));
                          final repo = await ref.read(repoProvider.future);
                          await repo.issueCode(
                            code,
                            level: _level == 1 ? 'busy' : 'blur${_level - 1}',
                            expires: expires,
                          );
                          if (!mounted || !currentContext.mounted) {
                            return;
                          }
                          setState(() => _issuedCode = code);
                          showCodeShareSheet(
                            currentContext,
                            title:
                                'Mã lịch tuần ${dm(_monday)} · hết hạn ${dm(expires)}',
                            code: code,
                            message: 'Mã lịch MyFlow của mình tuần này:\n$code',
                          );
                        },
                  icon: const Icon(LucideIcons.qrCode),
                  label: const Text('Tạo mã'),
                ),
                if (_issuedCode != null)
                  TextButton.icon(
                    onPressed: () async {
                      final currentContext = context;
                      await (await ref.read(repoProvider.future))
                          .revokeCode(_issuedCode!);
                      if (!mounted || !currentContext.mounted) {
                        return;
                      }
                      setState(() => _issuedCode = null);
                      ScaffoldMessenger.of(currentContext).showSnackBar(
                        const SnackBar(
                            content: Text('Đã thu hồi mã lịch vừa phát.')),
                      );
                    },
                    icon: const Icon(LucideIcons.ban),
                    label: const Text('Thu hồi mã vừa phát'),
                  ),
              ],
            ),
    );
  }

  List<bool> _bits(List<TimeRange> busy) =>
      AvailabilityCodec.busyBits(busy, _monday,
          blurHours: _level == 1 ? 0 : _level - 1);
}
