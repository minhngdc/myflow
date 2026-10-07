import 'package:image_picker/image_picker.dart';

class PickerService {
  final ImagePicker _picker = ImagePicker();

  Future<List<String>> pickImages() async {
    final files = await _picker.pickMultiImage();
    return files.map((f) => f.path).toList();
  }

  Future<String?> pickOne() async {
    final f = await _picker.pickImage(source: ImageSource.gallery);
    return f?.path;
  }
}
