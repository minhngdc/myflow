import 'package:image_picker/image_picker.dart';

class PickerService {
  final ImagePicker _picker = ImagePicker();

  Future<List<String>> pickImages() async {
    final files = await _picker.pickMultiImage();
    return files.map((f) => f.path).toList();
  }

  /// Chụp ảnh giấy (thời khoá biểu in, bảng ca dán tường) bằng camera của máy.
  Future<String?> takePhoto() async {
    final f = await _picker.pickImage(source: ImageSource.camera, imageQuality: 92);
    return f?.path;
  }

  Future<String?> pickOne() async {
    final f = await _picker.pickImage(source: ImageSource.gallery);
    return f?.path;
  }
}
