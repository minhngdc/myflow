import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myflow/core/theme.dart';
import 'package:myflow/data/db.dart';
import 'package:myflow/data/repo.dart';
import 'package:myflow/domain/models.dart';
import 'package:myflow/features/review/review_screen.dart';
import 'package:myflow/state/providers.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  testWidgets(
      'review refresh receives newly extracted items after an empty snapshot',
      (t) async {
    late Repo repo;
    late ProviderContainer c;
    await t.runAsync(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      final dir = await Directory.systemTemp.createTemp('myflow_handoff_');
      repo = Repo(await AppDb.open(path: '${dir.path}/test.db'));
      c = ProviderContainer(
          overrides: [repoProvider.overrideWith((ref) async => repo)]);
    });
    addTearDown(c.dispose);
    await t.runAsync(() => c.read(appDataProvider.future));
    await t.pumpWidget(UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
            theme: buildTheme(Brightness.light), home: const ReviewScreen())));
    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)));
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    await settle();
    await t.runAsync(() async {
      await repo.insertEvent(CalEvent(
          id: 'lesson',
          kind: EventKind.klass,
          title: 'Kinh tế lượng',
          start: DateTime(2026, 10, 29, 7),
          end: DateTime(2026, 10, 29, 9),
          location: 'B1-305'));
      c.invalidate(appDataProvider);
      await c
          .read(captureProvider)
          .fromText('Ngày 29/10/2026 môn Kinh tế lượng đổi phòng sang B2-402.');
    });
    await settle();
    expect(find.text('Nhận'), findsOneWidget);
    await t.tap(find.byIcon(LucideIcons.check));
    await settle();
    await t.runAsync(() async {
      expect((await repo.loadAll()).exceptions.single.newLocation, 'B2-402');
    });
    await settle();
    await t.tap(find.widgetWithText(SnackBarAction, 'Hoàn tác').hitTestable());
    await settle();
    await t.runAsync(() async {
      expect((await repo.loadAll()).exceptions, isEmpty);
      expect((await repo.loadAll()).pending, hasLength(1));
    });
    await t.pump(const Duration(seconds: 4));
    await t.pumpWidget(const SizedBox.shrink());
    expect(t.takeException(), isNull);
  });
}
