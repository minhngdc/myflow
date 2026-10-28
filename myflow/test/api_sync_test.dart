// Lớp API và đồng bộ với máy chủ MyFlow: máy chủ giả trong bộ nhớ theo đúng route của tài liệu API
// (/tasks, /events: GET danh sách, POST, PATCH, DELETE), SQLite thật qua sqflite_common_ffi.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:myflow/state/account.dart';
import 'package:myflow/state/providers.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:myflow/data/db.dart';
import 'package:myflow/data/repo.dart';
import 'package:myflow/domain/models.dart';
import 'package:myflow/domain/tasks.dart';
import 'package:myflow/services/api/api_client.dart';
import 'package:myflow/services/api/auth_api.dart';
import 'package:myflow/services/api/sync_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Máy chủ giả: lưu task/event theo id tăng dần, ghi lại mọi lời gọi để kiểm tra.
class FakeServer {
  final tasks = <int, Map<String, dynamic>>{};
  final events = <int, Map<String, dynamic>>{};
  final calls = <String>[];
  var _id = 100;
  bool rejectKind = false;

  static http.Response res(Object? body, int status) => http.Response.bytes(
      body == null ? const [] : utf8.encode(jsonEncode(body)), status,
      headers: {'content-type': 'application/json; charset=utf-8'});

  MockClient get client => MockClient((req) async {
        final path = req.url.path;
        calls.add('${req.method} $path');
        if (req.headers['Authorization'] != 'Bearer tok') {
          return res({'detail': 'Bearer token required'}, 401);
        }
        final store = path.startsWith('/tasks') ? tasks : events;
        final segs = path.split('/').where((s) => s.isNotEmpty).toList();
        final body = req.body.isEmpty
            ? <String, dynamic>{}
            : jsonDecode(req.body) as Map<String, dynamic>;
        if (segs.length == 1) {
          if (req.method == 'GET') {
            final offset = int.parse(req.url.queryParameters['offset'] ?? '0');
            final limit = int.parse(req.url.queryParameters['limit'] ?? '50');
            return res(store.values.skip(offset).take(limit).toList(), 200);
          }
          if (req.method == 'POST') {
            if (rejectKind && body.containsKey('kind')) {
              return http.Response(
                  jsonEncode({
                    'detail': [
                      {
                        'type': 'value_error',
                        'loc': ['body', 'kind'],
                        'msg': 'bad kind'
                      }
                    ]
                  }),
                  422);
            }
            final id = _id++;
            store[id] = {...body, 'id': id};
            return res(store[id], 201);
          }
        }
        final id = int.parse(segs[1]);
        if (!store.containsKey(id)) return res({'detail': 'Not found'}, 404);
        if (req.method == 'PATCH') {
          store[id] = {...store[id]!, ...body};
          return res(store[id], 200);
        }
        if (req.method == 'DELETE') {
          store.remove(id);
          return res(null, 204);
        }
        return res(store[id], 200);
      });
}

class MemorySessionStore extends SessionStore {
  AuthSession? value;
  @override
  Future<AuthSession?> read() async => value;
  @override
  Future<void> save(AuthSession s) async {
    value = s;
  }

  @override
  Future<void> clear() async {
    value = null;
  }
}

void main() {
  late Repo repo;
  late FakeServer server;
  late SyncService sync;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await databaseFactory.setDatabasesPath(
        (await Directory.systemTemp.createTemp('myflow_sync')).path);
  });

  setUp(() async {
    repo = Repo(await AppDb.open(path: inMemoryDatabasePath));
    await repo.clearAll(keepSettings: false);
    server = FakeServer();
    sync = SyncService(
        ApiClient(
            client: server.client, baseUrl: 'http://x', token: () => 'tok'),
        repo);
  });

  final now = DateTime.now();
  final d = DateTime(now.year, now.month, now.day + 2, 9);

  CalEvent ev(String id, {bool private = false, Repeat repeat = Repeat.none}) =>
      CalEvent(
          id: id,
          kind: EventKind.event,
          title: 'Họp $id',
          start: d,
          end: d.add(const Duration(hours: 1)),
          location: 'P.101',
          isPrivate: private,
          repeat: repeat);

  test('đổi tài khoản phải tắt quyền sao lưu cũ và hỏi lại consent', () async {
    await repo.setSetting('sync_user', '42');
    await repo.setSetting('sync_on', '1');
    await repo.setSetting('sync_asked', '1');
    final container = ProviderContainer(overrides: [
      repoProvider.overrideWith((ref) async => repo),
      httpClientProvider.overrideWithValue(() => MockClient((req) async => FakeServer.res({
            'access_token': 'new-account-token',
            'expires_in': 900,
            'user': {
              'id': 99,
              'email': 'next@example.com',
              'full_name': 'Next'
            }
          }, 200))),
      sessionStoreProvider.overrideWithValue(MemorySessionStore()),
    ]);
    await container
        .read(authProvider.notifier)
        .login('next@example.com', 'test password');
    final settings = await repo.settings();
    expect(settings['sync_on'], '0');
    expect(settings['sync_asked'], '0');
    expect(settings['sync_user'], '99');
    container.dispose();
  });

  test('đăng ký/đăng nhập không tạo vòng phụ thuộc với apiClientProvider', () async {
    final container = ProviderContainer(overrides: [
      repoProvider.overrideWith((ref) async => repo),
      httpClientProvider.overrideWithValue(() => MockClient((req) async => FakeServer.res({
            'access_token': 'token',
            'expires_in': 900,
            'user': {'id': 7, 'email': 'a@example.com', 'full_name': 'A'}
          }, 200))),
      sessionStoreProvider.overrideWithValue(MemorySessionStore()),
    ]);
    // Có phần tử đang theo dõi apiClientProvider như trong app thật (nhóm, đồng bộ).
    container.listen(apiClientProvider, (prev, next) {});
    await container.read(authProvider.notifier).login('a@example.com', 'pw');
    expect(container.read(authProvider).user?.id, 7);
    container.dispose();
  });

  test('lần đầu: gửi lịch và mọi việc; bỏ qua lịch riêng tư', () async {
    await repo.insertEvent(ev('a'));
    await repo.insertEvent(ev('b', private: true));
    await repo.insertEvent(ev('c', repeat: Repeat.weekly));
    await repo.upsertTask(
        TaskItem(id: 't1', title: 'Báo cáo', due: d, createdAt: now));
    await repo.upsertTask(TaskItem(id: 't2', title: 'Mua quà', createdAt: now));
    final r = await sync.sync(await repo.loadAll());
    expect(r.pushed, 4);
    expect(r.skippedPrivate, 1);
    expect(r.skippedUndated, 0);
    expect(
        server.tasks.values
            .firstWhere((t) => t['title'] == 'Mua quà')['due_at'],
        isNull);
    expect(server.events.values.map((e) => e['title']),
        containsAll(['Họp a', 'Họp c']));
    expect(server.events.values.any((e) => e['title'] == 'Họp b'), isFalse,
        reason: 'A13: lịch riêng tư không gửi');
    expect(
        server.events.values.firstWhere((e) => e['title'] == 'Họp c')['rrule'],
        'FREQ=WEEKLY');
    expect(
        server.tasks.values
            .firstWhere((t) => t['title'] == 'Báo cáo')['due_at'],
        SyncService.naive(d));
    expect(server.tasks.values.first['status'], 'pending');
  });

  test(
      'bỏ deadline trên server phải xóa deadline local; task không hạn vẫn pull được',
      () async {
    await repo.upsertTask(
        TaskItem(id: 'dated', title: 'Việc', due: d, createdAt: now));
    await sync.sync(await repo.loadAll());
    server.tasks.values.single['due_at'] = null;
    await sync.sync(await repo.loadAll());
    expect((await repo.loadAll()).tasks.single.due, isNull);
    server.tasks[999] = {
      'id': 999,
      'title': 'Chưa hạn từ máy khác',
      'due_at': null,
      'deadline': SyncService.naive(d),
      'status': 'pending'
    };
    await sync.sync(await repo.loadAll());
    expect(
        (await repo.loadAll())
            .tasks
            .firstWhere((t) => t.title == server.tasks[999]!['title'])
            .due,
        isNull);
    expect((await repo.loadAll()).tasks.map((t) => t.title),
        contains('Chưa hạn từ máy khác'));
  });

  test(
      'không đổi gì thì không gửi lại; sửa trên máy thì PATCH; sửa trên máy chủ thì nhận về',
      () async {
    await repo.insertEvent(ev('a'));
    await repo.upsertTask(
        TaskItem(id: 't1', title: 'Báo cáo', due: d, createdAt: now));
    await sync.sync(await repo.loadAll());
    server.calls.clear();
    final again = await sync.sync(await repo.loadAll());
    expect(again.pushed + again.pulled + again.deleted, 0);
    expect(server.calls.where((c) => !c.startsWith('GET')), isEmpty);

    // Sửa trên máy.
    await repo.insertEvent(ev('a').copyWith(title: 'Họp đổi tên'));
    final r1 = await sync.sync(await repo.loadAll());
    expect(r1.pushed, 1);
    expect(server.events.values.single['title'], 'Họp đổi tên');

    // Sửa trên máy chủ (từ máy khác): đánh dấu xong việc.
    final tid = server.tasks.keys.single;
    server.tasks[tid] = {
      ...server.tasks[tid]!,
      'completed_at': now.toUtc().toIso8601String()
    };
    final r2 = await sync.sync(await repo.loadAll());
    expect(r2.pulled, 1);
    expect((await repo.loadAll()).task('t1')!.done, isTrue);
  });

  test('xoá trên máy thì xoá trên máy chủ; mục mới trên máy chủ thì về máy',
      () async {
    await repo.insertEvent(ev('a'));
    await sync.sync(await repo.loadAll());
    await repo.deleteEvent('a');
    final r = await sync.sync(await repo.loadAll());
    expect(r.deleted, 1);
    expect(server.events, isEmpty);

    server.tasks[999] = {
      'id': 999,
      'title': 'Từ máy khác',
      'due_at': SyncService.naive(d),
      'status': 'pending'
    };
    final r2 = await sync.sync(await repo.loadAll());
    expect(r2.pulled, 1);
    final local = (await repo.loadAll()).tasks.single;
    expect((local.title, local.due), ('Từ máy khác', d));
  });

  test('chặn xoá hàng loạt sau khi máy bị xoá sạch dữ liệu', () async {
    for (var i = 0; i < 8; i++) {
      await repo.insertEvent(ev('e$i'));
    }
    await sync.sync(await repo.loadAll());
    await repo.clearAll();
    final r = await sync.sync(await repo.loadAll());
    expect(server.events.length, 8, reason: 'không xoá gì trên máy chủ');
    expect(r.errors.single, contains('Bỏ qua xoá'));
  });

  test('máy chủ từ chối loại lịch (422) thì gửi lại không kèm loại', () async {
    server.rejectKind = true;
    await repo.insertEvent(ev('a'));
    final r = await sync.sync(await repo.loadAll());
    expect(r.pushed, 1);
    expect(server.events.values.single.containsKey('kind'), isFalse);
  });

  test('hết phiên (401) thì dừng và báo đăng nhập lại', () async {
    final bad = SyncService(
        ApiClient(
            client: server.client, baseUrl: 'http://x', token: () => 'cũ'),
        repo);
    await repo.insertEvent(ev('a'));
    await expectLater(
        bad.sync(await repo.loadAll()),
        throwsA(isA<ApiException>()
            .having((e) => e.unauthorized, 'unauthorized', isTrue)));
  });

  group('ApiClient và AuthApi', () {
    test('đọc lỗi FastAPI: detail chuỗi và danh sách lỗi từng trường', () {
      final e401 =
          ApiClient.errorFrom(401, {'detail': 'Invalid email or password'});
      expect(e401.message, 'Email hoặc mật khẩu chưa đúng.');
      final e422 = ApiClient.errorFrom(422, {
        'detail': [
          {
            'type': 'string_too_short',
            'loc': ['body', 'password'],
            'msg': 'String should have at least 8 characters'
          },
          {
            'type': 'value_error',
            'loc': ['body', 'email'],
            'msg': 'not a valid email'
          },
        ]
      });
      expect(e422.fields['password'], 'Mật khẩu cần ít nhất 8 ký tự.');
      expect(e422.fields['email'], 'Email chưa đúng định dạng.');
      expect(
          ApiClient.errorFrom(409, {'detail': 'Email already registered'})
              .message,
          contains('đã có tài khoản'));
    });

    test('đăng nhập: lưu token, hạn 60 phút, chuẩn hoá email', () async {
      late Map<String, dynamic> sent;
      final c = MockClient((req) async {
        sent = jsonDecode(req.body) as Map<String, dynamic>;
        return http.Response(
            jsonEncode({
              'message': 'Login successful',
              'access_token': 'jwt',
              'token_type': 'bearer',
              'expires_in': 3600,
              'user': {
                'id': 7,
                'email': 'linh@example.com',
                'full_name': 'Nguyễn Văn Linh'
              },
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'});
      });
      final s = await AuthApi(ApiClient(client: c, baseUrl: 'http://x'))
          .login(email: ' Linh@Example.com ', password: 'p');
      expect(sent['email'], 'linh@example.com');
      expect(
          (s.token, s.user.id, s.user.fullName), ('jwt', 7, 'Nguyễn Văn Linh'));
      expect(s.valid, isTrue);
      expect(s.expiresAt.difference(DateTime.now()).inMinutes,
          inInclusiveRange(58, 60));
      expect(
          AuthSession.fromJson(
                  jsonDecode(jsonEncode(s.toJson())) as Map<String, dynamic>)
              .user
              .email,
          'linh@example.com');
    });

    test('RRULE và giờ không múi giờ', () {
      expect(SyncService.naive(DateTime(2026, 10, 24, 19, 5)),
          '2026-10-24T19:05:00');
      expect(SyncService.parseTime('2026-10-24T19:00:00'),
          DateTime(2026, 10, 24, 19));
      expect(SyncService.parseTime('2026-10-24T12:00:00Z'),
          DateTime.utc(2026, 10, 24, 12).toLocal());
      final (rep, until) =
          SyncService.parseRrule('FREQ=WEEKLY;UNTIL=20270103T235959');
      expect((rep, until), (Repeat.weekly, DateTime(2027, 1, 3, 23, 59, 59)));
      expect(SyncService.parseRrule(null).$1, Repeat.none);
      expect(
          ApiClient.listOf({
            'items': [
              {'id': 1}
            ]
          }).single['id'],
          1);
      expect(
          ApiClient.objectOf({
            'message': 'ok',
            'user': {'id': 3}
          }, 'user')['id'],
          3);
    });
  });
}
