import '../../data/app_data.dart';
import '../../domain/models.dart';
import 'api_client.dart';

/// Chỉ mã hóa busy/free từ scope đã chọn; không nhận title, note, nguồn hay vị trí.
class AvailabilitySnapshot {
  const AvailabilitySnapshot(
      this.start, this.end, this.resolution, this.bitmap);
  final DateTime start, end;
  final int resolution;
  final String bitmap;
  static AvailabilitySnapshot fromLocal(
      AppData data, DateTime start, DateTime end,
      {required bool consent,
      required Set<String> eventIds,
      int resolution = 30}) {
    if (!consent) {
      throw StateError('Cần đồng ý trước khi tính dữ liệu chia sẻ.');
    }
    final seconds = end.difference(start).inSeconds;
    if (![15, 30, 60].contains(resolution) ||
        seconds <= 0 ||
        seconds > 14 * 86400 ||
        seconds % (resolution * 60) != 0 ||
        start.millisecondsSinceEpoch % (resolution * 60000) != 0) {
      throw ArgumentError('Khung giờ không hợp lệ.');
    }
    // Dùng recurrence + exceptions đang có; task deadline không chiếm giờ bận.
    final scoped = AppData(
        events: data.events.where((e) => eventIds.contains(e.id)).toList(),
        exceptions: data.exceptions,
        pending: const [],
        teams: const [],
        settings: data.settings);
    final busy = scoped
        .busyOccurrences(start.toLocal(), end.toLocal())
        .map((o) => o.range)
        .toList();
    final out = StringBuffer();
    for (var s = start;
        s.isBefore(end);
        s = s.add(Duration(minutes: resolution))) {
      final cell = TimeRange(s, s.add(Duration(minutes: resolution)));
      out.write(busy.any((b) => b.overlaps(cell)) ? 'b' : 'f');
    }
    return AvailabilitySnapshot(
        start.toUtc(), end.toUtc(), resolution, out.toString());
  }

  Map<String, Object?> payload(int version) => {
        'expected_version': version,
        'consent': true,
        'schema_version': 1,
        'window_start': start.toIso8601String(),
        'window_end': end.toIso8601String(),
        'resolution_min': resolution,
        'bitmap': bitmap,
        'captured_at': DateTime.now().toUtc().toIso8601String()
      };
}

class AvailabilityApi {
  /// Hẹn nhóm phải giữ đúng kind/link để N8 nhận ra “Hẹn hội”.
  static CalEvent personalMeeting(Map<String, dynamic> meeting,
          {required int userId, required int groupId}) =>
      CalEvent(
        id: 'remote-meeting-$userId-${meeting['id']}',
        kind: EventKind.meeting,
        teamId: 'remote-group-$userId-$groupId',
        title: '${meeting['title']}',
        start: DateTime.parse('${meeting['start_at']}').toLocal(),
        end: DateTime.parse('${meeting['end_at']}').toLocal(),
        isPrivate: true,
      );

  AvailabilityApi(this.client, this.groupId);
  final ApiClient client;
  final int groupId;
  String get path => '/groups/$groupId';
  Future<Map<String, dynamic>> mine() async => Map<String, dynamic>.from(
      await client.get('$path/availability/me') as Map);
  Future<void> publish(AvailabilitySnapshot snapshot, int version) =>
      client.put('$path/availability/me', snapshot.payload(version));
  Future<void> revoke(int version) => client.put(
      '$path/availability/me', {'expected_version': version, 'consent': false});
  Future<Map<String, dynamic>> suggestions(
          DateTime start, DateTime end) async =>
      Map<String, dynamic>.from(
          await client.post('$path/availability/suggestions', {
        'window_start': start.toUtc().toIso8601String(),
        'window_end': end.toUtc().toIso8601String(),
        'resolution_min': 30,
        'duration_min': 60
      }) as Map);
  Future<List<Map<String, dynamic>>> meetings() =>
      client.getAll('$path/meetings');
  Future<void> confirm(
          Map<String, dynamic> slot, String revision, String title) =>
      client.post('$path/meetings', {
        'title': title,
        'start_at': slot['start_at'],
        'end_at': slot['end_at'],
        'timezone': 'Asia/Ho_Chi_Minh',
        'availability_revision': revision
      });
  Future<void> respond(String id, bool yes) => client.put(
      '$path/meetings/$id/response',
      {'response': yes ? 'accepted' : 'declined'});
}
