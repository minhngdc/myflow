import 'package:device_calendar/device_calendar.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../domain/models.dart';

/// Đọc khung bận (A7) và ghi sự kiện (F2) với lịch có sẵn trên điện thoại.
/// Chỉ lấy giờ bắt đầu, kết thúc; không lưu tiêu đề hay nội dung sự kiện.
class DeviceCalendarService {
  final DeviceCalendarPlugin _plugin = DeviceCalendarPlugin();
  static bool _tzReady = false;

  Future<bool> ensurePermission() async {
    var r = await _plugin.hasPermissions();
    if (r.isSuccess && (r.data ?? false)) return true;
    r = await _plugin.requestPermissions();
    return r.isSuccess && (r.data ?? false);
  }

  Future<List<Calendar>> calendars() async {
    final r = await _plugin.retrieveCalendars();
    return r.data?.toList() ?? <Calendar>[];
  }

  Future<List<TimeRange>> busy(List<String> calendarIds, DateTime from, DateTime to) async {
    final out = <TimeRange>[];
    for (final id in calendarIds) {
      final r = await _plugin.retrieveEvents(id, RetrieveEventsParams(startDate: from, endDate: to));
      for (final e in r.data ?? <Event>[]) {
        final s = e.start;
        final en = e.end;
        if (s == null || en == null) continue;
        out.add(TimeRange(
          DateTime.fromMillisecondsSinceEpoch(s.millisecondsSinceEpoch),
          DateTime.fromMillisecondsSinceEpoch(en.millisecondsSinceEpoch),
        ));
      }
    }
    return out;
  }

  Future<bool> addEvent(String calendarId, String title, DateTime start, DateTime end, {String? location}) async {
    if (!_tzReady) {
      tzdata.initializeTimeZones();
      _tzReady = true;
    }
    // TODO(TV4): lấy múi giờ của máy thay vì cố định.
    final loc = tz.getLocation('Asia/Ho_Chi_Minh');
    final event = Event(
      calendarId,
      title: title,
      start: tz.TZDateTime.from(start, loc),
      end: tz.TZDateTime.from(end, loc),
      location: location,
    );
    final r = await _plugin.createOrUpdateEvent(event);
    return r?.isSuccess ?? false;
  }

  /// Ghi vào lịch đầu tiên cho phép ghi. TV4 thay bằng hộp chọn lịch.
  Future<bool> addToFirstWritable(String title, DateTime start, DateTime end, {String? location}) async {
    if (!await ensurePermission()) return false;
    final cals = await calendars();
    for (final c in cals) {
      final id = c.id;
      if (id != null && c.isReadOnly != true) {
        return addEvent(id, title, start, end, location: location);
      }
    }
    return false;
  }
}
