import 'package:flutter/material.dart';
import 'package:it4788_btl/features/auth/device_session_check.dart';
import 'package:it4788_btl/features/auth/device_identity.dart';
import 'package:it4788_btl/core/storage/session_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:it4788_btl/app/app_scope.dart';
import 'package:it4788_btl/core/errors/app_failure.dart';
import 'package:it4788_btl/features/badges/badges_screen.dart';
import 'package:it4788_btl/features/lecturer/lecturer_repository.dart';
import 'package:it4788_btl/features/notifications/data/notification_repository.dart';
import 'package:it4788_btl/features/question_bank/question_statistics_screen.dart';
import 'package:it4788_btl/features/relationships/social_state.dart';
import 'package:it4788_btl/features/settings/presentation/devices_screen.dart';

import 'lecturer/lecturer_test.dart' show settleReads;
import 'question_bank/qb_fakes.dart';

void main() {
  late QbHarness harness;

  setUp(() async {
    harness = QbHarness();
    await harness.signIn();
  });
  tearDown(() => harness.dependencies.dispose());

  Widget app(Widget page) => AppScope(
    dependencies: harness.dependencies,
    child: MaterialApp(home: page),
  );

  testWidgets('Statistics uses the server rate and includes rating zero', (
    tester,
  ) async {
    harness.adapter.json('GET', 'questions/18/statistics', {
      'total_answer': 8,
      'correct_rate': .875,
      'option_distribution': {'A': 7, 'B': 1},
      'rating_summary': {
        'avg_rating': 0,
        'total_ratings': 1,
        'distribution': {'0': 1},
      },
    });
    await tester.pumpWidget(
      app(const QuestionStatisticsScreen(questionId: 18)),
    );
    await settleReads(tester);
    expect(find.text('Trả lời đúng · 87.5%'), findsOneWidget);
    expect(find.text('0/4 · 1 lượt'), findsOneWidget);
  });

  testWidgets('Own badges open the matching badge detail', (tester) async {
    const badge = {'badge_id': 12, 'name': 'Ong chăm chỉ', 'active': false};
    harness.adapter.json('GET', 'badges/me', [badge]);
    harness.adapter.json('GET', 'badges/12', {
      ...badge,
      'total_earned_users': 40,
    });
    await tester.pumpWidget(app(const BadgesScreen.collection()));
    await settleReads(tester);
    await tester.tap(find.text('Ong chăm chỉ'));
    await settleReads(tester);
    expect(find.text('40 người đã đạt'), findsOneWidget);
    expect(find.text('Đã ngừng trao'), findsOneWidget);
    expect(harness.adapter.called('GET', 'badges/12'), hasLength(1));
  });

  test(
    'Notification detail reads confirmed questions and rejects a different ID',
    () async {
      final repository = NotificationRepository(
        api: harness.api,
        cache: harness.cache,
        privateStore: harness.drafts,
      );
      const notification = {
        'notification_id': 19,
        'type': 'GAME5_SEMESTER_RECAP',
        'metadata': {
          'confirmed_questions': [
            {
              'subject_name': 'Mạng máy tính',
              'question_snippet': 'TCP là gì?',
              'points': 2.5,
            },
          ],
        },
      };
      harness.adapter.json('GET', 'notifications/19', notification);
      harness.adapter.json('GET', 'notifications/20', notification);
      final detail = await repository.fetchDetail('19');
      expect(detail.confirmedQuestions.single.points, 2.5);
      await expectLater(
        repository.fetchDetail('20'),
        throwsA(AppFailure.invalidData),
      );
      await expectLater(
        repository.fetchDetail('local:19'),
        throwsA(AppFailure.invalidData),
      );
      expect(harness.adapter.requests, hasLength(2));
    },
  );

  test('Only verified device removals or explicit inactive records invalidate a session', () {
    bool? check(List rows, {bool known = true}) => DeviceSessionCheck.evaluate(
      {'devices': rows},
      'a',
      previouslySeen: known,
    );
    expect(check([], known: false), isNull);
    expect(check([]), false);
    expect(
      check([
        {'device_id': 'a', 'is_active': true},
      ]),
      true,
    );
    expect(
      check([
        {'device_id': 'a', 'is_active': false},
      ]),
      false,
    );
    expect(check([{}]), isNull);
  });
  for (final stale in [true, false]) {
    testWidgets('Remove active device checks logout first, stale=$stale', (
      tester,
    ) async {
      var active = true, removed = false;
      harness.adapter.on(
        'GET',
        'devices',
        (_) async => envelope({
          'devices': [
            if (!removed)
              {
                'device_id': 'other',
                'is_current_device': false,
                'is_active': active,
              },
          ],
        }),
      );
      harness.adapter.on('POST', 'devices/other/logout', (_) async {
        active = stale;
        return envelope(null);
      });
      harness.adapter.on('DELETE', 'devices/other', (_) async {
        expect(active, false);
        removed = true;
        return envelope(null);
      });
      await tester.pumpWidget(app(const DevicesScreen()));
      await settleReads(tester);
      await tester.tap(find.byTooltip('Thao tác thiết bị'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xóa thiết bị'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Xóa thiết bị'));
      await settleReads(tester);
      expect(
        harness.adapter.called('POST', 'devices/other/logout'),
        hasLength(1),
      );
      expect(
        harness.adapter.called('DELETE', 'devices/other'),
        hasLength(stale ? 0 : 1),
      );
      expect(removed, !stale);
    });
  }
  for (final deleted in [true, false]) {
    test(
      'Native session clears after server ${deleted ? 'deletion' : 'logout'}',
      () async {
        await harness.session.save(
          const SessionTokens(
            userId: '7',
            accessToken: 'test',
            refreshToken: 'test',
            nativeAuth: true,
          ),
        );
        final identity = DeviceIdentity(harness.draftStore);
        final id = await identity.getId();
        final monitor = DeviceSessionCheck(harness.api, identity);
        addTearDown(monitor.dispose);
        var active = true;
        harness.adapter.on(
          'GET',
          'devices',
          (_) async => envelope({
            'devices': [
              if (active || !deleted) {'device_id': id, 'is_active': active},
            ],
          }),
        );
        await monitor.check();
        expect(harness.session.hasSession, true);
        active = false;
        await monitor.check();
        expect(harness.session.hasSession, false);
      },
    );
  }
  testWidgets(
    'Device logout reconciles a timeout without replaying the write',
    (tester) async {
      var active = true;
      harness.adapter.on(
        'GET',
        'devices',
        (_) async => envelope({
          'devices': [
            {
              'device_id': 'this',
              'device_name': 'Máy này',
              'is_current_device': true,
            },
            {
              'device_id': 'other',
              'device_name': 'Máy khác',
              'is_current_device': false,
              'is_active': active,
            },
          ],
        }),
      );
      harness.adapter.on('POST', 'devices/other/logout', (request) async {
        active = false;
        timeout(request);
      });
      await tester.pumpWidget(app(const DevicesScreen()));
      await settleReads(tester);
      expect(find.byTooltip('Thao tác thiết bị'), findsOneWidget);
      await tester.tap(find.byTooltip('Thao tác thiết bị'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đăng xuất thiết bị'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Đăng xuất thiết bị'));
      await settleReads(tester);
      expect(find.text('Đã đăng xuất'), findsOneWidget);
      expect(
        harness.adapter.called('POST', 'devices/other/logout'),
        hasLength(1),
      );
    },
  );

  test(
    'Lecturer duplicate retry checks the latest capability before sending',
    () async {
      final changes = SocialChanges(harness.session);
      final repository = LecturerRepository(
        harness.dependencies,
        changes.lease(),
      );
      addTearDown(() {
        repository.dispose();
        changes.dispose();
      });
      harness.adapter.json('GET', 'users/me', {
        'user_id': 7,
        'role': 'LECTURER',
      });
      var allowed = true;
      harness.adapter.on(
        'GET',
        'lecturer/sessions/51',
        (_) async => envelope({
          'session_status': 'REVIEWING',
          'items': [
            {
              'question_id': 25,
              'status': 'PENDING',
              'options': [],
              'can_retry_duplicate_check': allowed,
            },
          ],
        }),
      );
      const retry = 'lecturer/questions/25/retry-duplicate-check';
      harness.adapter.on('POST', retry, (_) async {
        allowed = false;
        return envelope(null);
      });
      await repository.retryDuplicateCheck(51, 25);
      await expectLater(
        repository.retryDuplicateCheck(51, 25),
        throwsA(isA<AppFailure>()),
      );
      expect(harness.adapter.called('POST', retry), hasLength(1));
    },
  );

  test(
    'Topic edits send the loaded version and surface stale updates',
    () async {
      final changes = SocialChanges(harness.session);
      final repository = LecturerRepository(
        harness.dependencies,
        changes.lease(),
      );
      addTearDown(() {
        repository.dispose();
        changes.dispose();
      });
      harness.adapter.json('GET', 'users/me', {
        'user_id': 7,
        'role': 'LECTURER',
      });
      const path = 'lecturer/subjects/10/topics/8';
      harness.adapter.on('PUT', path, (request) async {
        expect(bodyOf(request), {
          'name': 'Vận chuyển',
          'version': 2,
          'active': false,
        });
        return envelope(null, status: 412);
      });
      await expectLater(
        repository.saveTopic(
          10,
          name: ' Vận chuyển ',
          active: false,
          previous: {'id': 8, 'version': 2},
        ),
        throwsA(
          isA<AppFailure>().having(
            (error) => error.message,
            'message',
            contains('phiên bản mới'),
          ),
        ),
      );
      expect(harness.adapter.called('PUT', path), hasLength(1));
    },
  );

  test('An unchanged question sends PUT when only its topic changes', () async {
    final changes = SocialChanges(harness.session);
    final repository = LecturerRepository(
      harness.dependencies,
      changes.lease(),
    );
    addTearDown(() {
      repository.dispose();
      changes.dispose();
    });
    const content = {
      'content': 'TCP là gì?',
      'explanation': 'TCP là một giao thức tầng vận chuyển.',
      'difficulty': 'EASY',
      'options': [
        {'key': 'A', 'text': 'Giao thức', 'is_correct': true},
        {'key': 'B', 'text': 'Thiết bị', 'is_correct': false},
      ],
    };
    harness.adapter.json('GET', 'users/me', {'user_id': 7, 'role': 'LECTURER'});
    harness.adapter.json('GET', 'lecturer/sessions/51', {
      'session_status': 'REVIEWING',
      'items': [
        {...content, 'question_id': 25, 'topic_id': 5},
      ],
    });
    const path = 'lecturer/questions/25';
    harness.adapter.on('PUT', path, (request) async {
      expect(bodyOf(request), {...content, 'topic_id': 8});
      return envelope(null);
    });
    await repository.edit(51, 25, {...content, 'topic_id': 8});
    expect(harness.adapter.called('PUT', path), hasLength(1));
  });
}
