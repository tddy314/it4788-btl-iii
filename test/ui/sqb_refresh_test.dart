import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:it4788_btl/core/widgets/sqb_refresh.dart';

void main() {
  testWidgets('Pull shows arrow, refreshes once and dismisses the indicator', (
    tester,
  ) async {
    final pending = Completer<void>();
    int calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SqbRefresh(
            onRefresh: () {
              calls++;
              return pending.future;
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [Text('SQB')],
            ),
          ),
        ),
      ),
    );
    final gesture = await tester.startGesture(const Offset(170, 80));
    await gesture.moveBy(const Offset(0, 45));
    await gesture.moveBy(const Offset(0, 220));
    await tester.pump();
    expect(find.byIcon(Icons.arrow_downward_rounded), findsOneWidget);
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(calls, 1);
    expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);
    pending.complete();
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.refresh_rounded), findsNothing);
    expect(calls, 1);
  });
}
