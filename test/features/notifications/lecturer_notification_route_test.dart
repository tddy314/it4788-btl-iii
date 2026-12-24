import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:it4788_btl/app/app_scope.dart';
import 'package:it4788_btl/core/network/connection_monitor.dart';
import 'package:it4788_btl/features/notifications/presentation/widgets/lecturer_session_notification_screen.dart';

import '../question_bank/qb_fakes.dart';
import '../lecturer/lecturer_test.dart' show settleReads, detail;

void main() {
  late QbHarness h;
  setUp(() async {
    h = QbHarness();
    await h.signIn();
  });
  tearDown(() => h.dependencies.dispose());
  Widget app() => AppScope(
    dependencies: h.dependencies,
    child: const MaterialApp(
      home: LecturerSessionNotificationScreen(sessionId: 12),
    ),
  );
  testWidgets(
    'A cached lecturer notice cannot open review tools for a student',
    (tester) async {
      h.adapter.json('GET', 'users/me', {'user_id': 7, 'role': 'STUDENT'});
      await tester.pumpWidget(app());
      await settleReads(tester);
      expect(h.adapter.called('GET', 'lecturer/sessions/12'), isEmpty);
      expect(find.text('Tài khoản không có quyền giảng viên.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'Lecturer target opens confirmed resolved session in read-only mode',
    (tester) async {
      h.adapter.json('GET', 'users/me', {'user_id': 7, 'role': 'LECTURER'});
      h.adapter.json(
        'GET',
        'lecturer/sessions/12',
        detail(state: 'RESOLVED', status: 'APPROVED'),
      );
      await tester.pumpWidget(app());
      await settleReads(tester);
      expect(find.text('Phiên đã chốt · Chỉ xem'), findsOneWidget);
      expect(h.adapter.requests.every((r) => r.method == 'GET'), isTrue);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Retry opens the review after reconnecting', (tester) async {
    h.connection.change(ConnectionStatus.offline);
    h.adapter.json('GET', 'users/me', {'user_id': 7, 'role': 'LECTURER'});
    h.adapter.json(
      'GET',
      'lecturer/sessions/12',
      detail(state: 'RESOLVED', status: 'APPROVED'),
    );
    await tester.pumpWidget(app());
    await settleReads(tester);
    expect(find.text('Thử lại'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await settleReads(tester);
    expect(find.text('Thử lại'), findsOneWidget);
    expect(h.adapter.requests, isEmpty);
    h.connection.change(ConnectionStatus.available);
    await tester.tap(find.text('Thử lại'));
    await settleReads(tester);
    expect(find.text('Phiên đã chốt · Chỉ xem'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
