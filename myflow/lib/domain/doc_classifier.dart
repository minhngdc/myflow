import 'dart:convert';
import 'dart:math' as math;

import 'text_normalize.dart';

/// Loại ảnh (mục 9: tám loại ảnh). [event] là thông báo, poster sự kiện; vé và booking, giao hàng,
/// hoá đơn và thông báo cắt điện nước, hẹn khám, thiệp mời là các loại ảnh đời sống (V2).
enum DocType { timetable, exam, deadline, change, shift, event, ticket, delivery, bill, appointment, invite, other }

DocType docTypeFromName(String? name) =>
    DocType.values.firstWhere((type) => type.name == name, orElse: () => DocType.other);

String docTypeLabel(DocType t) => switch (t) {
      DocType.timetable => 'Thời khoá biểu',
      DocType.exam => 'Lịch thi',
      DocType.deadline => 'Hạn nộp',
      DocType.change => 'Đổi lịch',
      DocType.shift => 'Bảng ca',
      DocType.event => 'Sự kiện',
      DocType.ticket => 'Vé, đặt chỗ',
      DocType.delivery => 'Giao hàng',
      DocType.bill => 'Hoá đơn, cắt điện nước',
      DocType.appointment => 'Hẹn khám',
      DocType.invite => 'Thiệp, lời mời',
      DocType.other => 'Khác',
    };

/// Loại ảnh đời sống: một sự kiện chính kèm vài mốc hạn phụ.
bool isLifeDoc(DocType t) => const {
      DocType.event,
      DocType.ticket,
      DocType.delivery,
      DocType.bill,
      DocType.appointment,
      DocType.invite,
      DocType.other,
    }.contains(t);

class Classification {
  const Classification(this.type, this.confidence, this.probabilities);
  final DocType type;
  final double confidence;
  final Map<DocType, double> probabilities;
}

/// Phân loại ảnh bằng từ khoá + softmax, học dần từ lần sửa (mục 10A):
/// p(k|x) = exp(w_k·x) / Σ_j exp(w_j·x); w_k ← w_k + η(1[k=y] − p(k|x))·x.
class DocClassifier {
  DocClassifier({Map<DocType, Map<String, double>>? weights}) : w = weights ?? defaultWeights();

  final Map<DocType, Map<String, double>> w;

  /// Từ khoá đã bỏ dấu và trọng số khởi đầu (giả định, chỉnh trên bộ ảnh mẫu).
  static const Map<DocType, Map<String, double>> keywords = {
    DocType.timetable: {
      'thu 2': 0.6, 'thu 3': 0.6, 'thu 4': 0.6, 'thu 5': 0.6, 'thu 6': 0.6, 'thu 7': 0.6, 'chu nhat': 0.6,
      'tiet': 1.0, 'phong': 0.3, 'hoc phan': 1.0, 'ma lop': 1.0, 'thoi khoa bieu': 2.5, 'tuan hoc': 1.2,
      'lich hoc': 1.0, 'hoc tu tuan': 1.2, 'gio hoc cac tiet': 1.5, 'bang gio tiet': 1.5,
    },
    DocType.exam: {
      'lich thi': 1.5, 'ca thi': 1.5, 'sbd': 1.5, 'so bao danh': 1.5, 'phong thi': 1.5, 'hinh thuc thi': 1.5,
      'mon thi': 1.5, 'ngay thi': 1.5, 'gio thi': 1.5, 'thi giua ky': 1.5, 'thi cuoi ky': 1.5,
    },
    DocType.deadline: {
      'han nop': 1.5, 'deadline': 1.5, 'nop bai': 1.2, '23h59': 1.0, 'bai tap': 1.0, 'tieu luan': 1.0, 'quiz': 1.0,
      'han chot': 1.5, 'nop truoc': 1.5, 'chua nop': 1.2, 'lms': 0.6, 'bai thuc hanh': 1.0, 'nop': 0.6,
      'moc nop': 1.2, 'bao cao': 0.5, 'slide': 0.5,
    },
    DocType.change: {
      'nghi hoc': 2.0, 'doi phong': 2.0, 'doi lich': 1.0, 'hoc bu': 2.0, 'doi sang': 2.0, 'chuyen sang': 2.0,
      'chuyen tu': 2.0, 'doi ngay': 2.0, 'doi gio': 2.0, 'giu nguyen': 2.0, 'cap nhat lai lich': 2.0,
      'tam hoan': 2.0, 'huy buoi': 2.0, 'gia han': 2.0, 'nghi': 1.0, 'dinh chinh': 2.0,
    },
    DocType.shift: {
      'ca sang': 1.0, 'ca chieu': 1.0, 'ca toi': 1.0, 'lich lam': 1.2, 'phan ca': 1.5, 'nhan vien': 1.0,
      'ca lam': 1.2, 'ma ca': 1.5, 'lich truc': 1.5, 'nguoi truc': 1.5, 'ca truc': 1.5, 'off': 0.8,
      'bang ca': 1.5, 'lich ca': 1.5,
    },
    DocType.event: {
      'su kien': 1.0, 'workshop': 1.5, 'hoi thao': 1.5, 'dang ky': 1.0, 'dia diem': 0.8, 'cuoc thi': 1.5,
      'vong so loai': 1.5, 'hoi truong': 1.0, 'chuong trinh': 0.8, 'toa dam': 1.5, 'talkshow': 1.5,
      'dang ky tham gia': 1.0, 'doi tuong': 0.8,
    },
    DocType.ticket: {
      've': 1.0, 'ma ve': 1.5, 'suat chieu': 1.5, 'rap': 0.8, 'ghe': 1.0, 'so ghe': 1.0, 'ma dat cho': 1.5,
      'gio khoi hanh': 1.5, 'chuyen bay': 1.5, 'len may bay': 1.5, 'cua mo': 1.2, 've dien tu': 1.5,
      'dat ve': 1.5, 'diem don': 1.2, 'du kien den': 1.2, 'hanh khach': 1.2, 'nhan phong': 1.5, 'tra phong': 1.5,
      'dat phong': 1.5, 'khach san': 1.2, 'phong chieu': 1.5, 'concert': 1.2, 'phim': 1.0, 'xe khach': 1.5,
      'ma dat phong': 1.5,
    },
    DocType.delivery: {
      'giao hang': 1.5, 'du kien giao': 1.5, 'don hang': 1.2, 'ma van don': 1.5, 'shipper': 1.5,
      'van chuyen': 1.0, 'buu kien': 1.5, 'tu nhan hang': 1.5, 'khung gio': 0.8, 'dang giao': 1.2,
      'don vi van chuyen': 1.0, 'giao lai': 1.2, 'nhan hang': 1.0,
    },
    DocType.bill: {
      'hoa don': 1.5, 'thanh toan': 1.0, 'han thanh toan': 1.5, 'tien dien': 1.5, 'tien nuoc': 1.5,
      'ky cuoc': 1.5, 'ma khach hang': 1.2, 'ngung cap dien': 1.5, 'ngung cung cap dien': 1.5, 'cat dien': 1.5,
      'mat dien': 1.5, 'cup nuoc': 1.5, 'dien luc': 1.2, 'cap nuoc': 1.2, 'bao tri luoi dien': 1.5, 'khu vuc': 0.6,
    },
    DocType.appointment: {
      'lich hen': 1.5, 'kham': 1.0, 'phong kham': 1.5, 'nha khoa': 1.5, 'tai kham': 1.5, 'kham benh': 1.2,
      'ngay kham': 1.5, 'gio hen': 1.5, 'benh vien': 1.2, 'phieu hen': 1.5, 'nhac lich kham': 1.5,
      'so kham': 1.2, 'bac si': 1.0, 'ngay hen': 1.2,
    },
    DocType.invite: {
      'tran trong kinh moi': 2.0, 'kinh moi': 1.5, 'thiep': 1.2, 'giay moi': 2.0, 'tiec cuoi': 1.5,
      'thanh hon': 1.5, 'sinh nhat': 1.5, 'don khach': 1.2, 'tham du': 1.0, 'hien dien': 1.2, 'tiec': 0.8,
    },
  };

  static Map<DocType, Map<String, double>> defaultWeights() {
    final m = <DocType, Map<String, double>>{};
    keywords.forEach((type, kws) => m[type] = Map<String, double>.from(kws));
    m[DocType.timetable]!['f_grid'] = 0.6;
    m[DocType.deadline]!['f_time'] = 0.3;
    m[DocType.event]!['f_date'] = 0.3;
    return m;
  }

  static final Map<String, RegExp> _patterns = {
    for (final kws in keywords.values)
      for (final k in kws.keys) k: RegExp('(?<![a-z0-9])${RegExp.escape(k)}(?![a-z0-9])'),
  };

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
        final learned = Map<String, double>.from(result[type]!);
        for (final weight in (entry.value as Map).entries) {
          final value = weight.value;
          if (value is num) learned[weight.key.toString()] = value.toDouble();
        }
        result[type] = learned;
      }
    } catch (_) {
      // A malformed setting must never prevent image capture.
    }
    return result;
  }

  Map<String, double> features(String text) {
    final t = norm(text);
    final f = <String, double>{};
    _patterns.forEach((k, re) {
      final c = re.allMatches(t).length;
      if (c > 0) f[k] = math.min(c, 3).toDouble();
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
