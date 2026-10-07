/// Nhắc nhở (B3). TV3 cài bằng flutter_local_notifications rồi thay [NoopNotificationService].
abstract class NotificationService {
  Future<void> init();
  Future<void> schedule({required int id, required String title, required String body, required DateTime at});
  Future<void> cancel(int id);
}

class NoopNotificationService implements NotificationService {
  @override
  Future<void> init() async {}

  @override
  Future<void> schedule({required int id, required String title, required String body, required DateTime at}) async {}

  @override
  Future<void> cancel(int id) async {}
}
