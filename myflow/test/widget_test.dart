import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:myflow/app.dart';
import 'package:myflow/data/app_data.dart';
import 'package:myflow/features/calendar/calendar_screen.dart';
import 'package:myflow/state/providers.dart';

void main() {
  testWidgets('MyFlow app builds', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: MyFlowApp()));
    await tester.pump(const Duration(seconds: 2)); // qua màn chào

    expect(find.byType(MaterialApp), findsOneWidget);
  });

  testWidgets('calendar lays out without render errors', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 2000);
    tester.view.devicePixelRatio = 2.1875;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final data = AppData(
      events: [],
      exceptions: [],
      pending: [],
      teams: [],
      settings: {},
    );

    var selectedTab = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDataProvider.overrideWith((ref) async => data),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => Column(
                children: [
                  TextButton(
                    onPressed: () => setState(() => selectedTab = 1),
                    child: const Text('Select calendar'),
                  ),
                  Expanded(
                    child: IndexedStack(
                      index: selectedTab,
                      children: const [
                        Text('Today'),
                        CalendarScreen(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Select calendar'));
    await tester.pumpAndSettle();

    expect(find.text('Tuần'), findsWidgets);
    await tester.tap(find.text('Tháng'));
    // Avatar "thở nhẹ" lặp liên tục (V14 mục 9.1) nên không chờ settle.
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('chưa có khoảnh khắc'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
