import 'package:flutter_test/flutter_test.dart';
import 'package:myflow/domain/doc_classifier.dart';

void main() {
  test('nhận ra thời khoá biểu', () {
    final c = DocClassifier().classify('Thứ 2 Thứ 3 Thứ 4 Thứ 5 Kinh tế lượng Tiết 1-3 Phòng B1-305');
    expect(c.type, DocType.timetable);
  });

  test('nhận ra thông báo đổi lịch', () {
    final c = DocClassifier().classify('Lớp Kinh tế lượng thứ 2 tuần sau nghỉ học');
    expect(c.type, DocType.change);
  });

  test('nhận ra hạn nộp', () {
    final c = DocClassifier().classify('Hạn nộp tiểu luận 23h59 ngày 12/10');
    expect(c.type, DocType.deadline);
  });

  test('học từ lần sửa của người dùng', () {
    final clf = DocClassifier();
    const text = 'Workshop kỹ năng phỏng vấn, đăng ký trước thứ 6';
    final before = clf.classify(text).probabilities[DocType.event]!;
    clf.learn(text, DocType.event);
    final after = clf.classify(text).probabilities[DocType.event]!;
    expect(after, greaterThan(before));
  });

  test('lưu và nạp lại trọng số đã học', () {
    final first = DocClassifier();
    first.learn('Workshop kỹ năng, đăng ký tham gia', DocType.event);
    final restored = DocClassifier(weights: DocClassifier.decodeWeights(first.encodeWeights()));
    expect(restored.classify('Workshop kỹ năng, đăng ký tham gia').type, DocType.event);
  });
}
