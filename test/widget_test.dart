import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:recordd/main.dart';

void main() {
  testWidgets('RecorddApp smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const RecorddApp());
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
