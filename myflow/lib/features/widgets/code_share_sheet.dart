import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../core/app_icons.dart';

import '../../core/theme.dart';
import 'ui.dart';

/// Hiện mã dạng QR và chữ; nút chép để dán vào Zalo. Không có server: mã tự mang dữ liệu.
Future<void> showCodeShareSheet(
  BuildContext context, {
  required String title,
  required String code,
  String? message,
  String? subtitle,
  String? note,
  String? secondaryLabel,
  VoidCallback? onSecondary,
}) {
  final messenger = ScaffoldMessenger.of(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: ctx.text.titleLarge),
            if (subtitle != null) ...[const SizedBox(height: 2), Muted(subtitle)],
            const SizedBox(height: 12),
            Center(
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                child: QrImageView(data: code, size: 200, backgroundColor: Colors.white),
              ),
            ),
            const SizedBox(height: 4),
            Center(child: Muted('Quét bằng máy có MyFlow, hoặc dán chữ vào nhóm Zalo.', size: 12)),
            const SizedBox(height: 10),
            CodeBox(code),
            if (note != null) NoteBox.text(note, icon: AppIcons.shield, margin: const EdgeInsets.only(top: 10)),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: code));
                    messenger.showSnackBar(const SnackBar(content: Text('Đã sao chép mã')));
                  },
                  icon: const Icon(AppIcons.copy, size: 18),
                  label: const Text('Sao chép mã'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: message ?? code));
                    if (ctx.mounted) Navigator.pop(ctx);
                    messenger.showSnackBar(const SnackBar(content: Text('Đã chép. Dán vào Zalo để gửi.')));
                  },
<<<<<<< Updated upstream
                  icon: const Icon(LucideIcons.send, size: 18),
                  label: const Text('Chép tin Zalo'),
=======
                  icon: const Icon(AppIcons.send, size: 18),
                  label: const Text('Gửi qua Zalo'),
>>>>>>> Stashed changes
                ),
              ),
            ]),
            if (secondaryLabel != null && onSecondary != null)
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  onSecondary();
                },
                child: Text(secondaryLabel),
              ),
          ],
        ),
      ),
    ),
  );
}
