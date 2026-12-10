import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:it4788_btl/core/network/connection_monitor.dart';
import 'package:it4788_btl/features/lecturer/classes_screen.dart';
import 'package:it4788_btl/features/lecturer/create_class_screen.dart';
import 'package:it4788_btl/features/lecturer/lecturer_repository.dart';
import 'package:it4788_btl/features/relationships/social_state.dart';

import '../question_bank/qb_fakes.dart';
import 'lecturer_test.dart' show settleReads;

const subjectText = 'IT4788 · Phát triển ứng dụng đa nền tảng';
Record classRecord({int id = 100, bool active = true}) => {
  'course_class_id': id,
  'class_code': '171146',
  'subject_id': 10,
  'subject_code': 'IT4788',
  'subject_name': 'Phát triển ứng dụng đa nền tảng',
  'semester_id': active ? 2 : 1,
  'semester_name': active ? '20261' : '20252',
  'active_semester': active,
  'lecturer_id': 7,
  'total_students': 0,
};

void main() {
  late QbHarness h;
  late SocialChanges changes;
  late LecturerRepository repo;
  late List<Record> classes;

  setUp(() async {
    h = QbHarness();
    await h.signIn();
    changes = SocialChanges(h.session);
    repo = LecturerRepository(h.dependencies, changes.lease());
    classes = [];
    h.adapter.json('GET', 'users/me', {'user_id': 7, 'role': 'LECTURER'});
    // SubjectResponse uses code/name, unlike CourseClassResponse.
    h.adapter.json('GET', 'subjects', [
      {
        'subject_id': 10,
        'code': 'IT4788',
        'name': 'Phát triển ứng dụng đa nền tảng',
      },
    ]);
    h.adapter.on(
      'GET',
      'lecturer/course-classes/my-classes',
      (request) async => envelope(
        classes
            .where(
              (c) =>
                  request.queryParameters['include_history'] == true ||
                  c['active_semester'] == true,
            )
            .toList(),
      ),
    );
    h.adapter.on('POST', 'lecturer/course-classes', (_) async {
      classes.add(classRecord());
      return envelope(classes.last);
    });
  });
  tearDown(() {
    repo.dispose();
    changes.dispose();
    h.dependencies.dispose();
  });

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ClassesScreen(repository: repo)),
      ),
    );
    await settleReads(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Tạo lớp'));
    await settleReads(tester);
  }

  Future<void> fill(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField), '171146');
    await tester.tap(find.text('Chọn môn học'));
    await settleReads(tester);
    await tester.tap(find.text(subjectText));
    await settleReads(tester);
  }

  Future<void> submit(WidgetTester tester) async {
    final button = find.byType(FilledButton);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await settleReads(tester);
  }

  testWidgets(
    'Empty class list allows creation; exact body, one POST, fresh list and short success',
    (tester) async {
      final response = Completer<ResponseBody>();
      h.adapter.on('POST', 'lecturer/course-classes', (_) => response.future);
      await open(tester);
      await fill(tester);
      await submit(tester);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      expect(h.adapter.called('POST', 'lecturer/course-classes'), hasLength(1));
      expect(
        bodyOf(h.adapter.called('POST', 'lecturer/course-classes').single),
        {'class_code': '171146', 'subject_id': 10},
      );
      classes.add(classRecord());
      response.complete(envelope(classes.last));
      await settleReads(tester);
      expect(find.byType(CreateClassScreen), findsNothing);
      expect(find.text('Thành công'), findsOneWidget);
      expect(find.textContaining('· 171146'), findsOneWidget);
      expect(
        await h.drafts.read(userId: '7', name: 'lecturer/create-class'),
        isNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Client validation precedes network and accepts no blank or overlong code',
    (tester) async {
      await open(tester);
      h.connection.change(ConnectionStatus.offline);
      final reads = h.adapter.requests.length;
      await tester.enterText(find.byType(TextField), '   ');
      await submit(tester);
      expect(find.text('Nhập mã lớp từ 1 đến 50 ký tự.'), findsOneWidget);
      await tester.enterText(
        find.byType(TextField),
        List.filled(51, 'a').join(),
      );
      await submit(tester);
      expect(h.adapter.requests, hasLength(reads));
      expect(h.adapter.called('POST', 'lecturer/course-classes'), isEmpty);
    },
  );

  testWidgets(
    'Offline submit preserves draft across reopening and isolates other account',
    (tester) async {
      await open(tester);
      await fill(tester);
      h.connection.change(ConnectionStatus.offline);
      await submit(tester);
      expect(h.adapter.called('POST', 'lecturer/course-classes'), isEmpty);
      expect(
        (await h.drafts.read(
          userId: '7',
          name: 'lecturer/create-class',
        ))!['class_code'],
        '171146',
      );
      await tester.tap(find.byType(BackButton));
      await settleReads(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Tạo lớp'));
      await settleReads(tester);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '171146',
      );
      expect(find.text(subjectText), findsOneWidget);
      expect(
        await h.drafts.read(userId: '8', name: 'lecturer/create-class'),
        isNull,
      );
    },
  );

  testWidgets(
    'Lost POST response persists; checking finds newly created class without replay',
    (tester) async {
      h.adapter.on('POST', 'lecturer/course-classes', (r) async {
        classes.add(classRecord());
        return timeout(r);
      });
      await open(tester);
      await fill(tester);
      await submit(tester);
      expect(find.text('Kiểm tra'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await settleReads(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Tạo lớp'));
      await settleReads(tester);
      expect(find.text('Kiểm tra'), findsOneWidget);
      await submit(tester);
      expect(find.byType(CreateClassScreen), findsNothing);
      expect(find.text('Thành công'), findsOneWidget);
      expect(h.adapter.called('POST', 'lecturer/course-classes'), hasLength(1));
    },
  );

  testWidgets(
    'An old semester class is not mistaken for a successful unresolved creation',
    (tester) async {
      classes.add(classRecord(id: 99, active: false));
      h.adapter.on('POST', 'lecturer/course-classes', (r) async => timeout(r));
      await open(tester);
      await fill(tester);
      await submit(tester);
      h.connection.change(ConnectionStatus.offline);
      await submit(tester);
      expect(find.text('Kiểm tra'), findsOneWidget);
      h.connection.change(ConnectionStatus.available);
      await submit(tester);
      expect(
        find.text('Chưa tìm thấy lớp. Bạn có thể thử lại.'),
        findsOneWidget,
      );
      expect(find.text('Thành công'), findsNothing);
      expect(h.adapter.called('POST', 'lecturer/course-classes'), hasLength(1));
    },
  );

  testWidgets('Fresh role check denies mutation and preserves input', (
    tester,
  ) async {
    await open(tester);
    await fill(tester);
    h.adapter.json('GET', 'users/me', {'user_id': 7, 'role': 'STUDENT'});
    await submit(tester);
    expect(h.adapter.called('POST', 'lecturer/course-classes'), isEmpty);
    expect(find.text('Thành công'), findsNothing);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '171146',
    );
  });

  testWidgets('An existing active class blocks duplicate creation', (
    tester,
  ) async {
    classes.add(classRecord());
    await open(tester);
    await fill(tester);
    await submit(tester);
    expect(find.text('Mã lớp đã tồn tại.'), findsOneWidget);
    expect(h.adapter.called('POST', 'lecturer/course-classes'), isEmpty);
  });

  for (final notFound in [0, 1]) {
    testWidgets(
      'Enrollment message is short and distinguishes missing students ($notFound)',
      (tester) async {
        h.adapter.json(
          'GET',
          'lecturer/course-classes/100/students',
          <Object>[],
        );
        h.adapter.json('GET', 'lecturer/sessions/reviewable', {
          'items': [],
          'pagination': {'has_next': false, 'after': null},
        });
        h.adapter.json('POST', 'lecturer/course-classes/100/students', {
          'total_enrolled': notFound == 0 ? 1 : 0,
          'already_enrolled_count': 0,
          'not_found_count': notFound,
          'not_found_codes': notFound == 0 ? [] : ['20230023'],
        });
        await tester.pumpWidget(
          MaterialApp(
            home: ClassDetailScreen(
              repository: repo,
              courseClass: classRecord(),
            ),
          ),
        );
        await settleReads(tester);
        await tester.tap(find.text('Thêm sinh viên bằng MSSV'));
        await settleReads(tester);
        await tester.enterText(find.byType(TextField), '20230023');
        await tester.tap(find.text('Thêm vào lớp'));
        await settleReads(tester);
        expect(
          find.text(
            notFound == 0
                ? 'Thành công'
                : 'Có MSSV không tìm thấy. Kiểm tra lại danh sách.',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('Đã thêm:'), findsNothing);
        expect(
          bodyOf(
            h.adapter
                .called('POST', 'lecturer/course-classes/100/students')
                .single,
          ),
          {
            'student_codes': ['20230023'],
          },
        );
      },
    );
  }
}
