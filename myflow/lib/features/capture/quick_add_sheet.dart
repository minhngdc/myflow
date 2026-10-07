import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/providers.dart';

/// Gõ nhanh (A5): một câu tự nhiên thành một việc có hạn.
Future<void> showQuickAddSheet(BuildContext context, WidgetRef ref) async {
  final text = TextEditingController();
  final est = TextEditingController(text: '60');
  final messenger = ScaffoldMessenger.of(context);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(left: 20, right: 20, top: 20, bottom: MediaQuery.of(ctx).viewInsets.bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Gõ nhanh', style: Theme.of(ctx).textTheme.titleMedium),
          const SizedBox(height: 8),
          TextField(
            controller: text,
            autofocus: true,
            decoration: const InputDecoration(hintText: 'Ví dụ: Nộp tiểu luận thứ 6 23h59'),
          ),
          TextField(
            controller: est,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Ước lượng thời gian làm (phút)'),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              final ok = await ref.read(captureProvider).quickAddTask(text.text, int.tryParse(est.text) ?? 60);
              if (ctx.mounted) Navigator.pop(ctx);
              messenger.showSnackBar(SnackBar(content: Text(ok ? 'Đã thêm vào Việc' : 'Bạn chưa nhập nội dung')));
            },
            child: const Text('Thêm vào Việc'),
          ),
        ],
      ),
    ),
  );
}
