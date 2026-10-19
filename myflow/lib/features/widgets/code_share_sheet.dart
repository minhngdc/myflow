import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Hiện mã dạng QR và chữ; nút chép để dán vào Zalo.
Future<void> showCodeShareSheet(BuildContext context, {required String title, required String code, String? message}) {
  final messenger = ScaffoldMessenger.of(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, style: Theme.of(ctx).textTheme.titleMedium),
            const SizedBox(height: 12),
            Container(
              color: Colors.white,
              padding: const EdgeInsets.all(8),
              child: QrImageView(data: code, size: 220),
            ),
            const SizedBox(height: 12),
            SelectableText(code, style: const TextStyle(fontSize: 11)),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: message ?? code));
                if (ctx.mounted) Navigator.pop(ctx);
                messenger.showSnackBar(const SnackBar(content: Text('Đã chép. Dán vào Zalo để gửi.')));
              },
              icon: const Icon(LucideIcons.copy),
              label: const Text('Chép để gửi qua Zalo'),
            ),
          ],
        ),
      ),
    ),
  );
}
