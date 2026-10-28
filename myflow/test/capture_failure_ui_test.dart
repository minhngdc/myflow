import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:myflow/core/theme.dart';
import 'package:myflow/features/capture/capture_actions.dart';
import 'package:myflow/features/capture/capture_controller.dart';
import 'package:myflow/state/providers.dart';

class _BrokenImageCapture extends CaptureController {
  _BrokenImageCapture(super.ref);

  @override
  Future<CaptureOutcome> fromImage(String path, {StepCallback? onStep}) async {
    onStep?.call(CaptureStep.ocr, 'Đọc chữ tiếng Việt trên máy');
    throw PlatformException(
        code: 'InputImageConverterError',
        message: 'private-path java.io.IOException: native stack trace');
  }
}

void main() {
  testWidgets(
      'failed OCR remains dismissible without technical error or false successful steps',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = ProviderContainer(overrides: [
      captureProvider.overrideWith((ref) => _BrokenImageCapture(ref)),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(
            body: Consumer(
                builder: (context, ref, _) => TextButton(
                      onPressed: () =>
                          runCapture(context, ref, images: ['bad.png']),
                      child: const Text('Open capture'),
                    )),
          )),
    ));
    await tester.tap(find.text('Open capture'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Hãy chọn lại ảnh'), findsOneWidget);
    expect(find.textContaining('private-path'), findsNothing);
    expect(find.textContaining('PlatformException'), findsNothing);
    expect(find.byIcon(LucideIcons.check), findsNothing);
    expect(container.read(readingProvider), isTrue);
    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();
    expect(container.read(readingProvider), isFalse);
    expect(find.text('Open capture'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
