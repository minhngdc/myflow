import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../domain/models.dart';

class OcrResult {
  const OcrResult(this.text, this.blocks);
  final String text;
  final List<OcrBlock> blocks;
}

/// Đọc chữ trên máy bằng ML Kit (bộ chữ Latin, có tiếng Việt). Không gửi ảnh đi đâu.
class OcrService {
  final TextRecognizer _recognizer =
      TextRecognizer(script: TextRecognitionScript.latin);

  Future<OcrResult> read(String path) async {
    final input = InputImage.fromFilePath(path);
    final result = await _recognizer.processImage(input);
    final blocks = <OcrBlock>[];
    for (final block in result.blocks) {
      for (final line in block.lines) {
        final r = line.boundingBox;
        blocks.add(OcrBlock(line.text, r.left, r.top, r.right, r.bottom));
      }
    }
    return OcrResult(result.text, blocks);
  }

  Future<void> dispose() => _recognizer.close();
}
