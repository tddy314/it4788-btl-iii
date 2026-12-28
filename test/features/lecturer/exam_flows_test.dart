import 'package:it4788_btl/core/widgets/sqb_select.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:it4788_btl/features/lecturer/exams_screen.dart';
import 'package:it4788_btl/features/lecturer/lecturer_repository.dart';
import 'package:it4788_btl/features/lecturer/ai_refinement_screen.dart';
import 'package:it4788_btl/features/relationships/social_state.dart';

import '../question_bank/qb_fakes.dart';
import 'lecturer_test.dart' show settleReads, question, detail;

void main() {
  testWidgets(
    'Generate exam uses selected assignment, finite ratios, preserves uncertain request across reopening',
    (tester) async {
      final h = QbHarness();
      await h.signIn();
      final social = SocialChanges(h.session);
      final repo = LecturerRepository(h.dependencies, social.lease());
      h.adapter.json('GET', 'users/me', {'user_id': 7, 'role': 'LECTURER'});
      h.adapter.json('GET', 'lecturer/course-classes/my-classes', [
        {
          'course_class_id': 100,
          'subject_id': 10,
          'subject_name': 'Mạng máy tính',
          'class_code': '123',
          'semester_name': '20261',
          'active_semester': true,
        },
      ]);
      h.adapter.json('GET', 'lecturer/exams/question-bank/10/summary', {
        'subject_id': 10,
        'total_questions': 30,
      });
      h.adapter.on('POST', 'lecturer/exams/generate', (r) async => timeout(r));
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpWidget(
        MaterialApp(home: GenerateExamScreen(repository: repo)),
      );
      await settleReads(tester);
      await tester.tap(find.byType(SqbSelect<int>));
      await settleReads(tester);
      await tester.tap(find.text('Mạng máy tính').last);
      await settleReads(tester);
      await tester.tap(find.byType(CheckboxListTile));
      await settleReads(tester);
      await tester.ensureVisible(find.text('Tạo đề từ ngân hàng'));
      await tester.tap(find.text('Tạo đề từ ngân hàng'));
      await settleReads(tester);
      final body = bodyOf(
        h.adapter.called('POST', 'lecturer/exams/generate').single,
      );
      expect(body['subject_id'], 10);
      expect(body['class_ids'], [100]);
      expect(body['question_count'], 20);
      expect(body['difficulty_distribution'], {
        'easy': 0.3,
        'medium': 0.5,
        'hard': 0.2,
        'unclassified': 0.0,
      });
      expect(
        (await h.drafts.read(
          userId: '7',
          name: 'lecturer/generate-exam',
        ))!['uncertain'],
        isTrue,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        MaterialApp(home: GenerateExamScreen(repository: repo)),
      );
      await settleReads(tester);
      expect(
        find.textContaining('Yêu cầu trước chưa rõ kết quả'),
        findsOneWidget,
      );
      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Tạo đề từ ngân hàng'),
      );
      expect(button.onPressed, isNull);
      expect(h.adapter.called('POST', 'lecturer/exams/generate'), hasLength(1));
      await tester.pumpWidget(const SizedBox());
      repo.dispose();
      social.dispose();
      h.dependencies.dispose();
    },
  );
  testWidgets(
    'Export obtains a fresh signed URL and opens document without embedding credentials',
    (tester) async {
      final h = QbHarness();
      await h.signIn();
      final social = SocialChanges(h.session);
      final repo = LecturerRepository(h.dependencies, social.lease());
      h.adapter.json('GET', 'users/me', {'user_id': 7, 'role': 'LECTURER'});
      h.adapter.json('GET', 'lecturer/exams/5', {
        'exam_id': 5,
        'title': 'Đề giữa kỳ',
        'subject_name': 'Mạng máy tính',
        'question_count': 1,
        'questions': [question()],
      });
      h.adapter.json('GET', 'lecturer/exams/5/export', {
        'download_url': 'https://storage.example/exam.pdf?signature=valid',
      });
      MethodCall? call;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('sqb.lecturer_documents'),
        (c) async {
          call = c;
          return null;
        },
      );
      await tester.pumpWidget(
        MaterialApp(home: ExamDetailScreen(repository: repo, examId: 5)),
      );
      await settleReads(tester);
      await tester.ensureVisible(find.text('Mở / tải tài liệu'));
      await tester.tap(find.text('Mở / tải tài liệu'));
      await settleReads(tester);
      expect(call?.method, 'open');
      expect(call?.arguments, {
        'url': 'https://storage.example/exam.pdf?signature=valid',
      });
      final query = h.adapter
          .called('GET', 'lecturer/exams/5/export')
          .single
          .queryParameters;
      expect(query, {'format': 'pdf', 'include_answer_key': false});
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('sqb.lecturer_documents'),
        null,
      );
      await tester.pumpWidget(const SizedBox());
      repo.dispose();
      social.dispose();
      h.dependencies.dispose();
    },
  );
  testWidgets(
    'AI only applies after explicit audit acknowledgement and sends edit_log_id',
    (tester) async {
      final h = QbHarness();
      await h.signIn();
      final social = SocialChanges(h.session);
      final repo = LecturerRepository(h.dependencies, social.lease());
      h.adapter.json('GET', 'users/me', {'user_id': 7, 'role': 'LECTURER'});
      h.adapter.json('GET', 'lecturer/sessions/12', detail());
      h.adapter.json('POST', 'questions/105/ai-refine', {
        'edit_log_id': 300,
        'suggested_question': question(),
        'hallucination_audit': {
          'is_hallucinated': true,
          'violations': [
            {
              'detail': 'Cần xác minh kiến thức',
              'type': 'CONTRADICTION',
              'severity': 'HIGH',
            },
          ],
        },
      });
      h.adapter.json('POST', 'questions/105/ai-apply', {
        'question_id': 105,
        'status': 'APPLIED',
      });
      await tester.pumpWidget(
        MaterialApp(
          home: AiRefinementScreen(
            repository: repo,
            sessionId: 12,
            question: question(),
          ),
        ),
      );
      await settleReads(tester);
      await tester.enterText(find.byType(TextField), 'Viết rõ hơn');
      await tester.tap(find.text('Yêu cầu AI chỉnh sửa'));
      await settleReads(tester);
      expect(
        find.text('Cảnh báo: hệ thống phát hiện nội dung có thể sai.'),
        findsOneWidget,
      );
      expect(find.text('Cần xác minh kiến thức'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Áp dụng'),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await settleReads(tester);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Áp dụng'))
            .onPressed,
        isNull,
      );
      await tester.ensureVisible(find.byType(CheckboxListTile));
      await tester.tap(find.byType(CheckboxListTile));
      await settleReads(tester);
      await tester.ensureVisible(find.text('Áp dụng'));
      await tester.tap(find.text('Áp dụng'));
      await settleReads(tester);
      expect(
        bodyOf(h.adapter.called('POST', 'questions/105/ai-apply').single),
        {'edit_log_id': 300, 'approve': true, 'audit_acknowledged': true},
      );
      await tester.pumpWidget(const SizedBox());
      repo.dispose();
      social.dispose();
      h.dependencies.dispose();
    },
  );
}
