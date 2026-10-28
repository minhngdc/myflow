// Bộ hình minh hoạ MyFlow V15 (assets/visual_assets_complete): mascot N8, cảnh Nền nhà, avatar tròn, icon minh
// hoạ, sticker trạng thái. Icon nghiệp vụ dùng Font Awesome (tương phản tốt, hỗ trợ tối); PNG chỉ ở chỗ minh hoạ.
// Hình nền toàn app nằm riêng ở assets/themes (xem features/widgets/wallpaper.dart), không dùng cho cảnh mascot.

/// Tư thế mascot N8, mỗi tư thế một file PNG nền trong suốt 512×512.
enum N8Pose {
  idle('idle'),
  portrait('portrait'),
  reading('reading'),
  battle('battle'),
  battleDream('battle_dream'),
  relaxed('relaxed'),
  meetup('meetup'),
  outing('outing'),
  trip('trip'),
  celebrate('celebrate'),
  sleep('sleep');

  const N8Pose(this.file);
  final String file;
}

/// Sticker trạng thái hệ thống (mục 7 của bộ hình): mỗi nhân vật một bộ 10 hình.
enum Sticker {
  taskDone('task_done', 'Hoàn thành việc'),
  newEvent('new_event', 'Tạo lịch mới'),
  noData('no_data', 'Không có dữ liệu'),
  processing('processing', 'Đang xử lý'),
  success('success', 'Thành công'),
  retryError('retry_error', 'Lỗi, thử lại'),
  groupConnected('group_connected', 'Kết nối nhóm'),
  offline('offline', 'Không có mạng'),
  takeABreak('take_a_break', 'Nghỉ ngơi nhé'),
  ready('ready', 'Sẵn sàng');

  const Sticker(this.file, this.label);
  final String file;
  final String label;
}

/// Một cảnh trong khung N8 (bản 1200×600, tỉ lệ 2:1, góc đã bo sẵn).
class KitScene {
  const KitScene(this.id, this.name);
  final String id;
  final String name;

  String get asset => Kit.scene(id);
}

class Kit {
  static const _base = 'assets/visual_assets_complete/assets';

  /// Bốn nhân vật của N8 (một avatar duy nhất cho cả app).
  static const species = ['cat', 'dog', 'male', 'female'];
  static const speciesNames = {'cat': 'Mèo', 'dog': 'Cún', 'male': 'Bạn nam', 'female': 'Bạn nữ'};

  /// Bản cũ lưu 'person'; giá trị lạ quay về mèo.
  static String normSpecies(String? s) => s == 'person' ? 'male' : (species.contains(s) ? s! : 'cat');

  static String mascot(String sp, N8Pose pose) => '$_base/mascot/n8/$sp/${sp}_${pose.file}.png';
  static String portrait(String sp) => mascot(sp, N8Pose.portrait);
  static String scene(String id) => '$_base/mascot/scenes/${id}_1200.png';
  static String avatar(String id) => '$_base/avatars/$id.png';
  static String icon(String name) => '$_base/icons/$name.png';
  static String sticker(String sp, Sticker s) => '$_base/stickers/n8/$sp/${sp}_${s.file}.png';

  /// Nền nhà: chỉ là căn phòng phía sau nhân vật trong khung N8 (không đổi hình nền toàn app).
  static const homeScenes = [
    KitScene('desk', 'Góc bàn học'),
    KitScene('office', 'Văn phòng'),
    KitScene('bedroom', 'Phòng trọ'),
    KitScene('library', 'Thư viện'),
    KitScene('park', 'Công viên'),
    KitScene('autumn', 'Mùa thu'),
    KitScene('winter', 'Mùa đông'),
    KitScene('gradient', 'Trừu tượng'),
  ];

  /// Id nền nhà cũ (bản SVG) sang cảnh mới.
  static String normHome(String? id) => switch (id) {
        'ban_hoc' || null || '' => 'desk',
        'van_phong' => 'office',
        'phong_tro' => 'bedroom',
        _ => homeScenes.any((s) => s.id == id) ? id : 'desk',
      };

  static String homeName(String? id) =>
      homeScenes.firstWhere((s) => s.id == normHome(id), orElse: () => homeScenes.first).name;

  /// Mười sáu avatar tròn: ảnh đại diện của bạn và thành viên nhóm.
  static const avatars = [
    'cat',
    'cat_sunglasses',
    'gray_cat',
    'dog',
    'dog_adventure',
    'male',
    'male_cap',
    'female',
    'female_glasses',
    'rabbit',
    'penguin',
    'frog',
    'bear',
    'chick',
    'fox',
    'panda',
  ];

  /// Avatar mặc định theo nhân vật đã chọn.
  static String defaultAvatar(String species) => switch (normSpecies(species)) {
        'dog' => 'dog',
        'male' => 'male',
        'female' => 'female',
        _ => 'cat',
      };

  /// Avatar cố định theo tên (thành viên nhóm): không nhảy giữa các lần mở.
  static String avatarFor(String name) {
    var h = 7;
    for (final c in name.trim().toLowerCase().codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return avatars[h % avatars.length];
  }
}
