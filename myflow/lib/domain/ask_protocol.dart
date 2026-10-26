import 'dart:convert';

import 'models.dart';

/// Lời hỏi: hẹn giờ (meet) hoặc nhờ đổi ca (swap). Loại hỏi nhanh (quick) đã bỏ khỏi app, chỉ còn đọc được mã cũ.
class AskInvite {
  const AskInvite({
    required this.id,
    required this.title,
    this.kind = 'meet',
    required this.slots,
    this.options = const [],
    this.anonymous = false,
    required this.expires,
  });

  final String id;
  final String title;
  final String kind;
  final List<TimeRange> slots; // tối đa 5 (giới hạn mức lộ thông tin, mục 17L)
  final List<String> options; // lựa chọn kèo, tối đa 3
  final bool anonymous;
  final DateTime expires;
}

class AskReply {
  const AskReply({required this.askId, required this.name, required this.slotYes, this.optionYes = const []});
  final String askId;
  final String name;
  final List<bool> slotYes;
  final List<bool> optionYes;
}

/// Mã xin dời (C8): chỉ nói "buổi này cần dời", không kèm lý do.
class RescheduleRequest {
  const RescheduleRequest({required this.title, required this.start, required this.name});
  final String title;
  final DateTime start;
  final String name;
}

class Tally {
  const Tally(this.slotCounts, this.slotNames, this.optionCounts, this.best, this.total);
  final List<int> slotCounts;
  final List<List<String>> slotNames;
  final List<int> optionCounts;
  final int best; // -1 nếu chưa có ai trả lời
  final int total;
}

/// Mã hoá lời hỏi và câu trả lời để gửi qua QR hoặc Zalo, không cần server.
class AskProtocol {
  static const String invitePrefix = 'MFA1.';
  static const String replyPrefix = 'MFR1.';
  static const String reschedulePrefix = 'MFD1.';
  static const int maxSlots = 5;
  static const int maxOptions = 3;

  static String encodeInvite(AskInvite a) {
    final m = {
      'i': a.id,
      't': a.title,
      'k': a.kind,
      'a': a.anonymous ? 1 : 0,
      'e': a.expires.millisecondsSinceEpoch ~/ 60000,
      's': a.slots.take(maxSlots).map((r) => [r.start.millisecondsSinceEpoch ~/ 60000, r.duration.inMinutes]).toList(),
      'o': a.options.take(maxOptions).toList(),
    };
    return invitePrefix + _b64(jsonEncode(m));
  }

  static AskInvite? decodeInvite(String code) {
    final j = _decode(code, invitePrefix);
    if (j == null) return null;
    try {
      final slots = (j['s'] as List).map((e) {
        final p = e as List;
        final start = DateTime.fromMillisecondsSinceEpoch((p[0] as int) * 60000);
        return TimeRange(start, start.add(Duration(minutes: p[1] as int)));
      }).toList();
      return AskInvite(
        id: j['i'] as String,
        title: j['t'] as String,
        kind: j['k'] as String? ?? 'meet',
        slots: slots,
        options: ((j['o'] as List?) ?? const []).map((e) => e.toString()).toList(),
        anonymous: j['a'] == 1,
        expires: DateTime.fromMillisecondsSinceEpoch((j['e'] as int) * 60000),
      );
    } catch (_) {
      return null;
    }
  }

  static String encodeReply(AskReply r) {
    final m = {
      'a': r.askId,
      'n': r.name,
      'b': _bitsToInt(r.slotYes),
      'ns': r.slotYes.length,
      'o': _bitsToInt(r.optionYes),
      'no': r.optionYes.length,
    };
    return replyPrefix + _b64(jsonEncode(m));
  }

  static AskReply? decodeReply(String code) {
    final j = _decode(code, replyPrefix);
    if (j == null) return null;
    try {
      return AskReply(
        askId: j['a'] as String,
        name: j['n'] as String,
        slotYes: _intToBits(j['b'] as int, j['ns'] as int),
        optionYes: _intToBits(j['o'] as int? ?? 0, j['no'] as int? ?? 0),
      );
    } catch (_) {
      return null;
    }
  }

  static String encodeReschedule(RescheduleRequest r) =>
      reschedulePrefix + _b64(jsonEncode({'t': r.title, 's': r.start.millisecondsSinceEpoch ~/ 60000, 'n': r.name}));

  static RescheduleRequest? decodeReschedule(String code) {
    final j = _decode(code, reschedulePrefix);
    if (j == null) return null;
    try {
      return RescheduleRequest(
        title: j['t'] as String,
        start: DateTime.fromMillisecondsSinceEpoch((j['s'] as int) * 60000),
        name: j['n'] as String,
      );
    } catch (_) {
      return null;
    }
  }

  /// Tìm mọi mã có [prefix] trong một đoạn chữ dán vào (nhiều tin Zalo cùng lúc, C6).
  static List<String> extractCodes(String text, String prefix) {
    final re = RegExp('${RegExp.escape(prefix)}[A-Za-z0-9_-]+');
    return re.allMatches(text).map((m) => m.group(0)!).toSet().toList();
  }

  /// Máy của thành viên tự đề xuất: khung nào không chạm giờ bận thì "được".
  static List<bool> autoAnswer(AskInvite a, List<TimeRange> myBusy) =>
      a.slots.map((s) => !myBusy.any((b) => b.overlaps(s))).toList();

  static Tally tally(AskInvite a, List<AskReply> replies) {
    final counts = List<int>.filled(a.slots.length, 0);
    final names = List<List<String>>.generate(a.slots.length, (_) => <String>[]);
    final opt = List<int>.filled(a.options.length, 0);
    for (final r in replies) {
      for (var i = 0; i < a.slots.length && i < r.slotYes.length; i++) {
        if (r.slotYes[i]) {
          counts[i]++;
          if (!a.anonymous) names[i].add(r.name);
        }
      }
      for (var i = 0; i < a.options.length && i < r.optionYes.length; i++) {
        if (r.optionYes[i]) opt[i]++;
      }
    }
    var best = -1;
    for (var i = 0; i < counts.length; i++) {
      if (counts[i] == 0) continue;
      if (best < 0 ||
          counts[i] > counts[best] ||
          (counts[i] == counts[best] && a.slots[i].start.isBefore(a.slots[best].start))) {
        best = i;
      }
    }
    return Tally(counts, names, opt, best, replies.length);
  }

  static String _b64(String s) => base64Url.encode(utf8.encode(s)).replaceAll('=', '');

  static Map<String, dynamic>? _decode(String code, String prefix) {
    final idx = code.indexOf(prefix);
    if (idx < 0) return null;
    var body = code.substring(idx + prefix.length).trim().split(RegExp(r'\s')).first;
    while (body.length % 4 != 0) {
      body += '=';
    }
    try {
      return jsonDecode(utf8.decode(base64Url.decode(body))) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  static int _bitsToInt(List<bool> bits) {
    var v = 0;
    for (var i = 0; i < bits.length; i++) {
      if (bits[i]) v |= (1 << i);
    }
    return v;
  }

  static List<bool> _intToBits(int v, int n) => List<bool>.generate(n, (i) => ((v >> i) & 1) == 1);
}
