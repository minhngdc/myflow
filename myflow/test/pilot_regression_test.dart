import 'package:myflow/features/capture/capture_controller.dart';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myflow/data/db.dart';
import 'package:myflow/data/repo.dart';
import 'package:myflow/domain/models.dart';
import 'package:myflow/state/providers.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Repo repo;
  late ProviderContainer c;
  setUp(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('myflow_pilot_');
    repo = Repo(await AppDb.open(path: '${dir.path}/test.db'));
    c = ProviderContainer(
        overrides: [repoProvider.overrideWith((ref) async => repo)]);
  });
  tearDown(() => c.dispose());
  test('relative screenshot dates require explicit source-date confirmation',
      () {
    expect(
        CaptureController.imageNeedsAnchor(
            'Mai môn Xác suất thống kê chuyển sang học chiều'),
        isTrue);
    expect(
        CaptureController.imageNeedsAnchor(
            'Thứ Tư 21/10/2026. Mai chuyển sang học chiều'),
        isFalse);
    expect(
        CaptureController.imageNeedsAnchor(
            'Môn Kinh tế lượng ngày 29/10/2026 đổi phòng'),
        isFalse);
  });
  test('SQLite v6 -> v7 preserves old fields and accepts undated tasks',
      () async {
    final dir = await Directory.systemTemp.createTemp('myflow_v6_');
    final path = '${dir.path}/legacy.db';
    final old = await openDatabase(path, version: 6, onCreate: (db, _) async {
      for (final sql in AppDb.schema) {
        await db.execute(sql.startsWith('CREATE TABLE tasks(')
            ? sql.replaceFirst('due_at INTEGER,', 'due_at INTEGER NOT NULL,')
            : sql);
      }
    });
    await old.insert('tasks', {
      'id': 'old',
      'title': 'Preserve me',
      'start_at': 123,
      'due_at': 456,
      'repeat': 'weekly',
      'notes': 'private',
      'done_keys': '2026-10-26',
      'created_at': 100
    });
    await old.close();
    final upgraded = await AppDb.open(path: path);
    final row = (await upgraded.db.query('tasks')).single;
    expect(row['id'], 'old');
    expect(row['due_at'], 456);
    expect(row['start_at'], 123);
    expect(row['notes'], 'private');
    expect(row['done_keys'], '2026-10-26');
    await upgraded.db.insert(
        'tasks', {'id': 'undated', 'title': 'No deadline', 'created_at': 200});
    expect(
        (await upgraded.db
                .query('tasks', where: 'id=?', whereArgs: ['undated']))
            .single['due_at'],
        isNull);
    expect(await upgraded.db.getVersion(), 7);
    await upgraded.db.close();
  });
  test(
      'voice change reconciles a real lesson instead of creating a generic event; never auto accepts',
      () async {
    await repo.setSetting('auto_accept', '1');
    await repo.insertEvent(CalEvent(
        id: 'lesson',
        kind: EventKind.klass,
        title: 'Kinh tế lượng',
        start: DateTime(2026, 10, 29, 7),
        end: DateTime(2026, 10, 29, 9),
        location: 'B1-305'));
    final capture = c.read(captureProvider);
    final x = await capture.fromQuick(
        'Ngày 29/10/2026 môn Kinh tế lượng đổi phòng sang B2-402.',
        voice: true);
    expect(x, isNotNull);
    expect(x!.kind, 'change');
    expect(x.payload['event_id'], 'lesson');
    expect((await repo.loadAll()).exceptions, isEmpty);
    expect((await repo.loadAll()).pending, hasLength(1));
    expect(await capture.apply(x), isNull);
    expect((await repo.loadAll()).exceptions.single.newLocation, 'B2-402');
    expect(await capture.undo(x.id), isTrue);
    expect((await repo.loadAll()).exceptions, isEmpty);
    expect((await repo.loadAll()).pending, hasLength(1));
  });
  test('double acceptance creates one event atomically; undo restores pending',
      () async {
    final capture = c.read(captureProvider);
    final x = (await capture.fromQuick('Ngày 29/10/2026 lúc 7h họp ở thư viện',
        voice: true))!;
    final results = await Future.wait([capture.apply(x), capture.apply(x)]);
    expect(results.where((r) => r == null), hasLength(1));
    expect((await repo.loadAll()).events, hasLength(1));
    expect(await capture.undo(x.id), isTrue);
    expect((await repo.loadAll()).events, isEmpty);
    expect((await repo.loadAll()).pending, hasLength(1));
  });
}
