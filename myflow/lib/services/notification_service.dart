import 'dart:typed_data';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../core/time_utils.dart';
import '../data/app_data.dart';
import '../domain/reminder_planner.dart';

/// Nhắc trước giờ và khi có thay đổi (D3).
abstract class NotificationService {
  Future<void> init();

  /// Xin quyền POST_NOTIFICATIONS (Android 13+) và quyền thông báo trên iOS. Trả về true nếu được cấp.
  Future<bool> requestPermission();
  Future<void> schedule(
      {required int id, required String title, required String body, required DateTime at, bool insistent = false});
  Future<void> show({required int id, required String title, required String body});
  Future<void> cancel(int id);
  Future<void> cancelAll();
}

class NoopNotificationService implements NotificationService {
  @override
  Future<void> init() async {}

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<void> schedule(
      {required int id,
      required String title,
      required String body,
      required DateTime at,
      bool insistent = false}) async {}

  @override
  Future<void> show({required int id, required String title, required String body}) async {}

  @override
  Future<void> cancel(int id) async {}

  @override
  Future<void> cancelAll() async {}
}

class LocalNotificationService implements NotificationService {
  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'myflow_reminders',
      'Nhắc lịch',
      channelDescription: 'Nhắc buổi học, giờ thi, ca làm, buổi hẹn, hạn nộp và khi buổi bị đổi',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(),
    macOS: DarwinNotificationDetails(),
  );

  /// Nhắc kiên trì: cờ FLAG_INSISTENT (4) của Android, chuông lặp đến khi bấm "Đã thấy" hoặc mở thông báo.
  static final _insistent = NotificationDetails(
    android: AndroidNotificationDetails(
      'myflow_insistent',
      'Nhắc kiên trì (giờ thi, ca làm)',
      channelDescription: 'Chuông lặp đến khi bạn bấm "Đã thấy". Tắt trong Cài đặt → Nhắc.',
      importance: Importance.max,
      priority: Priority.max,
      category: AndroidNotificationCategory.alarm,
      additionalFlags: Int32List.fromList(<int>[4]),
      actions: const [AndroidNotificationAction('seen', 'Đã thấy', cancelNotification: true)],
    ),
    iOS: const DarwinNotificationDetails(interruptionLevel: InterruptionLevel.timeSensitive),
  );

  @override
  Future<void> init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    await _plugin.initialize(const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
      macOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    ));
    _ready = true;
  }

  @override
  Future<bool> requestPermission() async {
    await init();
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      return await android.requestNotificationsPermission() ?? false;
    }
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) {
      return await ios.requestPermissions(alert: true, badge: true, sound: true) ?? false;
    }
    final mac = _plugin.resolvePlatformSpecificImplementation<MacOSFlutterLocalNotificationsPlugin>();
    return await mac?.requestPermissions(alert: true, badge: true, sound: true) ?? false;
  }

  @override
  Future<void> schedule(
      {required int id,
      required String title,
      required String body,
      required DateTime at,
      bool insistent = false}) async {
    await init();
    // tz.local có thể là UTC, nhưng TZDateTime.from giữ đúng thời điểm tuyệt đối.
    await _plugin.zonedSchedule(
      id,
      title,
      body,
      tz.TZDateTime.from(at, tz.local),
      insistent ? _insistent : _details,
      uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      // Không cần quyền báo thức chính xác; có thể lệch vài phút khi máy ở chế độ tiết kiệm pin.
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  @override
  Future<void> show({required int id, required String title, required String body}) async {
    await init();
    await _plugin.show(id, title, body, _details);
  }

  @override
  Future<void> cancel(int id) async {
    await init();
    await _plugin.cancel(id);
  }

  @override
  Future<void> cancelAll() async {
    await init();
    await _plugin.cancelAll();
  }
}

final notificationServiceProvider = Provider<NotificationService>((ref) => LocalNotificationService());

/// Lên lịch lại toàn bộ nhắc sau mỗi lần dữ liệu đổi.
class ReminderSync {
  ReminderSync(this._svc, {ReminderPlanner? planner}) : _planner = planner;
  final NotificationService _svc;
  final ReminderPlanner? _planner;

  static const _horizonDays = 14;
  static const _maxScheduled = 60; // iOS chỉ giữ 64 thông báo chờ
  static const _notifiedKey = 'notified_room_changes';
  static const _sigKey = 'reminder_sig';

  /// Chữ ký của bộ nhắc đã lên lịch lần trước trong phiên này. Lên lịch chạy trên luồng chính của Android
  /// (plugin lưu lại cả danh sách mỗi lần), nên chỉ làm lại khi danh sách nhắc thật sự đổi.
  static String? _lastSig;

  /// [saveSetting] ghi 'notified_room_changes' để mỗi lần đổi phòng chỉ báo một lần.
  Future<void> sync(AppData data, Future<void> Function(String key, String value) saveSetting, {DateTime? now}) async {
    final t = now ?? DateTime.now();
    final occ = data.occurrences(t, addDays(dateOnly(t), _horizonDays));

    final planner = _planner ?? ReminderPlanner.fromSettings(data.settings);
    final tasks = data.taskOccurrences(t, addDays(dateOnly(t), _horizonDays + 1));
    final all = [...planner.plan(occ, t), ...planner.planTasks(tasks, t), ...planner.briefs(occ, t)]
      ..sort((a, b) => a.at.compareTo(b.at));
    final chosen = all.take(_maxScheduled).toList();
    final sig = chosen
        .map((r) => '${r.at.millisecondsSinceEpoch}|${r.title}|${r.body}|${r.insistent}')
        .join('\n')
        .hashCode
        .toRadixString(36);
    // Nhắc đã lên lịch vẫn còn sau khi mở lại app, nên chữ ký cũng lưu trong Cài đặt để bỏ qua cả lần đầu.
    var id = 1;
    if (sig != (_lastSig ?? data.settings[_sigKey])) {
      await _svc.cancelAll();
      for (final r in chosen) {
        await _svc.schedule(id: id++, title: r.title, body: r.body, at: r.at, insistent: r.insistent);
      }
      _lastSig = sig;
      await saveSetting(_sigKey, sig);
    } else {
      _lastSig = sig;
    }

    // Lần đầu chỉ ghi mốc, không báo, để dữ liệu có sẵn không bắn hàng loạt thông báo.
    final raw = data.settings[_notifiedKey];
    final known = (raw ?? '').split('\n').where((s) => s.isNotEmpty).toSet();
    final fresh = planner.newRoomChanges(occ, known);
    if (raw != null && data.flag('rem_room')) {
      for (final o in fresh) {
        await _svc.show(
          id: 10000 + chosen.length + id++,
          title: 'Đổi phòng: ${o.event.title}',
          body: '${weekdayName(o.start)} ${dm(o.start)} ${hm(o.start)} · phòng mới ${o.location}',
        );
      }
    }
    if (raw == null || fresh.isNotEmpty) {
      final all = {...known, ...fresh.map((o) => ReminderPlanner.roomChangeKey(o)!)};
      await saveSetting(_notifiedKey, all.join('\n'));
    }
  }
}
