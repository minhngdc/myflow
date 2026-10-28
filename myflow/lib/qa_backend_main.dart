// QA-only entrypoint. Not imported by lib/main.dart.
import 'dart:ffi';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'core/theme.dart';
import 'data/db.dart';
import 'data/repo.dart';
import 'domain/models.dart';
import 'domain/tasks.dart';
import 'features/groups/group_online_v15_screen.dart';
import 'services/api/api_client.dart';
import 'services/api/auth_api.dart';
import 'services/api/availability_api.dart';
import 'services/api/groups_api.dart';
import 'services/api/sync_service.dart';
import 'state/account.dart';
import 'state/providers.dart';

class QaAuth extends AuthController {
  QaAuth(this.session);
  final AuthSession session;
  @override
  AuthState build() => AuthState(AuthStatus.signedIn, session: session);
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (!const bool.fromEnvironment('MYFLOW_QA_ONLY') ||
      apiBaseUrl != 'http://127.0.0.1:18080') {
    runApp(const MaterialApp(
        home: Scaffold(
            body: Center(
                child:
                    Text('QA disabled: explicit local-only build required')))));
    return;
  }
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    ApiClient()
        .post('/__qa/stages/UI_failed',
            {'value': details.exception.runtimeType.toString()},
            auth: false)
        .catchError((Object _) => null);
  };
  runApp(const QaApp());
}

class QaApp extends StatefulWidget {
  const QaApp({super.key});
  @override
  State<QaApp> createState() => _QaState();
}

class _QaState extends State<QaApp> {
  final role = Abi.current() == Abi.androidX64 ? 'A' : 'B';
  String status = 'Khởi động QA';
  ProviderContainer? container;
  RemoteGroup? group;
  int? uid;
  void note(String text) {
    if (mounted) setState(() => status = text);
  }

  void require(bool value, String reason) {
    if (!value) throw StateError(reason);
  }

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(seconds: 2), run);
  }

  Future<void> run() async {
    final public = ApiClient();
    try {
      Map<String, dynamic>? boot;
      for (var i = 0; i < 60; i++) {
        try {
          boot = Map<String, dynamic>.from(
              await public.get('/__qa/bootstrap/$role', auth: false) as Map);
          break;
        } on ApiException catch (e) {
          if (!e.offline) rethrow;
          await Future<void>.delayed(const Duration(seconds: 2));
        }
      }
      if (boot == null) throw StateError('QA USB unavailable');
      final config = boot;
      var session = await AuthApi(public).login(
          email: config['email'] as String,
          password: config['password'] as String);
      final store = SessionStore();
      await store.save(session);
      require((await store.read())?.user.id == session.user.id,
          'Native secure storage mismatch');
      final client = ApiClient(token: () => session.token);
      final persisted =
          await const FlutterSecureStorage().read(key: 'myflow_session');
      require(
          persisted != null &&
              (jsonDecode(persisted) as Map)['token'] == session.token,
          'Native Keystore persistence unavailable');
      await client.post('/__qa/stages/${role}_keystore', {'value': 'verified'});
      final groups = GroupsApi(client);
      late final RemoteGroup g;
      if (role == 'A') {
        g = await groups.create('QA group created on emulator');
        await client.post('/__qa/stages/A_group', {
          'value': jsonEncode({
            'id': g.id,
            'name': g.name,
            'created_by': g.createdBy,
            'invite_code': g.inviteCode
          })
        });
      } else {
        String? invitation;
        final until = DateTime.now().add(const Duration(minutes: 30));
        while (DateTime.now().isBefore(until)) {
          try {
            final stages = Map<String, dynamic>.from(
                await client.get('/__qa/stages') as Map);
            if (stages['A_group'] is String) {
              invitation = stages['A_group'] as String;
              break;
            }
          } on ApiException catch (e) {
            if (!e.offline) rethrow;
          }
          await Future<void>.delayed(const Duration(seconds: 1));
        }
        if (invitation == null) {
          throw StateError('Owner did not create a group');
        }
        g = RemoteGroup.fromJson(
            Map<String, dynamic>.from(jsonDecode(invitation) as Map));
      }
      final api = AvailabilityApi(client, g.id);
      final db = await AppDb.open(
          path: 'qa_flow_${role}_${DateTime.now().microsecondsSinceEpoch}.db');
      final repo = Repo(db);
      final next = DateTime.now().toUtc().add(const Duration(days: 1));
      final start = DateTime.utc(next.year, next.month, next.day),
          end = DateTime.utc(next.year, next.month, next.day, 4);
      final event = CalEvent(
          id: 'scope-$role',
          kind: EventKind.event,
          title: 'Private QA $role',
          notes: 'PRIVATE NOTE MUST STAY LOCAL',
          isPrivate: true,
          start: start.add(Duration(minutes: role == 'A' ? 0 : 30)),
          end: start.add(Duration(minutes: role == 'A' ? 30 : 60)));
      await repo.insertEvent(event);
      await repo.upsertTask(TaskItem(
          id: 'task-$role',
          title: 'Undated QA $role',
          createdAt: DateTime.now()));
      await SyncService(client, repo).sync(await repo.loadAll());
      require(
          (await client.getAll('/tasks')).any(
              (t) => t['title'] == 'Undated QA $role' && t['due_at'] == null),
          'Undated task sync failed');
      Future<void> stage(String key, [String value = 'done']) async {
        await client.post('/__qa/stages/$key', {'value': value});
        note('$role: $key');
      }

      Future<Map<String, dynamic>> wait(String key) async {
        final until = DateTime.now().add(const Duration(minutes: 30));
        while (DateTime.now().isBefore(until)) {
          try {
            final m = Map<String, dynamic>.from(
                await client.get('/__qa/stages') as Map);
            if (m.containsKey(key)) return m;
          } on ApiException catch (e) {
            if (!e.offline) rethrow;
          }
          await Future<void>.delayed(const Duration(seconds: 1));
        }
        throw StateError('QA stage timeout: $key');
      }

      Future<void> publish() async {
        final snapshot = AvailabilitySnapshot.fromLocal(
            await repo.loadAll(), start, end,
            consent: true, eventIds: {event.id});
        final mine = await api.mine();
        await api.publish(snapshot, (mine['version'] as num?)?.toInt() ?? 0);
      }

      await stage('${role}_native_ready');
      if (role == 'B') {
        await groups.join(g.inviteCode!);
        var denied = false;
        try {
          await groups.members(g.id);
        } on ApiException catch (e) {
          denied = e.status == 404;
        }
        require(denied, 'Pending member could read group');
        await stage('B_joined');
        await wait('A_approved');
      } else {
        await wait('B_joined');
        await client.post(
            '/groups/${g.id}/join-requests/${config['other_user_id']}/resolve',
            {'approve': true});
        await stage('A_approved');
      }
      require(
          (await groups.members(g.id)).length == 2, 'Approved member missing');
      require((await api.mine())['consent'] == false,
          'Consent was enabled by default');
      await publish();
      await stage('${role}_published');
      await wait(role == 'A' ? 'B_published' : 'A_published');
      final live = ProviderContainer(overrides: [
        authProvider.overrideWith(() => QaAuth(session)),
        repoProvider.overrideWith((ref) async => repo),
        apiClientProvider.overrideWith((ref) => client)
      ]);
      if (mounted) {
        setState(() {
          container = live;
          group = g;
          uid = session.user.id;
        });
      }
      await WidgetsBinding.instance.endOfFrame;
      await stage('${role}_group_ui');
      if (role == 'A') {
        final result = await api.suggestions(start, end);
        final slots = ApiClient.listOf(result['suggestions']);
        require(slots.isNotEmpty, 'No common free slot');
        await api.confirm(
            slots.first,
            result['availability_revision'] as String,
            'QA cross-device meeting');
        final meeting = (await api.meetings()).first;
        await stage('A_meeting', meeting['id'] as String);
        await wait('B_responded');
        final responses =
            ApiClient.listOf((await api.meetings()).first['responses']);
        require(
            responses.any((r) =>
                r['user_id'] == config['other_user_id'] &&
                r['response'] == 'accepted'),
            'RSVP not received across devices');
        await repo.insertEvent(event.copyWith(
            start: DateTime.parse(slots.first['start_at'] as String),
            end: DateTime.parse(slots.first['end_at'] as String)));
        await publish();
        await stage('A_calendar_changed');
        await wait('B_revoked');
        final common = Map<String, dynamic>.from(
            await client.post('/groups/${g.id}/availability/common', {
          'window_start': start.toIso8601String(),
          'window_end': end.toIso8601String(),
          'resolution_min': 30
        }) as Map);
        require(
            ApiClient.listOf(common['slots'])
                .every((s) => (s['unknown_count'] as num) >= 1),
            'Revoked snapshot still visible');
        for (final invite in await client.getAll('/groups/${g.id}/invites')) {
          await client.delete('/groups/${g.id}/invites/${invite['id']}');
        }
        await groups.removeMember(g.id, config['other_user_id'] as int);
        await stage('A_removed_B');
        await wait('B_done');
      } else {
        final states = await wait('A_meeting');
        final mid = states['A_meeting'] as String;
        final meeting = (await api.meetings()).first;
        await api.respond(mid, true);
        // Explicit QA action for the test account; normal UI keeps its own confirmation dialog.
        await repo.insertEvent(CalEvent(
            id: 'confirmed-$mid',
            kind: EventKind.event,
            title: meeting['title'] as String,
            start: DateTime.parse(meeting['start_at'] as String).toLocal(),
            end: DateTime.parse(meeting['end_at'] as String).toLocal(),
            isPrivate: true));
        require(
            (await repo.loadAll()).events.any((e) => e.id == 'confirmed-$mid'),
            'Native calendar write failed');
        live.invalidate(appDataProvider);
        await stage('B_responded');
        await wait('A_calendar_changed');
        final check = Map<String, dynamic>.from(await client
            .get('/groups/${g.id}/meetings/$mid/availability') as Map);
        require(check['status'] == 'review_needed',
            'Changed calendar was not detected');
        await api.revoke(((await api.mine())['version'] as num).toInt());
        await stage('B_revoked');
        await wait('A_removed_B');
        var denied = false;
        try {
          await groups.members(g.id);
        } on ApiException catch (e) {
          denied = e.status == 404;
        }
        require(denied, 'Removed member still has access');
      }
      session = await AuthApi(public).refresh(session.refreshToken!);
      await store.save(session);
      require((await store.read())?.refreshToken == session.refreshToken,
          'Refresh storage mismatch');
      await AuthApi(client).logout();
      var revoked = false;
      try {
        await client.get('/users/me');
      } on ApiException catch (e) {
        revoked = e.status == 401;
      }
      require(revoked, 'Logout did not revoke access');
      await store.clear();
      await stage('${role}_done');
      note('$role: PASS · SQLite / secure storage / API / nhóm');
    } catch (e) {
      note('$role: FAIL · ${e is ApiException ? e.message : e.runtimeType}');
      try {
        await public.post(
            '/__qa/stages/${role}_failed',
            {
              'value':
                  e is StateError ? e.message : e.runtimeType.toString()
            },
            auth: false);
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
      theme: buildTheme(Brightness.light),
      home: Scaffold(
          appBar: AppBar(title: Text('MyFlow QA · $role')),
          body: Column(children: [
            Padding(padding: const EdgeInsets.all(12), child: Text(status)),
            if (container != null && group != null)
              Expanded(
                  child: UncontrolledProviderScope(
                      container: container!,
                      child: GroupOnlineV15Screen(group: group!, me: uid!)))
            else
              const Expanded(child: Center(child: CircularProgressIndicator()))
          ])));
}
