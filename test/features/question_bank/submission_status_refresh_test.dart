import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lecturer/lecturer_test.dart' show settleReads;
import 'qb_fakes.dart';
import 'question_bank_widget_test.dart' show pumpApp;

void main() {
  testWidgets(
    'Returning from submission detail refreshes the saved list status',
    (tester) async {
      final h = await pumpApp(
        tester,
        setup: (h) {
          h.adapter.json(
            'GET',
            'sessions/my-submissions',
            page([summaryJson(1, title: 'Phiên kiểm tra')]),
          );
          h.adapter.json(
            'GET',
            'sessions/my-submissions/1',
            detailJson(1, status: 'RESOLVED'),
          );
        },
      );
      await settleReads(tester);
      await tester.tap(find.text('Phiên kiểm tra'));
      await settleReads(tester);
      expect(find.text('Đã xử lý'), findsOneWidget);
      h.adapter.json(
        'GET',
        'sessions/my-submissions',
        page([summaryJson(1, title: 'Phiên kiểm tra', status: 'RESOLVED')]),
      );
      await tester.tap(find.byTooltip('Quay lại'));
      await settleReads(tester);
      expect(find.text('Đã xử lý'), findsOneWidget);
      expect(find.textContaining('· Đã xử lý'), findsOneWidget);
      expect(
        h.adapter.called('GET', 'sessions/my-submissions').length,
        greaterThanOrEqualTo(2),
      );
    },
  );

  testWidgets('Reopening the bank tab loads the latest session status', (
    tester,
  ) async {
    final h = await pumpApp(
      tester,
      setup: (h) {
        h.adapter.json(
          'GET',
          'sessions/my-submissions',
          page([summaryJson(1, title: 'Phiên kiểm tra')]),
        );
      },
    );
    await settleReads(tester);
    await tester.tap(find.byTooltip('Bảng tin'));
    await settleReads(tester);
    h.adapter.json(
      'GET',
      'sessions/my-submissions',
      page([summaryJson(1, title: 'Phiên kiểm tra', status: 'RESOLVED')]),
    );
    await tester.tap(find.byTooltip('Ngân hàng'));
    await settleReads(tester);
    expect(find.text('Đã xử lý'), findsOneWidget);
    expect(find.textContaining('· Đã xử lý'), findsOneWidget);
  });

  testWidgets(
    'Foreground refreshes detail and removes outdated edit controls',
    (tester) async {
      final h = await pumpApp(
        tester,
        setup: (h) {
          h.adapter.json(
            'GET',
            'sessions/my-submissions',
            page([summaryJson(1, title: 'Phiên kiểm tra')]),
          );
          h.adapter.json('GET', 'sessions/my-submissions/1', detailJson(1));
        },
      );
      await settleReads(tester);
      await tester.tap(find.text('Phiên kiểm tra'));
      await settleReads(tester);
      expect(find.byTooltip('Sửa đề xuất'), findsOneWidget);
      h.adapter.json(
        'GET',
        'sessions/my-submissions/1',
        detailJson(1, status: 'RESOLVED'),
      );
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await settleReads(tester);
      expect(find.text('Đã xử lý'), findsOneWidget);
      expect(find.byTooltip('Sửa đề xuất'), findsNothing);
      expect(find.byTooltip('Xóa đề xuất'), findsNothing);
      expect(h.adapter.requests.where((r) => r.method != 'GET'), isEmpty);
    },
  );
}
