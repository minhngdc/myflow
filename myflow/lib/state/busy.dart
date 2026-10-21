import '../data/app_data.dart';
import '../domain/models.dart';
import '../services/device_calendar_service.dart';

/// Giờ bận của chính mình: lịch trong app + khung bận từ lịch điện thoại đã chọn (V5). Không rời máy.
Future<List<TimeRange>> myBusy(AppData data, DateTime from, DateTime to) async {
  final busy = data.busyOccurrences(from, to).map((o) => o.range).toList();
  final ids = data.deviceCalendarIds;
  if (ids.isNotEmpty) {
    try {
      busy.addAll(await DeviceCalendarService().busy(ids, from, to));
    } catch (_) {
      // Không đọc được lịch điện thoại thì vẫn dùng lịch trong app.
    }
  }
  return busy;
}
