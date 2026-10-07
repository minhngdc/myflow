import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:myflow/app.dart';

void main() {
  testWidgets('MyFlow app builds', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: MyFlowApp()));
    await tester.pumpAndSettle();

    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
