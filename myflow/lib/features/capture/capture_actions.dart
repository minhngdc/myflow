import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/picker_service.dart';
import '../../state/providers.dart';
import '../review/review_screen.dart';

/// Chọn nhiều ảnh qua Photo Picker rồi đưa vào luồng đọc.
Future<void> pickAndCapture(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final paths = await PickerService().pickImages();
  if (paths.isEmpty) return;
  var count = 0;
  try {
    for (final p in paths) {
      count += await ref.read(captureProvider).fromImage(p);
    }
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Không đọc được ảnh: $e. Thử Gõ nhanh.')));
    return;
  }
  showCaptureResult(messenger, navigator, count);
}

void showCaptureResult(ScaffoldMessengerState messenger, NavigatorState navigator, int count) {
  messenger.showSnackBar(SnackBar(
    content: Text(count == 0 ? 'Chưa đọc được mục nào. Thử Gõ nhanh.' : 'Đã đọc $count mục. Duyệt để đưa vào lịch.'),
    action: count == 0
        ? null
        : SnackBarAction(
            label: 'Duyệt',
            onPressed: () => navigator.push(MaterialPageRoute(builder: (_) => const ReviewScreen())),
          ),
  ));
}
