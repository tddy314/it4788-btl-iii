import 'package:it4788_btl/core/widgets/sqb_select.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:it4788_btl/app/app_scope.dart';
import 'package:it4788_btl/features/lecturer/academic_workspace.dart';
import 'package:it4788_btl/features/question_bank/question_bank_routes.dart';
import 'package:it4788_btl/features/question_bank/practice_screen.dart';
import 'package:it4788_btl/features/relationships/social_scope.dart';
import 'package:it4788_btl/features/relationships/social_state.dart';

import '../question_bank/qb_fakes.dart';
import 'lecturer_test.dart' show settleReads;

void main() {
  testWidgets(
    'Lecturer can browse subject catalog and open question contents without writes',
    (tester) async {
      final h = QbHarness();
      await h.signIn();
      final social = SocialChanges(h.session);
      h.adapter.json('GET', 'users/me', {'user_id': 7, 'role': 'LECTURER'});
      h.adapter.json(
        'GET',
        'lecturer/sessions/reviewable',
        page([], key: 'items'),
      );
      h.adapter.json('GET', 'subjects', [
        {'subject_id': 10, 'code': 'IT4788', 'name': 'Đa nền tảng'},
      ]);
      h.adapter.json(
        'GET',
        'sessions/practice-catalog',
        page([
          {
            'session_id': 8,
            'title': 'Ôn tập đa nền tảng',
            'subject_name': 'Đa nền tảng',
            'question_counts': 1,
          },
        ]),
      );
      h.adapter.json(
        'GET',
        'sessions/8/questions',
        practiceJson(8, [practiceQuestionJson(81)]),
      );
      await tester.pumpWidget(
        AppScope(
          dependencies: h.dependencies,
          child: SocialScope(
            changes: social,
            child: MaterialApp(
              routes: QuestionBankRoutes.routes,
              home: const Scaffold(body: AcademicWorkspace()),
            ),
          ),
        ),
      );
      await settleReads(tester);
      await tester.tap(find.text('Câu hỏi theo môn'));
      await settleReads(tester);
      expect(find.text('Ôn tập đa nền tảng'), findsOneWidget);
      await tester.tap(find.byType(SqbSelect<int?>));
      await settleReads(tester);
      await tester.tap(find.textContaining('IT4788').last);
      await settleReads(tester);
      expect(
        h.adapter
            .called('GET', 'sessions/practice-catalog')
            .last
            .queryParameters['subject_id'],
        10,
      );
      await tester.tap(find.text('Ôn tập đa nền tảng'));
      await settleReads(tester);
      expect(find.byType(PracticeScreen), findsOneWidget);
      expect(h.adapter.called('GET', 'sessions/8/questions'), hasLength(1));
      expect(h.adapter.requests.where((r) => r.method != 'GET'), isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      social.dispose();
      h.dependencies.dispose();
    },
  );
}
