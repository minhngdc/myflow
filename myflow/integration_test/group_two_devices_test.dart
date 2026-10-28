import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:myflow/core/theme.dart';
import 'package:myflow/data/db.dart';
import 'package:myflow/data/repo.dart';
import 'package:myflow/domain/models.dart';
import 'package:myflow/domain/tasks.dart';
import 'package:myflow/features/groups/group_online_v15_screen.dart';
import 'package:myflow/services/api/api_client.dart';
import 'package:myflow/services/api/auth_api.dart';
import 'package:myflow/services/api/availability_api.dart';
import 'package:myflow/services/api/groups_api.dart';
import 'package:myflow/services/api/sync_service.dart';
import 'package:myflow/state/account.dart';
import 'package:myflow/state/providers.dart';

class DeviceAuth extends AuthController {
  DeviceAuth(this.session);
  final AuthSession session;
  @override
  AuthState build() => AuthState(AuthStatus.signedIn, session: session);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const role = String.fromEnvironment('QA_ROLE');
  const base = String.fromEnvironment('API_BASE_URL');
  testWidgets('two devices: $role real REST + SQLite + group screen',
      (tester) async {
    if (!['A', 'B'].contains(role) ||
        !base.startsWith('http://127.0.0.1:18080')) {
      throw StateError('QA requires explicit role and loopback test URL');
    }
    final public = ApiClient(baseUrl: base);
    Map<String, dynamic>? ready;
    for (var attempt = 0; attempt < 30; attempt++) {
      try {
        ready = Map<String, dynamic>.from(
            await public.get('/__qa/bootstrap/$role', auth: false) as Map);
        break;
      } on ApiException catch (e) {
        if (!e.offline) rethrow;
        await Future<void>.delayed(const Duration(seconds: 2));
      }
    }
    if (ready == null) {
      throw StateError('QA USB bridge did not become available');
    }
    final bootstrap = ready;
    final auth = AuthApi(public);
    var session = await auth.login(
        email: bootstrap['email'] as String,
        password: bootstrap['password'] as String);
    final store = SessionStore();
    await store.save(session);
    expect((await store.read())?.user.id, session.user.id);
    final client = ApiClient(baseUrl: base, token: () => session.token);
    final groups = GroupsApi(client);
    final group = RemoteGroup.fromJson(
        Map<String, dynamic>.from(bootstrap['group'] as Map));
    final gid = group.id;
    final api = AvailabilityApi(client, gid);
    final appDb = await AppDb.open(
        path: 'qa_${role}_${DateTime.now().microsecondsSinceEpoch}.db');
    final repo = Repo(appDb);
    final start = DateTime.now().toUtc().add(const Duration(days: 1));
    final from = DateTime.utc(start.year, start.month, start.day);
    final to = from.add(const Duration(hours: 4));
    final eventStart = from.add(Duration(minutes: role == 'A' ? 0 : 30));
    final event = CalEvent(
        id: 'qa-local-$role',
        kind: EventKind.event,
        title: 'Private QA $role',
        notes: 'DO NOT SHARE NOTES',
        start: eventStart,
        end: eventStart.add(const Duration(minutes: 30)),
        isPrivate: true);
    await repo.insertEvent(event);
    await repo.upsertTask(TaskItem(
        id: 'undated-$role',
        title: 'Undated task $role',
        createdAt: DateTime.now()));
    await SyncService(client, repo).sync(await repo.loadAll());
    final tasks = await client.getAll('/tasks');
    expect(
        tasks.any(
            (t) => t['title'] == 'Undated task $role' && t['due_at'] == null),
        isTrue);
    Future<void> stage(String name, [String value = 'done']) async {
      await client.post('/__qa/stages/$name', {'value': value});
    }

    Future<Map<String, dynamic>> waitFor(String name) async {
      final deadline = DateTime.now().add(const Duration(minutes: 30));
      while (DateTime.now().isBefore(deadline)) {
        try {
          final states = Map<String, dynamic>.from(
              await client.get('/__qa/stages') as Map);
          if (states.containsKey(name)) return states;
        } on ApiException catch (e) {
          if (!e.offline) rethrow;
          // USB reverse can briefly reset while another device is installed.
          // Retry only this read-only coordination poll, never refresh or writes.
        }
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      throw StateError('Timed out waiting for stage $name');
    }

    Future<void> publish() async {
      final snapshot = AvailabilitySnapshot.fromLocal(
          await repo.loadAll(), from, to,
          consent: true, eventIds: {event.id});
      final mine = await api.mine();
      await api.publish(snapshot, (mine['version'] as num?)?.toInt() ?? 0);
    }

    if (role == 'B') {
      var active = false;
      try {
        await groups.members(gid);
        active = true;
      } on ApiException catch (e) {
        if (e.status != 404) rethrow;
      }
      if (!active) {
        await groups.join(bootstrap['group']['invite_code'] as String);
        await expectLater(
            groups.members(gid),
            throwsA(
                isA<ApiException>().having((e) => e.status, 'status', 404)));
        await stage('B_joined');
      }
      // Resume the same QA scenario after an installation timeout. This stage is
      // written only after the owner actually approves via the production API.
      await waitFor('A_approved');
    } else {
      await waitFor('B_joined');
      await client.post(
          '/groups/$gid/join-requests/${bootstrap['other_user_id']}/resolve',
          {'approve': true});
      await stage('A_approved');
    }
    expect((await groups.members(gid)).length, 2);
    final before = await api.mine();
    expect(before['consent'], isFalse);
    await publish();
    await stage('${role}_published');
    await waitFor(role == 'A' ? 'B_published' : 'A_published');
    final container = ProviderContainer(overrides: [
      authProvider.overrideWith(() => DeviceAuth(session)),
      repoProvider.overrideWith((ref) async => repo),
      apiClientProvider.overrideWith((ref) => client),
    ]);
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: GroupOnlineV15Screen(group: group, me: session.user.id))));
    await tester.pumpAndSettle();
    expect(find.text('Chia sẻ giờ bận/rảnh'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await stage('${role}_screen');
    if (role == 'A') {
      final result = await api.suggestions(from, to);
      final slots = ApiClient.listOf(result['suggestions']);
      expect(slots, isNotEmpty);
      final slot = slots.first;
      await api.confirm(slot, result['availability_revision'] as String,
          'QA cross-device meeting');
      final meeting = (await api.meetings()).first;
      await stage('A_meeting', meeting['id'] as String);
      await waitFor('B_responded');
      final responses =
          ApiClient.listOf((await api.meetings()).first['responses']);
      expect(
          responses.any((r) =>
              r['user_id'] == bootstrap['other_user_id'] &&
              r['response'] == 'accepted'),
          isTrue);
      await repo.insertEvent(event.copyWith(
          start: DateTime.parse(slot['start_at'] as String),
          end: DateTime.parse(slot['end_at'] as String)));
      await publish();
      await stage('A_calendar_changed');
      await waitFor('B_revoked');
      final common = Map<String, dynamic>.from(
          await client.post('/groups/$gid/availability/common', {
        'window_start': from.toIso8601String(),
        'window_end': to.toIso8601String(),
        'resolution_min': 30
      }) as Map);
      expect(
          ApiClient.listOf(common['slots'])
              .every((s) => (s['unknown_count'] as num) >= 1),
          isTrue);
      final invitations = await client.getAll('/groups/$gid/invites');
      for (final i in invitations) {
        await client.delete('/groups/$gid/invites/${i['id']}');
      }
      await groups.removeMember(gid, bootstrap['other_user_id'] as int);
      await stage('A_removed_B');
      await waitFor('B_done');
    } else {
      final states = await waitFor('A_meeting');
      final mid = states['A_meeting'] as String;
      await tester.tap(find.byIcon(Icons.refresh).first);
      await tester.pumpAndSettle();
      for (var i = 0;
          i < 50 && find.text('QA cross-device meeting').evaluate().isEmpty;
          i++) {
        await tester.pump(const Duration(milliseconds: 200));
        if (i % 10 == 9) {
          await tester.tap(find.byIcon(Icons.refresh).first);
        }
      }
      await tester.scrollUntilVisible(find.text('Nhận lời'), 250,
          maxScrolls: 15);
      await tester.tap(find.text('Nhận lời'));
      await tester.pumpAndSettle();
      // Wait for the UI-triggered HTTP request to commit.
      var accepted = false;
      for (var i = 0; i < 30; i++) {
        final responses =
            ApiClient.listOf((await api.meetings()).first['responses']);
        accepted = responses.any((r) =>
            r['user_id'] == session.user.id && r['response'] == 'accepted');
        if (accepted) break;
        await Future<void>.delayed(const Duration(milliseconds: 200));
        await tester.pump();
      }
      expect(accepted, isTrue);
      await tester.ensureVisible(find.text('Thêm vào lịch cá nhân'));
      await tester.tap(find.text('Thêm vào lịch cá nhân'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đồng ý'));
      await tester.pumpAndSettle();
      var added = false;
      for (var i = 0; i < 30; i++) {
        added = (await repo.loadAll())
            .events
            .any((e) => e.title == 'QA cross-device meeting');
        if (added) break;
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(added, isTrue);
      await stage('B_responded');
      await waitFor('A_calendar_changed');
      final check = Map<String, dynamic>.from(
          await client.get('/groups/$gid/meetings/$mid/availability') as Map);
      expect(check['status'], 'review_needed');
      final mine = await api.mine();
      await api.revoke((mine['version'] as num).toInt());
      await stage('B_revoked');
      await waitFor('A_removed_B');
      await expectLater(groups.members(gid),
          throwsA(isA<ApiException>().having((e) => e.status, 'status', 404)));
    }
    // Rotation and logout use native secure storage on each device.
    session = await auth.refresh(session.refreshToken!);
    await store.save(session);
    expect((await store.read())?.refreshToken, session.refreshToken);
    await AuthApi(client).logout();
    await expectLater(client.get('/users/me'),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 401)));
    await store.clear();
    await stage('${role}_done');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    container.dispose();
    await appDb.db.close();
    client.close();
    public.close();
  }, timeout: const Timeout(Duration(minutes: 45)));
}
