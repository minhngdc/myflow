import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme.dart';
import '../../domain/models.dart';
import '../../state/providers.dart';

/// Ảnh gốc (C4 trong hồ sơ, màn 5): khung tô các vùng chữ đã đọc.
class SourceViewerScreen extends ConsumerWidget {
  const SourceViewerScreen({super.key, required this.sourceId});
  final String sourceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ảnh gốc')),
      body: FutureBuilder<SourceDoc?>(
        future: ref.read(repoProvider.future).then((r) => r.getSource(sourceId)),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final src = snap.data;
          if (src == null) return const Center(child: Text('Không tìm thấy nguồn'));
          final uri = src.uri;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (uri != null && File(uri).existsSync())
                _ImageWithBoxes(path: uri, blocks: src.blocks)
              else
                const Text('Nguồn là chữ được chia sẻ, không có ảnh.'),
              const SizedBox(height: 16),
              Text('Chữ đọc được', style: Theme.of(context).textTheme.titleSmall),
              TextButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: src.blocks
                      .map((b) => b.toJson())
                      .toList()
                      .toString()));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Đã chép dữ liệu OCR.')),
                    );
                  }
                },
                icon: const Icon(LucideIcons.copy),
                label: const Text('Chép dữ liệu OCR'),
              ),
              const SizedBox(height: 4),
              SelectableText(src.ocrText),
            ],
          );
        },
      ),
    );
  }
}

class _ImageWithBoxes extends StatefulWidget {
  const _ImageWithBoxes({required this.path, required this.blocks});
  final String path;
  final List<OcrBlock> blocks;

  @override
  State<_ImageWithBoxes> createState() => _ImageWithBoxesState();
}

class _ImageWithBoxesState extends State<_ImageWithBoxes> {
  Size? _size;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final bytes = await File(widget.path).readAsBytes();
    final img = await decodeImageFromList(bytes);
    if (mounted) setState(() => _size = Size(img.width.toDouble(), img.height.toDouble()));
  }

  @override
  Widget build(BuildContext context) {
    final size = _size;
    if (size == null) return const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()));
    return LayoutBuilder(builder: (context, c) {
      final scale = c.maxWidth / size.width;
      return SizedBox(
        width: c.maxWidth,
        height: size.height * scale,
        child: Stack(
          children: [
            Positioned.fill(child: Image.file(File(widget.path), fit: BoxFit.fill)),
            Positioned.fill(child: CustomPaint(painter: _BoxPainter(widget.blocks, scale))),
          ],
        ),
      );
    });
  }
}

class _BoxPainter extends CustomPainter {
  _BoxPainter(this.blocks, this.scale);
  final List<OcrBlock> blocks;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = FlowColors.suggest.withValues(alpha: 0.12);
    final stroke = Paint()
      ..color = FlowColors.suggest
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final b in blocks) {
      final r = Rect.fromLTRB(b.left * scale, b.top * scale, b.right * scale, b.bottom * scale);
      canvas.drawRect(r, fill);
      canvas.drawRect(r, stroke);
    }
  }

  @override
  bool shouldRepaint(covariant _BoxPainter old) => old.blocks != blocks || old.scale != scale;
}
