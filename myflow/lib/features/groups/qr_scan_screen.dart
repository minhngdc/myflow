import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../services/picker_service.dart';

/// Quét mã MyFlow bằng camera, đọc mã từ ảnh, hoặc dán mã chữ (dùng khi demo trên emulator).
class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key});

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  final MobileScannerController _controller = MobileScannerController();
  bool _done = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _finish(String? value) {
    if (_done || value == null || value.trim().isEmpty) return;
    _done = true;
    Navigator.pop(context, value.trim());
  }

  Future<void> _fromImage() async {
    final path = await PickerService().pickOne();
    if (path == null) return;
    try {
      final r = await _controller.analyzeImage(path);
      final value = (r == null || r.barcodes.isEmpty) ? null : r.barcodes.first.rawValue;
      if (value == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Không thấy mã trong ảnh')));
        }
        return;
      }
      _finish(value);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Không đọc được ảnh: $e')));
    }
  }

  Future<void> _paste() async {
    final text = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Dán mã MyFlow'),
        content: TextField(controller: text, maxLines: 4, decoration: const InputDecoration(hintText: 'MFA1.… / MFR1.… / MFW1.…')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, text.text), child: const Text('Dùng mã này')),
        ],
      ),
    );
    _finish(value);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Quét mã MyFlow')),
      body: Column(
        children: [
          Expanded(
            child: MobileScanner(
              controller: _controller,
              onDetect: (capture) {
                final codes = capture.barcodes;
                if (codes.isNotEmpty) _finish(codes.first.rawValue);
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _fromImage,
                    icon: const Icon(LucideIcons.image),
                    label: const Text('Mã từ ảnh'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _paste,
                    icon: const Icon(LucideIcons.clipboardPaste),
                    label: const Text('Dán mã'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
