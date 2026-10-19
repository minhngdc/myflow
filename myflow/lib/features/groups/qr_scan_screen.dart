import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../services/picker_service.dart';
import '../widgets/ui.dart';

/// Quét mã MyFlow bằng camera, đọc mã từ ảnh chụp màn hình (F58), hoặc dán mã chữ (dùng khi demo trên emulator).
/// Camera chỉ được hỏi quyền khi mở màn này; từ chối thì vẫn dùng được "Mã từ ảnh" và "Dán mã".
class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key});

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  final MobileScannerController _controller = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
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
        if (mounted) showFlowSnack(context, 'Không thấy mã QR trong ảnh. Thử ảnh rõ hơn hoặc Dán mã.');
        return;
      }
      _finish(value);
    } catch (e) {
      if (mounted) showFlowSnack(context, 'Không đọc được ảnh: $e');
    }
  }

  Future<void> _paste() async {
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    final text = TextEditingController(text: (clip?.text ?? '').contains('MF') ? clip!.text : '');
    if (!mounted) return;
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Dán mã MyFlow'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Muted('Mã có thể nằm giữa một tin Zalo, app tự tìm tiền tố MFA1. / MFR1. / MFW1. / MFD1.', size: 12.5),
          const SizedBox(height: 8),
          TextField(
              controller: text, maxLines: 5, decoration: const InputDecoration(hintText: 'Dán cả tin nhắn vào đây')),
        ]),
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
    final p = context.flow;
    return Scaffold(
      appBar: AppBar(title: const Text('Quét mã MyFlow')),
      body: Column(
        children: [
          Expanded(
            child: Stack(children: [
              Positioned.fill(
                child: MobileScanner(
                  controller: _controller,
                  onDetect: (capture) {
                    final codes = capture.barcodes;
                    if (codes.isNotEmpty) _finish(codes.first.rawValue);
                  },
                  errorBuilder: (context, error) {
                    final denied = error.errorCode == MobileScannerErrorCode.permissionDenied;
                    return ColoredBox(
                      color: p.paper,
                      child: Center(
                        child: SingleChildScrollView(
                          child: EmptyState(
                            icon: denied ? LucideIcons.cameraOff : LucideIcons.videoOff,
                            tone: Tone.deadline,
                            title: denied ? 'Chưa có quyền camera' : 'Không mở được camera',
                            message: denied
                                ? 'Camera chỉ dùng để quét mã QR. Bạn vẫn có thể đọc mã từ ảnh chụp màn hình hoặc dán mã chữ ở dưới. '
                                    'Muốn quét bằng camera: mở Cài đặt điện thoại → Ứng dụng → MyFlow → Quyền.'
                                : 'Thử “Mã từ ảnh” hoặc “Dán mã” ở dưới.',
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              IgnorePointer(
                child: Center(
                  child: Container(
                    width: 230,
                    height: 230,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.white, width: 3),
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                ),
              ),
            ]),
          ),
          Container(
            color: p.surface,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: SafeArea(
              top: false,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Muted('Quét được mã mời Hỏi giờ, câu trả lời, mã lịch tuần và mã xin dời.', size: 12),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _fromImage,
                      icon: const Icon(LucideIcons.image),
                      label: const Text('Mã từ ảnh'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _paste,
                      icon: const Icon(LucideIcons.clipboardPaste),
                      label: const Text('Dán mã'),
                    ),
                  ),
                ]),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}
