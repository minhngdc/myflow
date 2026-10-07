import 'package:receive_sharing_intent/receive_sharing_intent.dart';

class SharedInput {
  const SharedInput({this.imagePath, this.text});
  final String? imagePath;
  final String? text;
}

/// Nhận ảnh hoặc chữ được chia sẻ từ app khác (Zalo, Ảnh, trình duyệt…).
class ShareService {
  Stream<List<SharedInput>> stream() => ReceiveSharingIntent.instance.getMediaStream().map(_convert);

  Future<List<SharedInput>> initial() async {
    final files = await ReceiveSharingIntent.instance.getInitialMedia();
    ReceiveSharingIntent.instance.reset();
    return _convert(files);
  }

  List<SharedInput> _convert(List<SharedMediaFile> files) {
    final out = <SharedInput>[];
    for (final f in files) {
      if (f.type == SharedMediaType.image) {
        out.add(SharedInput(imagePath: f.path));
      } else if (f.type == SharedMediaType.text || f.type == SharedMediaType.url) {
        out.add(SharedInput(text: f.path));
      }
    }
    return out;
  }
}
