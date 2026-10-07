import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/providers.dart';

const Map<String, String> profileLabels = {
  'student': 'Sinh viên',
  'learner_worker': 'Vừa học vừa làm',
  'shift_worker': 'Đi làm theo ca',
  'office': 'Đi làm giờ hành chính',
};

/// Onboarding (màn 1): chọn hồ sơ (F3), nhập tên dùng khi trả lời Hỏi giờ.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  String _profile = 'student';
  final TextEditingController _name = TextEditingController();

  Future<void> _start() async {
    final repo = await ref.read(repoProvider.future);
    await repo.setSetting('profile', _profile);
    if (_name.text.trim().isNotEmpty) await repo.setSetting('my_name', _name.text.trim());
    await repo.setSetting('onboarded', '1');
    ref.invalidate(appDataProvider);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 24),
            Text('Không nhập, chụp là xếp.', style: theme.textTheme.headlineMedium),
            const SizedBox(height: 12),
            Text(
              'Chia sẻ ảnh thời khoá biểu, bảng ca hay thông báo đổi lịch vào MyFlow. '
              'App đọc ngay trên máy, bạn vuốt để duyệt, lịch tự xếp. '
              'Khi hẹn nhóm, mỗi máy tự trả lời "được" hay "không", nên không ai phải gửi lịch cho ai.',
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 24),
            Text('Bạn là', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: profileLabels.entries
                  .map((e) => ChoiceChip(
                        label: Text(e.value),
                        selected: _profile == e.key,
                        onSelected: (_) => setState(() => _profile = e.key),
                      ))
                  .toList(),
            ),
            const SizedBox(height: 24),
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Tên hiện khi trả lời nhóm', hintText: 'Ví dụ: Minh'),
            ),
            const SizedBox(height: 32),
            FilledButton(onPressed: _start, child: const Text('Bắt đầu')),
            const SizedBox(height: 12),
            Text(
              'App đã có sẵn dữ liệu mẫu để bạn thử. Xoá trong Cài đặt khi dùng thật.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
