import 'dart:convert';
import 'dart:math' as math;

import 'text_normalize.dart';

enum DocType { timetable, exam, deadline, change, shift, event, other }

DocType docTypeFromName(String? name) =>
    DocType.values.firstWhere((type) => type.name == name, orElse: () => DocType.other);

String docTypeLabel(DocType t) {
  switch (t) {
    case DocType.timetable:
      return 'Thời khoá biểu';
    case DocType.exam:
      return 'Lịch thi';
    case DocType.deadline:
      return 'Hạn nộp';
    case DocType.change:
      return 'Đổi lịch';
    case DocType.shift:
      return 'Bảng ca';
    case DocType.event:
      return 'Sự kiện';
    case DocType.other:
      return 'Khác';
  }
}

class Classification {
  const Classification(this.type, this.confidence, this.probabilities);
  final DocType type;
  final double confidence;
  final Map<DocType, double> probabilities;
}

/// Phân loại ảnh bằng từ khoá + softmax, học dần từ lần sửa (mục 17A).
class DocClassifier {
  DocClassifier({Map<DocType, Map<String, double>>? weights}) : w = weights ?? defaultWeights();

  final Map<DocType, Map<String, double>> w;

  static const Map<DocType, List<String>> keywords = {
    DocType.timetable: [
      'thu 2',
      'thu 3',
      'thu 4',
      'thu 5',
      'thu 6',
      'thu 7',
      'chu nhat',
      'tiet',
      'phong',
      'hoc phan',
      'ma lop',
      'thoi khoa bieu'
    ],
    DocType.exam: [
      'lich thi',
      'ca thi',
      'sbd',
      'so bao danh',
      'phong thi',
      'hinh thuc thi',
      'mon thi',
      'ngay thi',
      'gio thi',
      'thi giua ky',
      'thi cuoi ky'
    ],
    DocType.deadline: ['han nop', 'deadline', 'nop bai', '23h59', 'bai tap', 'tieu luan', 'quiz'],
    DocType.change: [
      'nghi hoc',
      'doi phong',
      'doi lich',
      'hoc bu',
      'doi sang',
      'chuyen sang',
      'chuyen tu',
      'doi ngay',
      'doi gio',
      'giu nguyen',
      'cap nhat lai lich',
      'tam hoan',
      'huy buoi',
      'gia han'
    ],
    DocType.shift: ['ca sang', 'ca chieu', 'ca toi', 'lich lam', 'phan ca', 'nhan vien', 'ca lam'],
    DocType.event: ['su kien', 'workshop', 'hoi thao', 'dang ky', 'dia diem'],
  };

  static Map<DocType, Map<String, double>> defaultWeights() {
    final m = <DocType, Map<String, double>>{};
    keywords.forEach((type, kws) {
      final weight = type == DocType.change ? 2.0 : (type == DocType.exam ? 1.5 : 1.0);
      m[type] = {for (final k in kws) k: weight};
    });
    m[DocType.timetable]!['f_grid'] = 0.6;
    m[DocType.deadline]!['f_time'] = 0.3;
    m[DocType.event]!['f_date'] = 0.3;
    return m;
  }

  /// Serialises learned weights for the local `clf_weights` setting.
  String encodeWeights() => jsonEncode({
        for (final entry in w.entries) entry.key.name: entry.value,
      });

  /// Restores learned weights while retaining defaults for missing/corrupt values.
  static Map<DocType, Map<String, double>> decodeWeights(String? raw) {
    final result = defaultWeights();
    if (raw == null || raw.isEmpty) return result;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return result;
      for (final entry in decoded.entries) {
        final type = docTypeFromName(entry.key.toString());
        if (type == DocType.other || entry.value is! Map) continue;
        final learned = <String, double>{};
        for (final weight in (entry.value as Map).entries) {
          final value = weight.value;
          if (value is num) learned[weight.key.toString()] = value.toDouble();
        }
        if (learned.isNotEmpty) result[type] = learned;
      }
    } catch (_) {
      // A malformed setting must never prevent image capture.
    }
    return result;
  }

  Map<String, double> features(String text) {
    final t = norm(text);
    final f = <String, double>{};
    keywords.forEach((_, kws) {
      for (final k in kws) {
        final c = RegExp(RegExp.escape(k)).allMatches(t).length;
        if (c > 0) f[k] = math.min(c, 3).toDouble();
      }
    });
    final times = RegExp(r'\d{1,2}\s*(?:h|:)\s*\d{0,2}').allMatches(t).length;
    final dates = RegExp(r'\d{1,2}/\d{1,2}').allMatches(t).length;
    final weekdays = RegExp(r'thu\s*[2-7]\b|chu nhat').allMatches(t).length;
    if (times > 0) f['f_time'] = math.min(times, 3).toDouble();
    if (dates > 0) f['f_date'] = math.min(dates, 3).toDouble();
    if (weekdays >= 3) f['f_grid'] = math.min(weekdays, 7) / 2.0;
    return f;
  }

  Classification classify(String text) {
    final f = features(text);
    final scores = <DocType, double>{};
    for (final type in DocType.values) {
      if (type == DocType.other) {
        scores[type] = 1.0; // mức nền: cần đủ bằng chứng mới vượt
        continue;
      }
      final wt = w[type] ?? const <String, double>{};
      var s = 0.0;
      f.forEach((k, x) {
        s += (wt[k] ?? 0) * x;
      });
      scores[type] = s;
    }
    final maxS = scores.values.reduce((a, b) => a > b ? a : b);
    final exps = scores.map((k, v) => MapEntry(k, math.exp(v - maxS)));
    final sum = exps.values.fold<double>(0, (a, b) => a + b);
    final probs = exps.map((k, v) => MapEntry(k, v / sum));
    var best = DocType.other;
    var bestP = -1.0;
    probs.forEach((k, p) {
      if (p > bestP) {
        best = k;
        bestP = p;
      }
    });
    return Classification(best, bestP, probs);
  }

  /// Cập nhật trọng số khi người dùng sửa loại ảnh: w_k += eta * (1[k=y] - p_k) * x.
  void learn(String text, DocType truth, {double eta = 0.2}) {
    final f = features(text);
    final p = classify(text).probabilities;
    for (final type in DocType.values) {
      if (type == DocType.other) continue;
      final wt = w.putIfAbsent(type, () => <String, double>{});
      final g = (type == truth ? 1.0 : 0.0) - (p[type] ?? 0);
      f.forEach((k, x) {
        wt[k] = (wt[k] ?? 0) + eta * g * x;
      });
    }
  }
}
