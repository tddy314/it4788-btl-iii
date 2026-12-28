import 'package:it4788_btl/core/widgets/sqb_select.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:it4788_btl/features/lecturer/exams_screen.dart';
import 'package:it4788_btl/features/lecturer/lecturer_repository.dart';
import 'package:it4788_btl/features/relationships/social_state.dart';

import '../question_bank/qb_fakes.dart';
import 'lecturer_test.dart' show settleReads;

void main() {
  testWidgets(
    'Recheck difficulty stock before generating; preserve form and allow corrected submission',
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
          'active_semester': true,
        },
      ]);
      var reads = 0;
      h.adapter.on('GET', 'lecturer/exams/question-bank/10/summary', (_) async {
        reads++;
        return envelope({
          'total_questions': 30,
          'statistic': {
            'easy_count': 10,
            'medium_count': reads == 1 ? 10 : 5,
            'hard_count': 10,
            'unclassified_count': 5,
          },
        });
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
      await tester.ensureVisible(find.text('Tạo đề từ ngân hàng'));
      await tester.tap(find.text('Tạo đề từ ngân hàng'));
      await settleReads(tester);
      expect(find.textContaining('Chỉ có 5 câu trung bình'), findsOneWidget);
      expect(h.adapter.called('POST', 'lecturer/exams/generate'), isEmpty);
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).at(1))
            .controller!
            .text,
        '20',
      );
      await tester.ensureVisible(find.byType(TextFormField).at(1));
      await tester.enterText(find.byType(TextFormField).at(1), '10');
      await tester.ensureVisible(find.text('Tạo đề từ ngân hàng'));
      await tester.tap(find.text('Tạo đề từ ngân hàng'));
      await settleReads(tester);
      expect(h.adapter.called('POST', 'lecturer/exams/generate'), hasLength(1));
      expect(
        bodyOf(
          h.adapter.called('POST', 'lecturer/exams/generate').single,
        )['question_count'],
        10,
      );
      await tester.pumpWidget(const SizedBox());
      repo.dispose();
      social.dispose();
      h.dependencies.dispose();
    },
  );
}
