import 'dart:io';

import 'package:receive_sharing_intent/receive_sharing_intent.dart';

class SharedInput {
  const SharedInput({this.imagePath, this.text});
  final String? imagePath;
  final String? text;
}

/// Nhận ảnh hoặc chữ được chia sẻ từ app khác (Zalo, Ảnh, trình duyệt…).
class ShareService {
  // Plugin chỉ hỗ trợ Android/iOS; trên macOS sẽ ném MissingPluginException.
  static final bool _supported = Platform.isAndroid || Platform.isIOS;

  Stream<List<SharedInput>> stream() => _supported
      ? ReceiveSharingIntent.instance.getMediaStream().map(_convert)
      : const Stream.empty();

  Future<List<SharedInput>> initial() async {
    if (!_supported) return const [];
    final files = await ReceiveSharingIntent.instance.getInitialMedia();
    ReceiveSharingIntent.instance.reset();
    return _convert(files);
  }

  List<SharedInput> _convert(List<SharedMediaFile> files) {
    final out = <SharedInput>[];
    for (final f in files) {
      if (f.type == SharedMediaType.image) {
        out.add(SharedInput(imagePath: f.path));
      } else if (f.type == SharedMediaType.text ||
          f.type == SharedMediaType.url) {
        out.add(SharedInput(text: f.path));
      }
    }
    return out;
  }
}
