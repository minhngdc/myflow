import 'text_normalize.dart';
import 'vn_datetime_parser.dart';

/// Nền khung cảnh cho chuyến đi (N8): núi, biển hoặc phố.
enum PlaceScene { mountain, beach, city }

class Place {
  const Place(this.name, this.scene, this.aliases);
  final String name;
  final PlaceScene scene;

  /// Cách viết khác đã bỏ dấu; mã sân bay viết hoa (SGN, HAN) chỉ khớp khi ảnh cũng viết hoa.
  final List<String> aliases;
}

/// Từ điển địa danh nạp sẵn trên máy (places.json trong tài liệu, mục 7): địa danh → nền. Không gọi API bản đồ.
class Places {
  static const List<Place> all = [
    Place('Đà Lạt', PlaceScene.mountain, ['da lat', 'dalat', 'DLI', 'lien khuong']),
    Place('Sa Pa', PlaceScene.mountain, ['sa pa', 'sapa', 'lao cai']),
    Place('Hà Giang', PlaceScene.mountain, ['ha giang']),
    Place('Mộc Châu', PlaceScene.mountain, ['moc chau']),
    Place('Buôn Ma Thuột', PlaceScene.mountain, ['buon ma thuot', 'BMV']),
    Place('Măng Đen', PlaceScene.mountain, ['mang den']),
    Place('Bảo Lộc', PlaceScene.mountain, ['bao loc']),
    Place('Vũng Tàu', PlaceScene.beach, ['vung tau']),
    Place('Nha Trang', PlaceScene.beach, ['nha trang', 'cam ranh', 'CXR']),
    Place('Phú Quốc', PlaceScene.beach, ['phu quoc', 'PQC']),
    Place('Đà Nẵng', PlaceScene.beach, ['da nang', 'DAD']),
    Place('Quy Nhơn', PlaceScene.beach, ['quy nhon', 'phu cat', 'UIH']),
    Place('Phan Thiết', PlaceScene.beach, ['phan thiet', 'mui ne']),
    Place('Côn Đảo', PlaceScene.beach, ['con dao', 'VCS']),
    Place('Hạ Long', PlaceScene.beach, ['ha long', 'van don', 'VDO']),
    Place('Cần Giờ', PlaceScene.beach, ['can gio']),
    Place('Hà Nội', PlaceScene.city, ['ha noi', 'hanoi', 'HAN', 'noi bai']),
    Place('Huế', PlaceScene.city, ['hue', 'HUI', 'phu bai']),
    Place('Hội An', PlaceScene.city, ['hoi an']),
    Place('Hải Phòng', PlaceScene.city, ['hai phong', 'HPH', 'cat bi']),
    Place('Cần Thơ', PlaceScene.city, ['can tho', 'VCA']),
    Place('TP. Hồ Chí Minh', PlaceScene.city, ['ho chi minh', 'tp hcm', 'tphcm', 'sai gon', 'saigon', 'SGN', 'tan son nhat']),
  ];

  /// Nơi xuất phát quen thuộc: không dùng làm điểm đến khi vé có cả hai đầu.
  static const _origins = {'TP. Hồ Chí Minh'};

  static final Map<String, Place> _byAlias = {
    for (final p in all)
      for (final a in p.aliases) a: p,
  };

  /// Mọi địa danh xuất hiện trong chữ, theo thứ tự xuất hiện.
  static List<Place> findAll(String text) {
    // Bỏ dấu nhưng giữ độ dài để vị trí so được với chữ gốc.
    final t = ' ${VnDateTimeParser.flat(text).replaceAll(RegExp(r'[^a-z0-9]'), ' ')} ';
    final hits = <(int, Place)>[];
    _byAlias.forEach((alias, place) {
      if (alias.toUpperCase() == alias) {
        // Mã sân bay chỉ tính khi viết hoa trong ảnh (SGN, HAN), tránh nhầm chữ "hạn".
        final m = RegExp('(?<![A-Za-z])$alias(?![A-Za-z])').firstMatch(text);
        if (m != null) hits.add((m.start + 1, place));
        return;
      }
      final i = t.indexOf(' $alias ');
      if (i >= 0) hits.add((i + 1, place));
    });
    hits.sort((a, b) => a.$1.compareTo(b.$1));
    final out = <Place>[];
    for (final h in hits) {
      if (!out.contains(h.$2)) out.add(h.$2);
    }
    return out;
  }

  /// Điểm đến của một vé: địa danh cuối cùng khác nơi xuất phát quen thuộc.
  static Place? destination(String text) {
    final found = findAll(text);
    if (found.isEmpty) return null;
    final away = found.where((p) => !_origins.contains(p.name)).toList();
    if (away.isNotEmpty) return away.last;
    return found.length == 1 ? found.first : null;
  }

  static Place? byName(String? name) {
    if (name == null) return null;
    for (final p in all) {
      if (p.name == name) return p;
    }
    return _byAlias[norm(name)];
  }
}
