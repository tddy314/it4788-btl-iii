import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:it4788_btl/app/app_dependencies.dart';
import 'package:it4788_btl/app/app_scope.dart';
import 'package:it4788_btl/core/config/app_config.dart';
import 'package:it4788_btl/core/errors/app_failure.dart';
import 'package:it4788_btl/core/storage/draft_store.dart';
import 'package:it4788_btl/core/storage/json_cache.dart';
import 'package:it4788_btl/core/storage/session_store.dart';
import 'package:it4788_btl/core/network/api_client.dart';
import 'package:it4788_btl/core/network/connection_monitor.dart';
import 'package:it4788_btl/features/games/game_repository.dart';
import 'package:it4788_btl/features/games/games_screen.dart';
import 'package:it4788_btl/features/games/prediction_screen.dart';

import '../support/fakes.dart';
import 'auth/auth_test.dart' show AuthAdapter, response;
import 'posts/posts_test.dart' show testSession;

void main() {
  late GameRepository repo;
  late AuthAdapter adapter;
  late FakeConnection connection;
  setUp(() async {
    final session = SessionStore(MemoryStore());
    await session.save(testSession);
    connection = FakeConnection();
    adapter = AuthAdapter();
    final config = AppConfig();
    repo = GameRepository(
      AppDependencies(
        session: session,
        config: config,
        connection: connection,
        cache: JsonCache(MemoryStore()),
        drafts: DraftStore(MemoryStore()),
        api: ApiClient(
          dio: Dio()..httpClientAdapter = adapter,
          session: session,
          config: config,
          connection: connection,
        ),
      ),
    );
  });
  tearDown(() => repo.d.dispose());
  test('offline and old sessions cannot post', () async {
    connection.change(ConnectionStatus.offline);
    expect(repo.checkIn, throwsA(isA<AppFailure>()));
    connection.change(ConnectionStatus.available);
    await repo.d.session.clear();
    await repo.d.session.save(testSession);
    expect(repo.checkIn, throwsA(isA<AppFailure>()));
    expect(adapter.requests, isEmpty);
  });
  test('confidence distinguishes insufficient ratings', () {
    expect(
      gameResult({
        'status': 'RESOLVED',
        'is_correct': false,
        'actual_data': {'outcome': 'INSUFFICIENT_RATINGS'},
      }),
      'Chưa đủ đánh giá',
    );
    expect(
      gameResult({'status': 'PENDING', 'is_correct': false}),
      'Chờ kết quả',
    );
  });
  test('checks history across pages and ignores other games', () async {
    adapter.respond = (r) async => response(200, {
      'contents': [
        {
          'game_type': r.queryParameters['after'] == 12
              ? Challenge.ai.type
              : Challenge.approvals.type,
          'target_id': 3,
        },
      ],
      'pagination': {'has_next': true, 'after': 12},
    });
    expect(await repo.submitted(Challenge.ai, 3), isTrue);
    expect(adapter.requests.length, 2);
    await expectLater(
      repo.submitted(Challenge.ai, 4),
      throwsA(isA<AppFailure>()),
    );
  });
  testWidgets('check in confirms streak once and loads ranking', (t) async {
    adapter.respond = (r) async => response(200, switch (r.path) {
      'users/me' => {'user_id': testSession.userId, 'role': 'STUDENT'},
      'games/check-in' =>
        r.method == 'POST'
            ? {'current_streak': 6, 'coin_earned': 1, 'current_coin_balance': 9}
            : {'current_streak': 5, 'has_checked_in_today': false},
      'games/leaderboard' => {
        'entries': [
          {'rank': 1, 'full_name': 'An', 'total_points': 9},
        ],
        'my_rank': {'rank': 1, 'total_points': 9},
        'pagination': {'has_next': false},
      },
      _ => {
        'contents': [],
        'pagination': {'has_next': false},
      },
    });
    await t.pumpWidget(MaterialApp(home: GamesScreen(repo)));
    await t.pumpAndSettle();
    await t.tap(find.text('Điểm danh'));
    await t.pumpAndSettle();
    expect(find.text('Đã điểm danh'), findsOneWidget);
    expect(find.text('06'), findsOneWidget);
    expect(adapter.requests.where((r) => r.method == 'POST'), hasLength(1));
    await t.tap(find.text('Xếp hạng'));
    await t.pumpAndSettle();
    expect(find.text('Hạng của bạn: 1'), findsOneWidget);
  });
  testWidgets('class validation, exact payload and lost write reconciliation', (
    t,
  ) async {
    bool played = false;
    adapter.respond = (r) async {
      if (r.method == 'POST') {
        played = true;
        throw DioException(
          requestOptions: r,
          type: DioExceptionType.receiveTimeout,
        );
      }
      return response(200, [
        {
          'course_class_id': 40,
          'class_code': 'ABC',
          'subject_name': 'Web',
          'already_predicted': played,
        },
      ]);
    };
    await t.pumpWidget(
      MaterialApp(home: PredictionScreen(repo, Challenge.participants)),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('ABC · Web'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '0');
    await t.tap(find.text('Gửi dự đoán'));
    await t.pumpAndSettle();
    expect(find.textContaining('1.000.000'), findsOneWidget);
    await t.enterText(find.byType(TextField), '38');
    await t.tap(find.text('Gửi dự đoán'));
    await t.pumpAndSettle();
    await t.tap(find.text('Xác nhận'));
    await t.pumpAndSettle();
    await t.tap(find.text('Kiểm tra lượt chơi'));
    await t.pumpAndSettle();
    expect(find.text('Đã ghi nhận dự đoán'), findsOneWidget);
    final request = adapter.requests.singleWhere((r) => r.method == 'POST');
    expect(request.path, 'games/prediction/participants');
    expect(request.data, {'course_class_id': 40, 'predicted_count': 38});
  });
  testWidgets('games opens proposal composer and hunter catalog', (t) async {
    t.view.physicalSize = const Size(430, 1800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    adapter.respond = (r) async => response(200, switch (r.path) {
      'users/me' => {'user_id': testSession.userId, 'role': 'STUDENT'},
      'games/check-in' => {'current_streak': 0, 'has_checked_in_today': true},
      'subjects' => [],
      _ => {
        'items': [],
        'has_more': false,
        'pagination': {'has_next': false},
      },
    });
    await t.pumpWidget(
      AppScope(
        dependencies: repo.d,
        child: MaterialApp(
          home: GamesScreen(repo),
          routes: {
            '/question-bank/compose': (_) =>
                Scaffold(appBar: AppBar(title: const Text('Soạn đề xuất'))),
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Mức độ yêu thích'));
    await t.pumpAndSettle();
    expect(find.text('Soạn đề xuất'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.text('Thợ săn lỗi'));
    await t.pumpAndSettle();
    expect(find.text('Phiếu đã gửi'), findsOneWidget);
    await t.tap(find.text('Bắt đầu săn lỗi'));
    await t.pumpAndSettle();
    expect(find.text('Chọn bộ câu hỏi'), findsOneWidget);
    expect(
      adapter.requests.any((r) => r.path == 'sessions/practice-catalog'),
      isTrue,
    );
    expect(adapter.requests.where((r) => r.method == 'POST'), isEmpty);
  });

  testWidgets('AI request errors are not a closed session', (t) async {
    adapter.respond = (r) async => response(400, null);
    await t.pumpWidget(MaterialApp(home: PredictionScreen(repo, Challenge.ai)));
    await t.pumpAndSettle();
    expect(find.text('Thử lại'), findsOneWidget);
    expect(find.textContaining('Chưa có phiên'), findsNothing);
  });

  test('AI session schedule follows server times', () {
    expect(
      aiSessionNotice({'start_time': '2099-01-01', 'end_time': '2099-01-02'}),
      startsWith('Mở lúc'),
    );
    expect(
      aiSessionNotice({'start_time': '2020-01-01', 'end_time': '2020-01-02'}),
      'Phiên đã kết thúc',
    );
  });

  testWidgets('no active game does not fabricate questions', (t) async {
    adapter.respond = (r) async => response(404, null);
    await t.pumpWidget(MaterialApp(home: PredictionScreen(repo, Challenge.ai)));
    await t.pumpAndSettle();

    expect(find.textContaining('Chưa có phiên'), findsOneWidget);
    expect(find.text('Thử lại'), findsNothing);
    expect(find.text('Kiểm tra phiên mới'), findsOneWidget);
    expect(find.byType(Checkbox), findsNothing);
  });
  for (final game in [Challenge.size, Challenge.ai, Challenge.approvals]) {
    testWidgets(
      '${game.name}: sends only selected target and values after confirmation',
      (t) async {
        t.view.physicalSize = const Size(430, 2100);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        adapter.respond = (r) async {
          if (r.method == 'POST') {
            return response(200, {
              'prediction_id': 999,
              'target_id': 21,
              'game_type': game.type,
              'status': 'PENDING',
            });
          }
          return response(200, switch (r.path) {
            'subjects' => [
              {'subject_id': 21, 'name': 'Web'},
            ],
            'games/prediction/active-session' => {
              'session_id': 21,
              'start_time': '2020-01-01T00:00:00Z',
              'end_time': '2099-01-01T00:00:00Z',
              'questions': [
                for (int i = 0; i < 7; i++)
                  {
                    'question_id': 30 + i,
                    'content': 'Nội dung $i',
                    'options': [
                      {'key': 'A', 'text': 'Đáp án'},
                    ],
                  },
              ],
            },
            'sessions/my-submissions/21' => {
              'session_id': 21,
              'status': 'PENDING',
              'title': 'Phiên thử',
              'questions': [
                {'question_id': 31, 'source': 'LLM'},
                {'question_id': 32, 'source': 'HOMO_SAPIENS'},
              ],
            },
            'games/my-predictions' => {
              'contents': [],
              'pagination': {'has_next': false},
            },
            _ => throw StateError(r.path),
          });
        };
        await t.pumpWidget(
          MaterialApp(
            routes: {
              '/question-bank/submission': (context) {
                expect(ModalRoute.of(context)!.settings.arguments, 21);
                return Scaffold(appBar: AppBar(title: const Text('Phiên 21')));
              },
            },
            home: PredictionScreen(
              repo,
              game,
              sessionId: game == Challenge.approvals ? 21 : null,
            ),
          ),
        );
        await t.pumpAndSettle();
        if (game == Challenge.size) {
          await t.tap(find.text('Web'));
          await t.pumpAndSettle();
          await t.enterText(find.byType(TextField), '256');
        } else if (game == Challenge.ai) {
          await t.tap(find.byType(Checkbox).at(2));
          await t.pumpAndSettle();
        } else {
          await t.enterText(find.byType(TextField).first, '2');
          await t.enterText(find.byType(TextField).last, '0');
          await t.tap(find.text('Xem lại phiên đề xuất'));
          await t.pumpAndSettle();
          expect(find.text('Phiên 21'), findsOneWidget);
          await t.pageBack();
          await t.pumpAndSettle();
          expect(find.text('2'), findsOneWidget);
          expect(find.text('0'), findsOneWidget);
          await t.tap(find.text('Gửi dự đoán'));
          await t.pumpAndSettle();
          expect(find.textContaining('giới hạn từng nhóm'), findsOneWidget);
          await t.enterText(find.byType(TextField).first, '1');
        }
        await t.tap(find.text('Gửi dự đoán'));
        await t.pumpAndSettle();
        expect(adapter.requests.where((r) => r.method == 'POST'), isEmpty);
        await t.tap(find.text('Xác nhận'));
        await t.pumpAndSettle();
        expect(find.text('Đã ghi nhận dự đoán'), findsOneWidget);
        final post = adapter.requests.singleWhere((r) => r.method == 'POST');
        expect(post.path, 'games/prediction/${game.endpoint}');
        expect(post.data, switch (game) {
          Challenge.ai => {
            'minigame_session_id': 21,
            'selected_llm_question_ids': [32],
          },
          Challenge.approvals => {
            'session_id': 21,
            'predicted_llm_count': 1,
            'predicted_human_count': 0,
          },
          _ => {'subject_id': 21, 'predicted_bank_size': 256},
        });
      },
    );
  }
  testWidgets('role denied does not submit or load student data', (t) async {
    adapter.respond = (r) async =>
        response(200, {'user_id': testSession.userId, 'role': 'LECTURER'});
    await t.pumpWidget(MaterialApp(home: GamesScreen(repo)));
    await t.pumpAndSettle();
    expect(find.text('Trò chơi dành cho sinh viên.'), findsOneWidget);
    expect(adapter.requests.single.path, 'users/me');
  });
  testWidgets('check-in timeout reconciles without replay', (t) async {
    bool sent = false;
    adapter.respond = (r) async {
      if (r.method == 'POST') {
        sent = true;
        throw DioException(
          requestOptions: r,
          type: DioExceptionType.receiveTimeout,
        );
      }
      if (r.path == 'users/me') {
        return response(200, {
          'user_id': testSession.userId,
          'role': 'STUDENT',
        });
      }
      return response(200, {
        'current_streak': sent ? 4 : 3,
        'today': '2026-12-24',
        'last_check_in_date': sent ? '2026-12-24' : '2026-12-23',
        'has_checked_in_today': sent,
      });
    };
    await t.pumpWidget(MaterialApp(home: GamesScreen(repo)));
    await t.pumpAndSettle();
    await t.tap(find.text('Điểm danh'));
    await t.pumpAndSettle();
    expect(find.text('Đã điểm danh'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsNWidgets(4));
    expect(adapter.requests.where((r) => r.method == 'POST'), hasLength(1));
  });
}
