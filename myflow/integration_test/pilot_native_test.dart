import 'package:lucide_icons_flutter/lucide_icons.dart';
// Native pilot probes. Build only with MYFLOW_QA_BUILD=1; never install over the user's app.
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:myflow/app.dart';
import 'package:myflow/core/theme.dart';
import 'package:myflow/data/db.dart';
import 'package:myflow/data/repo.dart';
import 'package:myflow/domain/dataset_eval.dart';
import 'package:myflow/domain/doc_classifier.dart';
import 'package:myflow/domain/models.dart';
import 'package:myflow/features/review/review_screen.dart';
import 'package:myflow/services/ocr_service.dart';
import 'package:myflow/state/providers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final results = <String, dynamic>{
    'method':
        'native ML Kit dataset + widget gestures on real Android, isolated QA package'
  };
  late Repo repo;
  late ProviderContainer container;
  Future<void> save() async {
    final dir = await getApplicationDocumentsDirectory();
    await File('${dir.path}/pilot-native.json')
        .writeAsString(jsonEncode(results));
  }

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 8; i++) {
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)));
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  setUpAll(() async {
    repo = Repo(await AppDb.open(
        path: 'pilot_${DateTime.now().microsecondsSinceEpoch}.db'));
    await repo.setSetting('auth_choice', 'guest');
    await repo.setSetting('onboarded', '1');
    container = ProviderContainer(
        overrides: [repoProvider.overrideWith((ref) async => repo)]);
  });
  tearDownAll(() async {
    await save();
    final encoded = base64Encode(utf8.encode(jsonEncode(results)));
    for (var i = 0; i < encoded.length; i += 1800) {
      debugPrint(
          'PILOT_RESULT:${encoded.substring(i, i + 1800 < encoded.length ? i + 1800 : encoded.length)}',
          wrapWidth: 2000);
    }
    container.dispose();
  });
  testWidgets('ML Kit reads actual dataset PNG files on Android', (t) async {
    await t.pumpWidget(const MaterialApp(
        home: Scaffold(body: Text('MyFlow QA: đọc dataset trên máy'))));
    await t.runAsync(() async {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final assets = manifest
          .listAssets()
          .where(
              (a) => a.startsWith('docs/dataset/label/') && a.endsWith('.png'))
          .toList()
        ..sort();
      final labels = parseLabels(
          await rootBundle.loadString('docs/dataset/label/labels.csv'));
      final tmp = await getTemporaryDirectory();
      final ocr = OcrService();
      final records = <Map<String, dynamic>>[];
      try {
        for (final asset in assets) {
          final name = asset.split('/').last;
          final bytes = await rootBundle.load(asset);
          final f = File('${tmp.path}/pilot_$name');
          await f.writeAsBytes(bytes.buffer
              .asUint8List(bytes.offsetInBytes, bytes.lengthInBytes));
          final clock = Stopwatch()..start();
          final r = await ocr.read(f.path);
          final rows = labels.where((l) => l.file == name).toList();
          final c = DocClassifier().classify(r.text);
          final e = evaluateImage(
              file: name, ocrText: r.text, rows: rows, classification: c);
          records.add({
            'file': name,
            'split': rows.isEmpty ? '' : rows.first.split,
            'text': r.text,
            'blocks': r.blocks
                .map((b) => {
                      'text': b.text,
                      'left': b.left,
                      'top': b.top,
                      'right': b.right,
                      'bottom': b.bottom
                    })
                .toList(),
            'type': c.type.name,
            'type_ok': e.typeOk,
            'fields_exact': e.exact,
            'fields_loose': e.loose,
            'fields_total': e.fields.length,
            'ms': clock.elapsedMilliseconds
          });
          await f.delete();
        }
      } finally {
        await ocr.dispose();
      }
      results['ocr'] = records;
      results['ocr_images'] = records.length;
      await save();
      expect(records, isNotEmpty);
      expect(
          records.where((r) => (r['text'] as String).trim().isEmpty), isEmpty,
          reason:
              'ML Kit must produce text; field quality is reported separately');
    });
  }, timeout: const Timeout(Duration(minutes: 10)));
  testWidgets('real review UI accepts change and Undo restores SQLite',
      (t) async {
    await t.runAsync(() async {
      await repo.insertEvent(CalEvent(
          id: 'pilot-klass',
          kind: EventKind.klass,
          title: 'Kinh tế lượng',
          start: DateTime(2026, 10, 29, 7),
          end: DateTime(2026, 10, 29, 9),
          location: 'B1-305'));
      await container
          .read(captureProvider)
          .fromText('Ngày 29/10/2026 môn Kinh tế lượng đổi phòng sang B2-402.');
      final pending = (await repo.loadAll()).pending;
      expect(pending.single.kind, 'change');
      expect(pending.single.payload['event_id'], 'pilot-klass');
    });
    await t.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
            theme: buildTheme(Brightness.light), home: const ReviewScreen())));
    await settle(t);
    for (var i = 0; i < 20 && find.text('Nhận').evaluate().isEmpty; i++) {
      await settle(t);
    }
    expect(find.text('Nhận'), findsOneWidget);
    await t.tap(find.byIcon(LucideIcons.check));
    await settle(t);
    await t.runAsync(() async {
      expect((await repo.loadAll()).exceptions.single.newLocation, 'B2-402');
    });
    expect(find.text('Hoàn tác'), findsWidgets);
    await settle(t);
    await t.tap(find.widgetWithText(SnackBarAction, 'Hoàn tác').hitTestable());
    await settle(t);
    await t.runAsync(() async {
      expect((await repo.loadAll()).exceptions, isEmpty);
      expect((await repo.loadAll()).pending, hasLength(1));
      results['review_accept_undo'] = 'PASS';
      await save();
    });
    expect(t.takeException(), isNull);
  });
  testWidgets('product app opens four tabs with native SQLite and assets',
      (t) async {
    await t.pumpWidget(UncontrolledProviderScope(
        container: container, child: const MyFlowApp(showSplash: false)));
    await settle(t);
    for (final tab in [1, 2, 3, 0]) {
      expect(find.byKey(ValueKey('nav-$tab')), findsOneWidget);
      await t.tap(find.byKey(ValueKey('nav-$tab')));
      await settle(t);
      expect(t.takeException(), isNull, reason: 'native tab $tab');
    }
    results['product_tabs'] = 'PASS';
    await t.runAsync(save);
  });
}
