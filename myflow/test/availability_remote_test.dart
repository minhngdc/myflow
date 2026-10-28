import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:myflow/data/app_data.dart';
import 'package:myflow/domain/models.dart';
import 'package:myflow/domain/tasks.dart';
import 'package:myflow/services/api/api_client.dart';
import 'package:myflow/services/api/auth_api.dart';
import 'package:myflow/services/api/availability_api.dart';

void main() {
  test('hẹn online thêm vào lịch giữ kind/group link cho N8 và id ổn định', () {
    final meeting = {
      'id': 'meeting-1',
      'title': 'Hẹn nhóm',
      'start_at': '2026-11-01T10:00:00Z',
      'end_at': '2026-11-01T11:00:00Z'
    };
    final event =
        AvailabilityApi.personalMeeting(meeting, userId: 2, groupId: 3);
    expect(event.kind, EventKind.meeting);
    expect(event.teamId, isNotNull);
    expect(event.isPrivate, isTrue);
    expect(event.id,
        AvailabilityApi.personalMeeting(meeting, userId: 2, groupId: 3).id);
    expect(event.start.toUtc(), DateTime.utc(2026, 11, 1, 10));
  });

  final start = DateTime.utc(2026, 11, 1, 9);
  AppData data() => AppData(
          events: [
            CalEvent(
                id: 'selected',
                kind: EventKind.event,
                title: 'SECRET TITLE',
                notes: 'SECRET NOTE',
                start: start,
                end: start.add(const Duration(minutes: 30))),
            CalEvent(
                id: 'excluded',
                kind: EventKind.event,
                title: 'PRIVATE',
                isPrivate: true,
                start: start.add(const Duration(minutes: 30)),
                end: start.add(const Duration(hours: 1)))
          ],
          exceptions: const [],
          pending: const [],
          teams: const [],
          settings: const {},
          tasks: [
            TaskItem(id: 'task', title: 'Task', due: start, createdAt: start)
          ]);
  test('consent required; selected SQLite event contributes only busy/free',
      () {
    expect(
        () => AvailabilitySnapshot.fromLocal(
            data(), start, start.add(const Duration(hours: 1)),
            consent: false, eventIds: {'selected'}),
        throwsStateError);
    final snapshot = AvailabilitySnapshot.fromLocal(
        data(), start, start.add(const Duration(hours: 1)),
        consent: true, eventIds: {'selected'});
    expect(snapshot.bitmap, 'bf');
    final body = jsonEncode(snapshot.payload(0));
    expect(body, isNot(contains('SECRET')));
    expect(body, isNot(contains('PRIVATE')));
    expect(body, isNot(contains('title')));
    expect(snapshot.start.isUtc, isTrue);
  });
  test(
      'private busy contributes only after explicit scope selection; deadline not busy',
      () {
    final snapshot = AvailabilitySnapshot.fromLocal(
        data(), start, start.add(const Duration(hours: 1)),
        consent: true, eventIds: {'excluded'});
    expect(snapshot.bitmap, 'fb');
    expect(
        AvailabilitySnapshot.fromLocal(
            data(), start, start.add(const Duration(hours: 1)),
            consent: true, eventIds: {}).bitmap,
        'ff');
  });
  test(
      'session roundtrip keeps refresh tokens and expired session cannot refresh again',
      () {
    final session = AuthSession(
        token: 'access',
        expiresAt: DateTime.now(),
        user: const ApiUser(id: 1, email: 'a@example.com', fullName: 'A'),
        refreshToken: 'opaque',
        refreshExpiresAt: DateTime.now().add(const Duration(days: 1)));
    expect(AuthSession.fromJson(session.toJson()).refreshable, isTrue);
    expect(
        session
            .withUser(
                const ApiUser(id: 1, email: 'a@example.com', fullName: 'B'))
            .refreshToken,
        'opaque');
    expect(session.expired().refreshable, isFalse);
  });
  test(
      'API retries 401 once after refresh and public auth never triggers refresh',
      () async {
    String token = 'old';
    int refreshes = 0, calls = 0;
    final api = ApiClient(
        baseUrl: 'http://test',
        token: () => token,
        ensureSession: (force) async {
          if (force) {
            refreshes++;
            token = 'new';
          }
        },
        client: MockClient((req) async {
          calls++;
          return http.Response(
              req.headers['Authorization'] == 'Bearer new'
                  ? '{}'
                  : '{"detail":"expired"}',
              req.headers['Authorization'] == 'Bearer new' ? 200 : 401);
        }));
    await api.get('/users/me');
    expect(refreshes, 1);
    expect(calls, 2);
    await expectLater(
        api.post('/auth/login', {}, auth: false), throwsA(isA<ApiException>()));
    expect(refreshes, 1);
  });
}
