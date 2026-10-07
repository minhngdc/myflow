import 'dart:math';

final Random _rnd = Random();

/// Id ngắn, đủ duy nhất cho dữ liệu trên một máy.
String newId() {
  final t = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  final r = _rnd.nextInt(1 << 30).toRadixString(36);
  return '$t$r';
}
