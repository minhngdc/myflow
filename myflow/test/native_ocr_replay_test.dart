import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:myflow/domain/change_reconciler.dart';
import 'package:myflow/domain/models.dart';
import 'package:myflow/domain/vn_datetime_parser.dart';

void main() {
  final records = jsonDecode(
      File('test/fixtures/native_ocr_changes.json').readAsStringSync()) as List;
  final expected = {
    'change_16.png': [
      ChangeAction.move,
      ChangeAction.cancel,
      ChangeAction.extra
    ],
    'change_17.png': [ChangeAction.cancel],
    'change_18.png': [ChangeAction.move],
    'change_19.png': [ChangeAction.move, ChangeAction.move],
  };
  for (final record in records) {
    test('reconcile actual Android ML Kit output: ${record['file']}', () {
      final blocks = (record['blocks'] as List)
          .map((b) => OcrBlock(
              b['text'] as String,
              (b['left'] as num).toDouble(),
              (b['top'] as num).toDouble(),
              (b['right'] as num).toDouble(),
              (b['bottom'] as num).toDouble()))
          .toList();
      final notices = ChangeReconciler().parseNotices(record['text'] as String,
          DateTime(2026, 10, 21, 21, 6), VnDateTimeParser(),
          blocks: blocks);
      expect(notices.map((n) => n.action), expected[record['file']]);
    });
  }
}
