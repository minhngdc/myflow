// Chuẩn hoá tiếng Việt: chữ thường, bỏ dấu, gộp khoảng trắng. Dùng để so khớp từ khoá.
const Map<String, String> _groups = {
  'a': 'àáạảãâầấậẩẫăằắặẳẵ',
  'e': 'èéẹẻẽêềếệểễ',
  'i': 'ìíịỉĩ',
  'o': 'òóọỏõôồốộổỗơờớợởỡ',
  'u': 'ùúụủũưừứựửữ',
  'y': 'ỳýỵỷỹ',
  'd': 'đ',
};

final Map<String, String> _map = _buildMap();

Map<String, String> _buildMap() {
  final m = <String, String>{};
  _groups.forEach((base, chars) {
    for (final ch in chars.split('')) {
      m[ch] = base;
      m[ch.toUpperCase()] = base.toUpperCase();
    }
  });
  return m;
}

final RegExp _combining = RegExp('[\u0300-\u036f]');
final RegExp _spaces = RegExp(r'\s+');
final RegExp _nonWord = RegExp(r'[^a-z0-9]+');

String stripDiacritics(String s) {
  final sb = StringBuffer();
  for (final ch in s.split('')) {
    sb.write(_map[ch] ?? ch);
  }
  return sb.toString().replaceAll(_combining, '');
}

/// Chữ thường, bỏ dấu, gộp khoảng trắng.
String norm(String s) => stripDiacritics(s.toLowerCase()).replaceAll(_spaces, ' ').trim();

List<String> tokens(String s) => norm(s).split(_nonWord).where((t) => t.isNotEmpty).toList();

double jaccard(Iterable<String> a, Iterable<String> b) {
  final sa = a.toSet();
  final sb = b.toSet();
  if (sa.isEmpty && sb.isEmpty) return 0;
  return sa.intersection(sb).length / sa.union(sb).length;
}

/// Tỷ lệ token của [part] xuất hiện trong [whole] (độ phủ tên môn trong thông báo).
double coverage(Iterable<String> part, Iterable<String> whole) {
  final p = part.toSet();
  if (p.isEmpty) return 0;
  return p.intersection(whole.toSet()).length / p.length;
}

/// Độ giống chuỗi theo bigram (Sørensen–Dice), dùng để gộp mục trùng.
double diceSimilarity(String a, String b) {
  final x = norm(a);
  final y = norm(b);
  if (x.isEmpty || y.isEmpty) return 0;
  if (x == y) return 1;
  final bx = _bigrams(x);
  final by = _bigrams(y);
  if (bx.isEmpty || by.isEmpty) return 0;
  final pool = List<String>.from(by);
  var inter = 0;
  for (final g in bx) {
    final i = pool.indexOf(g);
    if (i >= 0) {
      inter++;
      pool.removeAt(i);
    }
  }
  return 2 * inter / (bx.length + by.length);
}

List<String> _bigrams(String s) {
  final out = <String>[];
  for (var i = 0; i < s.length - 1; i++) {
    out.add(s.substring(i, i + 2));
  }
  return out;
}
