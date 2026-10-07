import 'models.dart';

/// Mở rộng sự kiện (kể cả lặp tuần) thành các lần diễn ra trong [from, to), có áp ngoại lệ.
List<Occurrence> expandOccurrences(
  List<CalEvent> events,
  List<EventException> exceptions,
  DateTime from,
  DateTime to,
) {
  final byEvent = <String, List<EventException>>{};
  for (final x in exceptions) {
    byEvent.putIfAbsent(x.eventId, () => <EventException>[]).add(x);
  }
  final out = <Occurrence>[];
  for (final e in events) {
    final xs = byEvent[e.id] ?? const <EventException>[];
    final dur = e.end.difference(e.start);
    if (!e.weekly) {
      if (e.start.isBefore(to) && e.end.isAfter(from)) {
        out.add(Occurrence(e, e.start, e.end, e.location));
      }
    } else {
      var s = e.start;
      if (s.isBefore(from)) {
        final weeks = from.difference(s).inDays ~/ 7;
        s = _addDays(s, weeks * 7);
      }
      while (s.isBefore(to)) {
        final until = e.until;
        if (until != null && s.isAfter(until)) break;
        final x = _find(xs, s);
        if (x == null) {
          final end = s.add(dur);
          if (end.isAfter(from)) out.add(Occurrence(e, s, end, e.location));
        } else if (x.action == 'move') {
          final ns = x.newStart ?? s;
          final ne = x.newEnd ?? ns.add(dur);
          if (ns.isBefore(to) && ne.isAfter(from)) {
            out.add(Occurrence(e, ns, ne, x.newLocation ?? e.location, changed: true));
          }
        }
        // action == 'cancel' → bỏ buổi này
        s = _addDays(s, 7);
      }
    }
    for (final x in xs) {
      if (x.action != 'extra') continue;
      final ns = x.newStart;
      if (ns == null) continue;
      final ne = x.newEnd ?? ns.add(dur);
      if (ns.isBefore(to) && ne.isAfter(from)) {
        out.add(Occurrence(e, ns, ne, x.newLocation ?? e.location, changed: true, extra: true));
      }
    }
  }
  out.sort((a, b) => a.start.compareTo(b.start));
  return out;
}

EventException? _find(List<EventException> xs, DateTime day) {
  for (final x in xs) {
    if (x.action == 'extra') continue;
    final d = x.originalDate;
    if (d.year == day.year && d.month == day.month && d.day == day.day) return x;
  }
  return null;
}

DateTime _addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n, d.hour, d.minute);
