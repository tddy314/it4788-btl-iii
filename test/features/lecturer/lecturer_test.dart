import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:it4788_btl/app/app_scope.dart';
import 'package:it4788_btl/core/errors/app_failure.dart';
import 'package:it4788_btl/core/network/connection_monitor.dart';
import 'package:it4788_btl/features/lecturer/academic_workspace.dart';
import 'package:it4788_btl/features/lecturer/lecturer_repository.dart';
import 'package:it4788_btl/features/lecturer/lecturer_resource.dart';
import 'package:it4788_btl/features/lecturer/lecture_video_service.dart';
import 'package:it4788_btl/features/lecturer/review_screen.dart';
import 'package:it4788_btl/features/lecturer/question_editor.dart';
import 'package:it4788_btl/features/profile/profile_screen.dart';
import 'package:it4788_btl/features/relationships/social_scope.dart';
import 'package:it4788_btl/features/relationships/social_state.dart';

import '../question_bank/qb_fakes.dart';

Record question({String status = 'PENDING'}) => {
  'question_id': 105,
  'content': 'HTTP dùng để làm gì?',
  'status': status,
  'difficulty': 'EASY',
  'explanation': 'Truyền tải tài nguyên.',
  'source': 'AI_GENERATED',
  'options': [
    {'key': 'A', 'text': 'Truyền tải tài nguyên', 'is_correct': true},
    {'key': 'B', 'text': 'Biên dịch chương trình', 'is_correct': false},
  ],
};
Record detail({String state = 'REVIEWING', String status = 'PENDING'}) => {
  'subject_id': 10,
  'session_status': state,
  'items': [question(status: status)],
  'duplicate_warnings': [],
};
Record page(List<Record> items, {int? after}) => {
  'items': items,
  'pagination': {'has_next': after != null, 'after': after, 'has_prev': false},
};

Future<void> settleReads(WidgetTester tester) async {
  // API/loading states deliberately have no animation to keep pumping frames.
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.pumpAndSettle();
}

void main() {
  late QbHarness h;
  late SocialChanges social;
  late LecturerRepository repo;
  setUp(() async {
    h = QbHarness();
    await h.signIn();
    social = SocialChanges(h.session);
    repo = LecturerRepository(h.dependencies, social.lease());
    h.adapter.json('GET', 'users/me', {'user_id': 7, 'role': 'LECTURER'});
    h.adapter.json('GET', 'lecturer/sessions/12', detail());
    h.adapter.json(
      'GET',
      'lecturer/sessions/reviewable',
      page([
        {
          'session_id': 12,
          'title': 'Đề xuất HTTP',
          'topic': 'Mạng máy tính',
          'class_code': '123',
          'status': 'PENDING',
        },
      ]),
    );
  });
  tearDown(() {
    repo.dispose();
    social.dispose();
    h.dependencies.dispose();
  });
  Widget app(Widget child) => AppScope(
    dependencies: h.dependencies,
    child: SocialScope(
      changes: social,
      child: MaterialApp(home: Scaffold(body: child)),
    ),
  );

  testWidgets(
    'Lecturer workspace opened from profile has a back button returning to profile',
    (tester) async {
      await tester.pumpWidget(
        app(ProfileScreen(changes: social, embedded: true)),
      );
      await settleReads(tester);
      await tester.tap(find.text('Xem thông tin'));
      await settleReads(tester);
      final entry = find.widgetWithText(ListTile, 'Không gian giảng viên');
      await tester.scrollUntilVisible(
        entry,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(entry);
      await settleReads(tester);
      expect(find.byTooltip('Quay lại'), findsOneWidget);
      expect(find.byType(AcademicWorkspace), findsOneWidget);
      await tester.tap(find.byTooltip('Quay lại'));
      await settleReads(tester);
      expect(find.byType(AcademicWorkspace), findsNothing);
      expect(find.text('Thông tin hồ sơ'), findsOneWidget);
      await tester.pageBack();
      await settleReads(tester);
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(h.adapter.requests.where((r) => r.method != 'GET'), isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Existing lecturer session resolves server role and opens assigned review queue',
    (tester) async {
      await tester.pumpWidget(app(const AcademicWorkspace()));
      await settleReads(tester);
      expect(find.text('Không gian giảng viên'), findsOneWidget);
      expect(find.text('Đề xuất HTTP'), findsOneWidget);
      expect(find.text('Đề xuất của tôi'), findsNothing);
      await tester.tap(find.text('Đề xuất HTTP'));
      await settleReads(tester);
      expect(find.text('Giữ câu hỏi'), findsOneWidget);
      expect(find.textContaining('AI_GENERATED'), findsNothing);
      expect(h.adapter.requests.where((r) => r.method != 'GET'), isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'Student cannot see lecturer controls; unknown role is not treated as student',
    (tester) async {
      h.adapter.json('GET', 'users/me', {'user_id': 7, 'role': 'UNKNOWN'});
      await tester.pumpWidget(app(const AcademicWorkspace()));
      await settleReads(tester);
      expect(find.text('Không gian giảng viên'), findsNothing);
      expect(find.text('Đề xuất của tôi'), findsNothing);
      expect(
        find.textContaining('Dữ liệu trả về không hợp lệ'),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
  test(
    'Approval uses documented body and is reconciled after lost response',
    () async {
      h.adapter.on('POST', 'lecturer/sessions/approve', (options) async {
        h.adapter.json(
          'GET',
          'lecturer/sessions/12',
          detail(status: 'APPROVED'),
        );
        timeout(options);
      });
      await expectLater(
        repo.decide(12, 105, approve: true),
        throwsA(isA<AppFailure>()),
      );
      await repo.decide(12, 105, approve: true);
      final requests = h.adapter.called('POST', 'lecturer/sessions/approve');
      expect(requests, hasLength(1));
      expect(bodyOf(requests.single), {
        'question_ids': [105],
      });
    },
  );
  test('Resolved session prevents approval/edit/complete replay', () async {
    h.adapter.json('GET', 'lecturer/sessions/12', detail(state: 'RESOLVED'));
    await expectLater(
      repo.decide(12, 105, approve: true),
      throwsA(isA<AppFailure>()),
    );
    await expectLater(
      repo.edit(12, 105, question()),
      throwsA(isA<AppFailure>()),
    );
    await repo.complete(12);
    expect(h.adapter.requests.where((r) => r.method != 'GET'), isEmpty);
  });
  for (final refreshFails in [false, true]) {
    testWidgets(
      'Saved approval cannot be repeated (refreshFails=$refreshFails)',
      (tester) async {
        h.adapter.on('POST', 'lecturer/sessions/approve', (_) async {
          if (refreshFails) {
            h.adapter.json('GET', 'lecturer/sessions/12', null, status: 500);
          } else {
            h.adapter.json(
              'GET',
              'lecturer/sessions/12',
              detail(status: 'APPROVED'),
            );
          }
          return envelope(null);
        });
        await tester.pumpWidget(
          app(
            ReviewScreen(
              repository: repo,
              sessionId: 12,
              title: 'Duyệt đề xuất',
            ),
          ),
        );
        await settleReads(tester);
        await tester.tap(find.text('Giữ câu hỏi'));
        await settleReads(tester);
        expect(find.text('Thành công'), findsOneWidget);
        final saved = find.widgetWithText(FilledButton, 'Đã giữ');
        expect(tester.widget<FilledButton>(saved).onPressed, isNull);
        expect(
          tester
              .widget<OutlinedButton>(
                find.widgetWithText(OutlinedButton, 'Loại'),
              )
              .onPressed,
          isNotNull,
        );
        await tester.tap(saved);
        await settleReads(tester);
        expect(
          h.adapter.called('POST', 'lecturer/sessions/approve'),
          hasLength(1),
        );
        expect(find.textContaining('Máy chủ đã xác nhận'), findsNothing);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets('Rejection dialog displays the selected reason', (tester) async {
    await tester.pumpWidget(
      app(
        ReviewScreen(repository: repo, sessionId: 12, title: 'Duyệt đề xuất'),
      ),
    );
    await settleReads(tester);
    await tester.tap(find.text('Loại'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Khác'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sai đáp án'));
    await tester.pumpAndSettle();
    expect(find.text('Sai đáp án'), findsOneWidget);
    expect(find.text('Khác'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Completed review stays locked when refresh fails', (
    tester,
  ) async {
    h.adapter.on('POST', 'lecturer/sessions/12/complete-review', (_) async {
      var reads = 0;
      h.adapter.on('GET', 'lecturer/sessions/12', (_) async {
        if (reads++ == 0) return envelope(detail(state: 'RESOLVED'));
        return envelope(null, status: 500);
      });
      return envelope(null);
    });
    await tester.pumpWidget(
      app(
        ReviewScreen(repository: repo, sessionId: 12, title: 'Duyệt đề xuất'),
      ),
    );
    await settleReads(tester);
    await tester.ensureVisible(find.text('Chốt kết quả duyệt'));
    await tester.tap(find.text('Chốt kết quả duyệt'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chốt phiên'));
    await settleReads(tester);
    expect(find.text('Thành công'), findsOneWidget);
    expect(find.text('Phiên đã chốt · Chỉ xem'), findsOneWidget);
    expect(find.text('Chốt kết quả duyệt'), findsNothing);
    expect(
      h.adapter.called('POST', 'lecturer/sessions/12/complete-review'),
      hasLength(1),
    );
    await tester.pumpWidget(const SizedBox());
  });
  test(
    'Complete requires RESOLVED and reconciles without repeating POST',
    () async {
      h.adapter.json('POST', 'lecturer/sessions/12/complete-review', null);
      await expectLater(repo.complete(12), throwsA(isA<AppFailure>()));
      h.adapter.json('GET', 'lecturer/sessions/12', detail(state: 'RESOLVED'));
      await repo.complete(12);
      expect(
        h.adapter.called('POST', 'lecturer/sessions/12/complete-review'),
        hasLength(1),
      );
    },
  );
  test(
    'Validation happens before checking network or sending requests',
    () async {
      h.connection.change(ConnectionStatus.offline);
      await expectLater(
        repo.decide(12, 105, approve: false, reason: '  '),
        throwsA(isA<AppFailure>()),
      );
      await expectLater(
        repo.edit(12, 105, {'content': '', 'options': []}),
        throwsA(isA<AppFailure>()),
      );
      expect(h.adapter.requests, isEmpty);
    },
  );
  test('Student role does not authorize lecturer writes', () async {
    h.adapter.json('GET', 'users/me', {'user_id': 7, 'role': 'STUDENT'});
    await expectLater(
      repo.decide(12, 105, approve: true),
      throwsA(
        isA<AppFailure>().having((e) => e.kind, 'kind', FailureKind.forbidden),
      ),
    );
    expect(h.adapter.called('POST', 'lecturer/sessions/approve'), isEmpty);
  });
  test(
    'Account switch cancels pending lecturer request and rejects late result',
    () async {
      final response = Completer<ResponseBody>();
      h.adapter.on('GET', 'lecturer/sessions/12', (_) => response.future);
      final pending = expectLater(repo.review(12), throwsA(isA<AppFailure>()));
      await Future<void>.delayed(Duration.zero);
      await h.session.clear();
      await h.signIn('8');
      response.complete(envelope(detail()));
      await pending;
      expect(repo.lease.active, isFalse);
    },
  );
  testWidgets(
    'Offline refresh preserves encrypted lecturer data; 403 removes cached content',
    (tester) async {
      final controller = LecturerResourceController();
      await tester.pumpWidget(
        app(
          LecturerResource(
            repository: repo,
            controller: controller,
            path: 'lecturer/sessions/reviewable',
            paged: true,
            builder: (context, value, refresh) => ListView(
              children: [
                for (final item in lecturerItems(
                  lecturerObject(value)['items'],
                ))
                  Text(item['title'] as String),
              ],
            ),
          ),
        ),
      );
      await settleReads(tester);
      expect(find.text('Đề xuất HTTP'), findsOneWidget);
      h.connection.change(ConnectionStatus.offline);
      final refreshOffline = controller.refresh!();
      await settleReads(tester);
      await refreshOffline;
      expect(find.text('Đề xuất HTTP'), findsOneWidget);
      expect(
        h.cacheStore.values.values.any((v) => v.contains('Đề xuất HTTP')),
        isFalse,
      );
      h.connection.change(ConnectionStatus.available);
      h.adapter.json('GET', 'lecturer/sessions/reviewable', null, status: 403);
      final refreshForbidden = controller.refresh!();
      await settleReads(tester);
      await refreshForbidden;
      expect(find.text('Đề xuất HTTP'), findsNothing);
      expect(
        await repo.cache.read(
          userId: '7',
          resource: 'lecturer/lecturer/sessions/reviewable',
        ),
        isNull,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'Editing persists text draft, saves contract and does not leak source field',
    (tester) async {
      h.adapter.json('PUT', 'lecturer/questions/105', {
        'question_id': 105,
        'status': 'PENDING',
      });
      await tester.pumpWidget(
        app(
          QuestionEditor(repository: repo, sessionId: 12, question: question()),
        ),
      );
      await settleReads(tester);
      await tester.enterText(
        find.byType(TextFormField).first,
        'Câu hỏi đã biên tập',
      );
      await settleReads(tester);
      final draft = await h.drafts.read(userId: '7', name: 'lecturer/edit/105');
      expect(draft!['content'], 'Câu hỏi đã biên tập');
      await tester.ensureVisible(find.text('Lưu chỉnh sửa'));
      await tester.tap(find.text('Lưu chỉnh sửa'));
      await settleReads(tester);
      final body = bodyOf(
        h.adapter.called('PUT', 'lecturer/questions/105').single,
      );
      expect(body['content'], 'Câu hỏi đã biên tập');
      expect(body.containsKey('source'), isFalse);
      expect(
        (body['options'] as List).where((o) => o['is_correct'] == true),
        hasLength(1),
      );
      expect(
        await h.drafts.read(userId: '7', name: 'lecturer/edit/105'),
        isNull,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'Resolved review only shows read-only questions, no action buttons',
    (tester) async {
      h.adapter.json(
        'GET',
        'lecturer/sessions/12',
        detail(state: 'RESOLVED', status: 'APPROVED'),
      );
      await tester.pumpWidget(
        app(ReviewScreen(repository: repo, sessionId: 12, title: 'Phiên')),
      );
      await settleReads(tester);
      expect(find.text('Phiên đã chốt · Chỉ xem'), findsOneWidget);
      expect(find.text('Giữ câu hỏi'), findsNothing);
      expect(find.text('Chốt kết quả duyệt'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
  test('Multipart resume skips server-confirmed parts and never forwards Bearer to storage', () async {
    final dir = Directory.systemTemp.createTempSync('sqb-lecture-test-');
    final file = File('${dir.path}/test.mp4');
    final bytes = Uint8List(30);
    bytes.setRange(4, 8, 'ftyp'.codeUnits);
    file.writeAsBytesSync(bytes);
    final storageAdapter = _StorageAdapter();
    final storage = Dio()..httpClientAdapter = storageAdapter;
    final service = LectureVideoService(repo, storage: storage);
    const root = 'lecturer/medias/lecture-uploads/uuid';
    h.adapter.json('GET', root, {
      'id': 'uuid',
      'part_size': 16,
      'uploaded_parts': [1],
    });
    h.adapter.json('POST', '$root/parts/2', {
      'upload_url': 'https://storage.example/part2?signature=ok',
    });
    h.adapter.json('POST', '$root/complete', {
      'type': 'VIDEO',
      'key': 'lecture/test',
      'url': 'https://media.example/video.mp4',
    });
    final media = await service.upload(
      id: 'uuid',
      file: file,
      name: 'test.mp4',
      progress: (_) {},
    );
    expect(media['type'], 'VIDEO');
    expect(h.adapter.called('POST', '$root/parts/1'), isEmpty);
    expect(storageAdapter.requests, hasLength(1));
    expect(
      storageAdapter.requests.single.headers.keys.map((k) => k.toLowerCase()),
      isNot(contains('authorization')),
    );
    expect(
      storageAdapter.requests.single.headers[Headers.contentLengthHeader],
      14,
    );
    service.dispose();
    await dir.delete(recursive: true);
  });
}

class _StorageAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    await requestStream?.drain<void>();
    return ResponseBody.fromString('', 200);
  }

  @override
  void close({bool force = false}) {}
}
