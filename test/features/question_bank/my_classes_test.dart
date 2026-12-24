import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:it4788_btl/app/app_scope.dart';
import 'package:it4788_btl/core/network/connection_monitor.dart';
import 'package:it4788_btl/features/profile/profile_screen.dart';
import 'package:it4788_btl/features/question_bank/course_class_picker.dart';
import 'package:it4788_btl/features/question_bank/my_classes_screen.dart';
import 'package:it4788_btl/features/question_bank/question_models.dart';
import 'package:it4788_btl/features/relationships/social_scope.dart';
import 'package:it4788_btl/features/relationships/social_state.dart';

import '../lecturer/lecturer_test.dart' show settleReads;
import '../profile/profile_relationships_test.dart' show profileJson, statsJson;
import 'qb_fakes.dart';

void main() {
  late QbHarness h;
  late SocialChanges changes;
  setUp(() async {
    h = QbHarness();
    await h.signIn();
    changes = SocialChanges(h.session);
    h.adapter.json('GET', 'users/me', profileJson());
    h.adapter.json('GET', 'users/7/relationship-stats', statsJson(7));
    h.adapter.json('GET', 'sessions/my-enrolled-course-classes', [
      classJson(),
      classJson(id: 101, canPropose: false, code: 'IT4409'),
    ]);
  });
  tearDown(() {
    changes.dispose();
    h.dependencies.dispose();
  });
  Widget app(Widget screen) => AppScope(
    dependencies: h.dependencies,
    child: SocialScope(
      changes: changes,
      child: MaterialApp(home: Scaffold(body: screen)),
    ),
  );

  testWidgets('Student opens own classes from profile and can return', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(ProfileScreen(changes: changes, embedded: true)),
    );
    await settleReads(tester);
    await tester.tap(find.text('Xem thông tin'));
    await settleReads(tester);
    final entry = find.widgetWithText(ListTile, 'Lớp học của tôi');
    await tester.scrollUntilVisible(
      entry,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(entry);
    await settleReads(tester);
    expect(find.byType(MyClassesScreen), findsOneWidget);
    expect(find.text('Học kỳ hiện tại'), findsOneWidget);
    expect(find.text('Các học kỳ trước'), findsOneWidget);
    expect(find.textContaining('1717100'), findsOneWidget);
    expect(find.textContaining('1717101'), findsOneWidget);
    await tester.pageBack();
    await settleReads(tester);
    expect(find.byType(MyClassesScreen), findsNothing);
    expect(find.text('Thông tin hồ sơ'), findsOneWidget);
    await tester.pageBack();
    await settleReads(tester);
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(h.adapter.requests.where((r) => r.method != 'GET'), isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'Classes survive offline refresh and cold reopen, isolated from another account',
    (tester) async {
      await tester.pumpWidget(app(MyClassesScreen(changes: changes)));
      await settleReads(tester);
      h.connection.change(ConnectionStatus.offline);
      final refresh = tester
          .widget<RefreshIndicator>(find.byType(RefreshIndicator))
          .onRefresh();
      await settleReads(tester);
      await refresh;
      expect(find.textContaining('1717100'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app(MyClassesScreen(changes: changes)));
      await settleReads(tester);
      expect(find.textContaining('1717100'), findsOneWidget);
      expect(
        h.cacheStore.values.values.any((v) => v.contains('1717100')),
        isFalse,
      );
      await tester.runAsync(() => h.signIn('8'));
      await settleReads(tester);
      expect(find.textContaining('1717100'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app(MyClassesScreen(changes: changes)));
      await settleReads(tester);
      expect(find.textContaining('1717100'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Revoked access removes old class list', (tester) async {
    await tester.pumpWidget(app(MyClassesScreen(changes: changes)));
    await settleReads(tester);
    h.adapter.json(
      'GET',
      'sessions/my-enrolled-course-classes',
      null,
      status: 403,
    );
    final refresh = tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator))
        .onRefresh();
    await settleReads(tester);
    await refresh;
    expect(find.textContaining('1717100'), findsNothing);
    expect(
      find.text('Bạn không có quyền thực hiện thao tác này.'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('A late class response cannot display after switching accounts', (
    tester,
  ) async {
    final response = Completer<ResponseBody>();
    h.adapter.on(
      'GET',
      'sessions/my-enrolled-course-classes',
      (_) => response.future,
    );
    await tester.pumpWidget(app(MyClassesScreen(changes: changes)));
    await settleReads(tester);
    await tester.runAsync(() => h.signIn('8'));
    response.complete(envelope([classJson()]));
    await settleReads(tester);
    expect(find.textContaining('1717100'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Empty classes show an empty state', (tester) async {
    h.adapter.json('GET', 'sessions/my-enrolled-course-classes', []);
    await tester.pumpWidget(app(MyClassesScreen(changes: changes)));
    await settleReads(tester);
    expect(find.text('Bạn chưa tham gia lớp học nào'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'Picker wraps long names on a small screen and disables closed classes',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.platformDispatcher.clearTextScaleFactorTestValue();
      });
      final longName =
          'Phát triển ứng dụng đa nền tảng và thiết kế hệ thống phần mềm phân tán nâng cao';
      final current = CourseClassOption.fromJson({
        ...classJson(),
        'subject_name': longName,
      });
      final closed = CourseClassOption.fromJson(
        classJson(id: 101, canPropose: false),
      );
      CourseClassOption? selected;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                CourseClassPicker(
                  options: [current, closed],
                  value: current,
                  onSelected: (v) => selected = v,
                ),
              ],
            ),
          ),
        ),
      );
      final selectedText = tester.widget<Text>(find.textContaining(longName));
      expect(selectedText.maxLines, isNull);
      expect(selectedText.overflow, isNot(TextOverflow.ellipsis));
      await tester.tap(find.byType(CourseClassPicker));
      await tester.pumpAndSettle();
      expect(find.textContaining(longName), findsNWidgets(2));
      final disabled = find.byWidgetPredicate(
        (w) => w is ListTile && !w.enabled,
      );
      await tester.scrollUntilVisible(
        disabled,
        150,
        scrollable: find.byType(Scrollable).last,
      );
      expect(tester.widget<ListTile>(disabled).onTap, isNull);
      final open = find.byWidgetPredicate((w) => w is ListTile && w.enabled);
      await tester.scrollUntilVisible(
        open,
        -150,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.ensureVisible(open);
      await tester.pumpAndSettle();
      final visible = tester
          .getRect(open)
          .intersect(tester.getRect(find.byType(ListView).last));
      expect(visible.height, greaterThan(0));
      await tester.tapAt(visible.center);
      await tester.pumpAndSettle();
      expect(selected?.courseClassId, 100);
      expect(tester.takeException(), isNull);
    },
  );
}
