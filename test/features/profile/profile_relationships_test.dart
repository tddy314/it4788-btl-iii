import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:it4788_btl/app/app_dependencies.dart';
import 'package:it4788_btl/app/app_scope.dart';
import 'package:it4788_btl/app/theme/app_theme.dart';
import 'package:it4788_btl/core/config/app_config.dart';
import 'package:it4788_btl/core/errors/app_failure.dart';
import 'package:it4788_btl/core/network/api_client.dart';
import 'package:it4788_btl/core/network/connection_monitor.dart';
import 'package:it4788_btl/core/storage/draft_store.dart';
import 'package:it4788_btl/core/storage/json_cache.dart';
import 'package:it4788_btl/core/storage/session_store.dart';
import 'package:it4788_btl/features/profile/edit_profile_screen.dart';
import 'package:it4788_btl/features/profile/profile_controller.dart';
import 'package:it4788_btl/features/profile/profile_models.dart';
import 'package:it4788_btl/features/profile/profile_repository.dart';
import 'package:it4788_btl/features/posts/media_viewer.dart';
import 'package:it4788_btl/features/profile/profile_screen.dart';
import 'package:it4788_btl/features/relationships/relationships_screen.dart';
import 'package:it4788_btl/features/relationships/social_models.dart';
import 'package:it4788_btl/features/relationships/social_repository.dart';
import 'package:it4788_btl/features/relationships/social_state.dart';

import '../../support/fakes.dart';
import '../auth/auth_test.dart' show AuthAdapter, response;

const user7 = SessionTokens(
  userId: '7',
  accessToken: 'test-access',
  refreshToken: 'test-refresh',
);
Map<String, dynamic> profileJson([int id = 7]) => {
  'user_id': id,
  'full_name': 'Nguyễn Văn An',
  'bio': 'Sinh viên',
  'role': 'STUDENT',
  'email': 'private@school.edu.vn',
  'date_of_birth': '2004-08-05',
  'student_lecturer_code': 'private-code',
  'timezone': 'Asia/Ho_Chi_Minh',
};
Map<String, dynamic> statsJson([int id = 8, bool friend = false]) => {
  'user_id': id,
  'counts': {'friends_count': 1, 'followers_count': 2, 'following_count': 0},
  'relationship_with_me': <String, Object?>{
    'friend': friend,
    'following': false,
    'blocked': false,
    'followed_by': false,
    'friend_request_status': friend ? 'ACCEPTED' : 'NONE',
  },
};
Map<String, dynamic> pageJson(
  List<Object?> items, {
  int? after,
  bool next = false,
}) => {
  'items': items,
  'pagination': {'after': after, 'has_next': next},
};

void main() {
  late AuthAdapter adapter;
  late SessionStore session;
  late FakeConnection connection;
  late ApiClient api;
  late SocialChanges changes;
  late SocialRepository social;
  late ProfileRepository profile;
  late MemoryStore cacheStore;
  late MemoryStore draftStore;
  late AppDependencies dependencies;

  setUp(() async {
    adapter = AuthAdapter();
    session = SessionStore(MemoryStore());
    await session.save(user7);
    connection = FakeConnection();
    final config = AppConfig();
    api = ApiClient(
      config: config,
      session: session,
      connection: connection,
      dio: Dio()..httpClientAdapter = adapter,
    );
    changes = SocialChanges(session);
    social = SocialRepository(api: api, lease: changes.lease());
    profile = ProfileRepository(social);
    cacheStore = MemoryStore();
    draftStore = MemoryStore();
    dependencies = AppDependencies(
      config: config,
      session: session,
      connection: connection,
      api: api,
      cache: JsonCache(cacheStore),
      drafts: DraftStore(draftStore),
    );
    adapter.respond = (request) async {
      if (request.path.endsWith('relationship-stats')) {
        return response(200, statsJson(request.path.contains('/7/') ? 7 : 8));
      }
      if (request.path == 'users/me') return response(200, profileJson());
      if (request.path == 'users/8') return response(200, profileJson(8));
      return response(200, pageJson([]));
    };
  });
  tearDown(() {
    social.dispose();
    changes.dispose();
    dependencies.dispose();
  });

  test('Request DTOs preserve received/sent direction; malformed pages fail closed', () {
    expect(
      RelationshipList.received.decode({
        'requester': {'user_id': 8},
      }).id,
      '8',
    );
    expect(
      RelationshipList.sent.decode({
        'receiver': {'user_id': 9},
      }).id,
      '9',
    );
    expect(
      () => RelationshipList.received.decode({
        'receiver': {'user_id': 9},
      }),
      throwsA(isA<AppFailure>()),
    );
    expect(
      () => SocialPage<SocialPerson>.decode(
        pageJson([], next: true),
        SocialPerson.fromJson,
      ),
      throwsA(isA<AppFailure>()),
    );
    final unknown = statsJson();
    (unknown['relationship_with_me'] as Map).remove('following');
    expect(RelationshipStats.fromJson(unknown).isFollowing, isNull);
  });

  test('Validation happens before network; 100/500 Unicode code points and invalid dates', () async {
    connection.change(ConnectionStatus.offline);
    await expectLater(
      profile.update(const ProfileInput({'full_name': '  '})),
      throwsA(
        isA<AppFailure>().having((e) => e.kind, 'kind', FailureKind.rejected),
      ),
    );
    expect(adapter.requests, isEmpty);
    expect(
      ProfileInput({'full_name': '😀' * 100, 'bio': 'a' * 500}).validate(),
      isNull,
    );
    expect(ProfileInput({'full_name': 'a' * 101}).validate(), isNotNull);
    expect(
      ProfileInput({'full_name': 'An', 'bio': 'a' * 501}).validate(),
      isNotNull,
    );
    expect(
      const ProfileInput({'full_name': 'An', 'date_of_birth': '2004-02-30'})
          .validate(),
      isNotNull,
    );
  });

  test('PUT only edited permitted fields; does not overwrite concurrent unrelated changes', () async {
    adapter.respond = (request) async {
      final current = profileJson()..['bio'] = 'Tiểu sử cập nhật từ máy khác';
      if (request.method == 'PUT') {
        expect(request.data, {'full_name': 'Tên mới'});
        return response(200, current..['full_name'] = 'Tên mới');
      }
      return response(200, current);
    };
    final result = await profile.update(
      const ProfileInput(
        {
          'full_name': 'Tên mới',
          'bio': 'Sinh viên',
          'email': 'cannot-edit@x.vn',
        },
        changedKeys: {'full_name', 'email'},
      ),
    );
    expect(result.name, 'Tên mới');
    expect(result.text('bio'), 'Tiểu sử cập nhật từ máy khác');
    expect(adapter.requests.map((r) => r.method), ['GET', 'PUT']);
  });

  test(
    'A lost PUT response is reconciled by GET before user tries again',
    () async {
      var current = profileJson();
      adapter.respond = (request) async {
        if (request.method == 'PUT') {
          current = {...current, ...request.data as Map<String, dynamic>};
          throw DioException(
            requestOptions: request,
            type: DioExceptionType.receiveTimeout,
          );
        }
        return response(200, current);
      };
      const input = ProfileInput(
        {'full_name': 'Tên mới'},
        changedKeys: {'full_name'},
      );
      expect((await profile.update(input)).name, 'Tên mới');
      expect(adapter.requests.map((r) => r.method), ['GET', 'PUT', 'GET']);
      expect(adapter.requests.where((r) => r.method == 'PUT'), hasLength(1));
    },
  );

  test('Friend request accepts server ACCEPTED and rejects cross-role requests before POST', () async {
    adapter.respond = (request) async {
      if (request.path.endsWith('relationship-stats')) {
        return response(200, statsJson());
      }
      if (request.path == 'users/me') return response(200, profileJson());
      if (request.path == 'users/8') return response(200, profileJson(8));
      expect(request.data, {'addressee_id': 8});
      return response(200, {
        'requester_id': 8,
        'addressee_id': 7,
        'status': 'ACCEPTED',
      });
    };
    await social.change(SocialAction.request, '8');
    final before = adapter.requests.length;
    adapter.respond = (request) async {
      if (request.path.endsWith('relationship-stats')) {
        return response(200, statsJson());
      }
      return response(
        200,
        profileJson(request.path == 'users/me' ? 7 : 8)
          ..['role'] = request.path == 'users/me' ? 'STUDENT' : 'LECTURER',
      );
    };
    await expectLater(
      social.change(SocialAction.request, '8'),
      throwsA(isA<AppFailure>()),
    );
    expect(
      adapter.requests.skip(before).any((r) => r.method == 'POST'),
      isFalse,
    );
  });

  test('Cancel rechecks sent direction and does not replay a lost successful DELETE', () async {
    var pending = true;
    adapter.respond = (request) async {
      if (request.path.endsWith('relationship-stats')) {
        final data = statsJson();
        (data['relationship_with_me'] as Map)['friend_request_status'] = pending
            ? 'PENDING'
            : null;
        return response(200, data);
      }
      if (request.path == RelationshipList.sent.path) {
        return response(
          200,
          pageJson(
            pending
                ? [
                    {
                      'receiver': {'user_id': 8},
                    },
                  ]
                : [],
          ),
        );
      }
      expect(request.method, 'DELETE');
      expect(request.path, 'friendships/requests/sent/8');
      pending = false;
      throw DioException(
        requestOptions: request,
        type: DioExceptionType.receiveTimeout,
      );
    };
    await expectLater(
      social.change(SocialAction.cancelRequest, '8'),
      throwsA(isA<AppFailure>()),
    );
    await social.change(SocialAction.cancelRequest, '8');
    expect(adapter.requests.where((r) => r.method == 'DELETE'), hasLength(1));
    adapter.requests.clear();
    adapter.respond = (_) async => response(200, statsJson(8, true));
    await social.change(SocialAction.cancelRequest, '8');
    expect(adapter.requests.where((r) => r.method == 'DELETE'), isEmpty);
  });

  test(
    'Pending direction follows pagination and keeps sent and received separate',
    () async {
      adapter.respond = (request) async {
        if (request.path == RelationshipList.sent.path) {
          return response(
            200,
            request.queryParameters['after'] == null
                ? pageJson(
                    [
                      {
                        'receiver': {'user_id': 9},
                      },
                    ],
                    after: 90,
                    next: true,
                  )
                : pageJson([
                    {
                      'receiver': {'user_id': 8},
                    },
                  ]),
          );
        }
        return response(200, pageJson([]));
      };
      expect(
        await social.pendingRequestDirection('8'),
        FriendRequestDirection.sent,
      );
      expect(
        adapter.requests.where((r) => r.path == RelationshipList.received.path),
        isEmpty,
      );
      adapter.respond = (request) async => response(
        200,
        pageJson(
          request.path == RelationshipList.received.path
              ? [
                  {
                    'requester': {'user_id': 8},
                  },
                ]
              : [],
        ),
      );
      expect(
        await social.pendingRequestDirection('8'),
        FriendRequestDirection.received,
      );
    },
  );

  test('Accept checks received list using requester ID; second attempt does not repeat POST', () async {
    var accepted = false;
    adapter.respond = (request) async {
      if (request.path.endsWith('relationship-stats')) {
        return response(200, statsJson(8, accepted));
      }
      if (request.path.endsWith('/received')) {
        return response(
          200,
          pageJson([
            {
              'requester': {'user_id': 8, 'full_name': 'Bình'},
            },
          ]),
        );
      }
      expect(request.path, 'friendships/accept');
      expect(request.data, {'requester_id': 8});
      accepted = true;
      throw DioException(
        requestOptions: request,
        type: DioExceptionType.receiveTimeout,
      );
    };
    await expectLater(
      social.change(SocialAction.accept, '8'),
      throwsA(isA<AppFailure>()),
    );
    await social.change(SocialAction.accept, '8');
    expect(adapter.requests.where((r) => r.method == 'POST'), hasLength(1));
  });

  test(
    'Self-interaction and unknown permissions never cause a write',
    () async {
      await expectLater(
        social.change(SocialAction.follow, '7'),
        throwsA(isA<AppFailure>()),
      );
      expect(adapter.requests, isEmpty);
      adapter.respond = (_) async => response(
        200,
        statsJson()..['relationship_with_me'] = {'following': null},
      );
      await expectLater(
        social.change(SocialAction.follow, '8'),
        throwsA(isA<AppFailure>()),
      );
      expect(adapter.requests.every((r) => r.method == 'GET'), isTrue);
    },
  );

  test('Block monitor publishes only confirmed transitions and distinguishes the caller', () async {
    bool? blocked = false;
    var mine = false;
    adapter.respond = (request) async {
      if (request.path == 'blocks') {
        return response(
          200,
          pageJson([
            if (mine) {'user_id': 8},
          ]),
        );
      }
      final data = statsJson();
      (data['relationship_with_me'] as Map)['blocked'] = blocked;
      return response(200, data);
    };
    expect((await social.checkBlock('8'))?.blocked, false);
    expect(changes.revision, 0);
    blocked = true;
    expect(await social.checkBlock('8', chat: true), (
      blocked: true,
      mine: false,
    ));
    expect(changes.blockedIds, {'8'});
    mine = true;
    expect(await social.checkBlock('8', checkOwn: true), (
      blocked: true,
      mine: true,
    ));
    expect(changes.revision, 1);
    mine = false;
    blocked = null;
    expect(await social.checkBlock('8'), isNull);
    expect(changes.blockedIds, {'8'});
    blocked = false;
    await social.checkBlock('8');
    expect(changes.lastUnblockedUserId, '8');
    expect(changes.blockedIds, isEmpty);
    expect(changes.revision, 2);
  });

  test(
    'Block monitor discards reads overtaken by a confirmed action',
    () async {
      adapter.respond = (request) async {
        await changes.mutate(() async {}, blockedUserId: '8');
        return response(200, statsJson());
      };
      expect(await social.checkBlock('8'), isNull);
      expect(changes.blockedIds, {'8'});
    },
  );

  test('Block uses own blocked list, validates confirmation and does not restore friendship on unblock', () async {
    var blocked = false;
    adapter.respond = (request) async {
      if (request.path == 'blocks') {
        return response(
          200,
          pageJson(
            blocked
                ? [
                    {'user_id': 8},
                  ]
                : [],
          ),
        );
      }
      expect(request.path, 'blocks/8');
      blocked = request.method == 'POST';
      return response(200, {
        blocked ? 'blocked_user_id' : 'unblocked_user_id': 8,
        'blocked': blocked,
      });
    };
    await social.change(SocialAction.block, '8');
    await social.change(SocialAction.block, '8');
    await social.change(SocialAction.unblock, '8');
    expect(
      adapter.requests.where((r) => r.method != 'GET').map((r) => r.method),
      ['POST', 'DELETE'],
    );
  });

  test('Account switch, including logout/login same ID, invalidates old feature lease', () async {
    final delayed = Completer<ResponseBody>();
    adapter.respond = (_) => delayed.future;
    final pending = profile.profile('7');
    final rejected = expectLater(pending, throwsA(isA<AppFailure>()));
    await Future<void>.delayed(Duration.zero);
    await session.clear();
    await session.save(user7);
    delayed.complete(response(200, profileJson()));
    await rejected;
    expect(social.lease.active, isFalse);
    expect(social.cancel.isCancelled, isTrue);
  });

  test(
    'Mutation lock prevents double taps and releases after errors',
    () async {
      final pending = Completer<void>();
      final first = changes.mutate(() => pending.future);
      var called = false;
      expect(
        await changes.mutate(() async {
          called = true;
        }),
        isFalse,
      );
      expect(called, isFalse);
      pending.completeError(AppFailure.offline);
      await expectLater(first, throwsA(isA<AppFailure>()));
      expect(changes.busy, isFalse);
      expect(changes.lastMutationConfirmed, isFalse);
    },
  );

  test('Profile cache is public-only, restores offline, and hides on permission denial', () async {
    final controller = ProfileController(
      repository: profile,
      cache: dependencies.cache,
      id: '7',
    );
    await controller.load();
    final stored = cacheStore.values.values.single;
    expect(stored, isNot(contains('private@')));
    expect(stored, isNot(contains('private-code')));
    expect(stored, isNot(contains('date_of_birth')));
    controller.dispose();
    connection.change(ConnectionStatus.offline);
    final offline = ProfileController(
      repository: profile,
      cache: dependencies.cache,
      id: '7',
    );
    await offline.load();
    expect(offline.profile!.name, 'Nguyễn Văn An');
    expect(offline.fromCache, isTrue);
    expect(offline.writable, isFalse);
    connection.change(ConnectionStatus.available);
    adapter.respond = (_) async => response(403, null, code: '9999');
    await offline.load();
    expect(offline.profile, isNull);
    expect(cacheStore.values, isEmpty);
    expect(session.hasSession, isTrue);
    offline.dispose();
  });

  test('Pagination deduplicates, keeps rows offline and rejects non-advancing cursor', () async {
    var calls = 0;
    final controller = SocialListController<String>(
      lease: changes.lease(),
      idOf: (x) => x,
      fetch: (_) async => ++calls == 1
          ? const SocialPage(items: ['a', 'b'], hasNext: true, after: 10)
          : const SocialPage(items: ['b', 'c'], hasNext: true, after: 10),
    );
    await controller.load();
    await controller.load(more: true);
    expect(controller.hasNext, isFalse);
    expect(controller.items, ['a', 'b']);
    expect(controller.failure, isNotNull);
    controller.dispose();
    var offline = false;
    final stable = SocialListController<String>(
      lease: changes.lease(),
      idOf: (x) => x,
      fetch: (_) async {
        if (offline) throw AppFailure.offline;
        return const SocialPage(items: ['a'], hasNext: false);
      },
    );
    await stable.load();
    offline = true;
    await stable.load();
    expect(stable.items, ['a']);
    expect(stable.loading, isFalse);
    stable.dispose();
  });

  test('Invalidation drops an older page even when it finishes after a new refresh', () async {
    final delayed = Completer<SocialPage<String>>();
    var calls = 0;
    final controller = SocialListController<String>(
      lease: changes.lease(),
      idOf: (x) => x,
      fetch: (_) => ++calls == 1
          ? delayed.future
          : Future.value(const SocialPage(items: ['new'], hasNext: false)),
    );
    final old = controller.load();
    controller.clear();
    await controller.load();
    delayed.complete(const SocialPage(items: ['old'], hasNext: false));
    await old;
    expect(controller.items, ['new']);
    controller.dispose();
  });

  test('Disposing controllers drops late responses', () async {
    final delayed = Completer<SocialPage<String>>();
    final controller = SocialListController<String>(
      lease: changes.lease(),
      idOf: (x) => x,
      fetch: (_) => delayed.future,
    );
    final pending = controller.load();
    controller.dispose();
    delayed.complete(const SocialPage(items: ['late'], hasNext: false));
    await pending;
    expect(controller.items, isEmpty);
  });

  test(
    'Cancel cannot withdraw an incoming request or send writes offline',
    () async {
      adapter.respond = (request) async {
        if (request.path.endsWith('relationship-stats')) {
          final data = statsJson();
          (data['relationship_with_me'] as Map)['friend_request_status'] =
              'PENDING';
          return response(200, data);
        }
        return response(200, pageJson([]));
      };
      await social.change(SocialAction.cancelRequest, '8');
      expect(adapter.requests.every((r) => r.method == 'GET'), isTrue);
      adapter.requests.clear();
      connection.change(ConnectionStatus.offline);
      await expectLater(
        social.change(SocialAction.cancelRequest, '8'),
        throwsA(isA<AppFailure>()),
      );
      expect(adapter.requests, isEmpty);
    },
  );

  Widget host(Widget child, {double scale = 1}) => AppScope(
    dependencies: dependencies,
    child: MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: child,
    ),
  );

  testWidgets(
    'Sender profile switches request to cancel and permits sending again after cancel',
    (tester) async {
      String? status;
      adapter.respond = (request) async {
        if (request.path.endsWith('relationship-stats')) {
          final data = statsJson();
          (data['relationship_with_me'] as Map)['friend_request_status'] =
              status;
          return response(200, data);
        }
        if (request.path == 'users/8') return response(200, profileJson(8));
        if (request.path == 'users/me') return response(200, profileJson());
        if (request.path == RelationshipList.sent.path) {
          return response(
            200,
            pageJson(
              status == 'PENDING'
                  ? [
                      {
                        'receiver': {'user_id': 8},
                      },
                    ]
                  : [],
            ),
          );
        }
        if (request.path == 'friendships/request') {
          status = 'PENDING';
          return response(200, {
            'requester_id': 7,
            'addressee_id': 8,
            'status': status,
          });
        }
        if (request.method == 'DELETE') {
          expect(request.path, 'friendships/requests/sent/8');
          status = null;
          return response(200, null);
        }
        return response(200, pageJson([]));
      };
      await tester.pumpWidget(
        host(ProfileScreen(changes: changes, userId: '8')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kết bạn'));
      await tester.pumpAndSettle();
      expect(find.text('Hủy lời mời'), findsOneWidget);
      expect(find.text('Xác nhận'), findsNothing);
      await tester.tap(find.text('Hủy lời mời'));
      await tester.pumpAndSettle();
      expect(find.text('Bạn có muốn hủy lời mời kết bạn?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Hủy lời mời'));
      await tester.pumpAndSettle();
      expect(find.text('Kết bạn'), findsOneWidget);
      await tester.tap(find.text('Kết bạn'));
      await tester.pumpAndSettle();
      expect(find.text('Hủy lời mời'), findsOneWidget);
      expect(
        adapter.requests.where((r) => r.path == 'friendships/request'),
        hasLength(2),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Recipient confirms the sender directly from their profile', (
    tester,
  ) async {
    var accepted = false;
    adapter.respond = (request) async {
      if (request.path.endsWith('relationship-stats')) {
        final data = statsJson(8, accepted);
        (data['relationship_with_me'] as Map)['friend_request_status'] =
            accepted ? 'ACCEPTED' : 'PENDING';
        return response(200, data);
      }
      if (request.path == 'users/8') return response(200, profileJson(8));
      if (request.path == RelationshipList.received.path) {
        return response(
          200,
          pageJson([
            {
              'requester': {'user_id': 8},
            },
          ]),
        );
      }
      if (request.path == 'friendships/accept') {
        expect(request.data, {'requester_id': 8});
        accepted = true;
        return response(200, {
          'requester_id': 8,
          'addressee_id': 7,
          'status': 'ACCEPTED',
        });
      }
      return response(200, pageJson([]));
    };
    await tester.pumpWidget(host(ProfileScreen(changes: changes, userId: '8')));
    await tester.pumpAndSettle();
    expect(find.text('Hủy lời mời'), findsNothing);
    await tester.tap(find.text('Xác nhận'));
    await tester.pumpAndSettle();
    expect(find.text('Hủy kết bạn'), findsOneWidget);
    expect(find.text('Xác nhận'), findsNothing);
    expect(adapter.requests.where((r) => r.method == 'DELETE'), isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Unknown pending direction does not enable cancel or confirm', (
    tester,
  ) async {
    adapter.respond = (request) async {
      if (request.path == 'users/8') return response(200, profileJson(8));
      if (request.path.endsWith('relationship-stats')) {
        final data = statsJson();
        (data['relationship_with_me'] as Map)['friend_request_status'] =
            'PENDING';
        return response(200, data);
      }
      throw DioException(
        requestOptions: request,
        type: DioExceptionType.receiveTimeout,
      );
    };
    await tester.pumpWidget(host(ProfileScreen(changes: changes, userId: '8')));
    await tester.pumpAndSettle();
    expect(find.text('Hủy lời mời'), findsNothing);
    expect(find.text('Xác nhận'), findsNothing);
    expect(
      tester
          .widget<OutlinedButton>(
            find.ancestor(
              of: find.text('Lời mời kết bạn'),
              matching: find.byType(OutlinedButton),
            ),
          )
          .onPressed,
      isNull,
    );
    expect(adapter.requests.every((r) => r.method == 'GET'), isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test(
    'Other user proposal sessions are rejected before any API call',
    () async {
      await expectLater(
        profile.content('8', sessions: true),
        throwsA(
          isA<AppFailure>().having(
            (e) => e.kind,
            'kind',
            FailureKind.forbidden,
          ),
        ),
      );
      expect(adapter.requests, isEmpty);
      adapter.respond = (_) async => response(200, {
        'contents': [],
        'pagination': {'has_next': false},
      });
      expect((await profile.content('7', sessions: true)).items, isEmpty);
      expect(adapter.requests.single.path, 'users/7/sessions');
    },
  );

  test(
    'Relationship totals come from API and cap only their displayed value',
    () async {
      expect(socialCountLabel(0), '0');
      expect(socialCountLabel(99), '99');
      expect(socialCountLabel(100), '99+');
      expect(socialCountLabel(null), '—');
      adapter.respond = (request) async => response(200, {
        ...pageJson(
          [
            {'user_id': 8, 'full_name': 'Bình'},
          ],
          next: true,
          after: 10,
        ),
        'total_friends': 150,
      });
      final list = SocialListController<SocialPerson>(
        lease: social.lease,
        fetch: (after) => social.people(RelationshipList.friends, after: after),
        idOf: (p) => p.id,
      );
      await list.load();
      expect(list.items, hasLength(1));
      expect(list.totalCount, 150);
      connection.change(ConnectionStatus.offline);
      await list.load();
      expect(list.totalCount, 150);
      list.clear();
      expect(list.totalCount, isNull);
      list.dispose();
    },
  );

  testWidgets(
    'Counts on friend and invitation tabs refresh together and survive offline',
    (tester) async {
      var phase = 0;
      adapter.respond = (request) async {
        final key = request.path.endsWith('/received')
            ? 'total_pending'
            : request.path.endsWith('/sent')
            ? 'total_sent'
            : 'total_friends';
        final totals = phase == 0
            ? {'total_friends': 120, 'total_pending': 2, 'total_sent': 99}
            : {'total_friends': 99, 'total_pending': 100, 'total_sent': 0};
        return response(200, {...pageJson([]), key: totals[key]});
      };
      await tester.pumpWidget(host(RelationshipsScreen(changes: changes)));
      await tester.pumpAndSettle();
      expect(find.text('Bạn bè (99+)'), findsOneWidget);
      expect(find.text('Lời mời nhận (2)'), findsOneWidget);
      expect(find.text('Lời mời gửi (99)'), findsOneWidget);
      phase = 1;
      changes.invalidate();
      await tester.pumpAndSettle();
      expect(find.text('Bạn bè (99)'), findsOneWidget);
      expect(find.text('Lời mời nhận (99+)'), findsOneWidget);
      expect(find.text('Lời mời gửi (0)'), findsOneWidget);
      connection.change(ConnectionStatus.offline);
      changes.invalidate();
      await tester.pumpAndSettle();
      expect(find.text('Bạn bè (99)'), findsOneWidget);
      expect(find.text('Lời mời nhận (99+)'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Friend message opens the returned direct conversation once', (
    tester,
  ) async {
    adapter.respond = (request) async => response(200, switch (request.path) {
      'friendships' => pageJson([profileJson(8)]),
      'conversations/direct' => {
        'conversation_id': 42,
        'type': 'DIRECT',
        'display_name': 'An',
      },
      _ => pageJson([]),
    });
    await tester.pumpWidget(
      AppScope(
        dependencies: dependencies,
        child: MaterialApp(
          home: RelationshipsScreen(changes: changes),
          routes: {
            '/chat': (context) => Scaffold(
              appBar: AppBar(),
              body: Text(
                (ModalRoute.of(context)!.settings.arguments
                        as Map)['conversationId']
                    as String,
              ),
            ),
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Nhắn tin'));
    await tester.pumpAndSettle();
    expect(find.text('42'), findsOneWidget);
    expect(adapter.requests.where((r) => r.method == 'POST').single.data, {
      'target_user_id': 8,
    });
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Tùy chọn bạn bè'));
    await tester.pumpAndSettle();
    expect(find.text('Hủy kết bạn'), findsOneWidget);
    expect(adapter.requests.any((r) => r.method == 'DELETE'), isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('Embedded profile opens information and loads posts inline', (
    tester,
  ) async {
    var fetched = false;
    adapter.respond = (request) async {
      if (request.path == 'users/me') return response(200, profileJson());
      if (request.path.endsWith('relationship-stats')) {
        return response(200, statsJson(7));
      }
      if (request.path == 'users/7/posts') fetched = true;
      return response(200, pageJson([]));
    };
    await tester.pumpWidget(
      host(Scaffold(body: ProfileScreen(changes: changes, embedded: true))),
    );
    await tester.pumpAndSettle();
    expect(fetched, isTrue);
    expect(find.text('Cá nhân'), findsNothing);
    expect(find.text('Bài viết'), findsOneWidget);
    await tester.tap(find.text('Xem thông tin'));
    await tester.pumpAndSettle();
    expect(find.text('Thông tin hồ sơ'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('Own student profile keeps proposals and caps friend count', (
    tester,
  ) async {
    adapter.respond = (request) async =>
        request.path.endsWith('relationship-stats')
        ? response(200, {
            ...statsJson(7),
            'counts': {
              'friends_count': 100,
              'followers_count': 2,
              'following_count': 0,
            },
          })
        : response(200, profileJson());
    await tester.pumpWidget(host(ProfileScreen(changes: changes)));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextButton, '99+'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Bạn bè'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Phiên đề xuất'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Phiên đề xuất'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Profile avatar and cover reuse the full-screen zoomable media viewer',
    (tester) async {
      adapter.respond = (request) async {
        if (request.path.endsWith('relationship-stats')) {
          return response(200, statsJson(7));
        }
        return response(200, {
          ...profileJson(),
          'avatar_url': 'https://example.invalid/avatar.png',
          'cover_url': 'https://example.invalid/cover.png',
        });
      };
      await tester.pumpWidget(host(ProfileScreen(changes: changes)));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.bySemanticsLabel(RegExp('Xem ảnh đại diện')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(MediaViewer), findsOneWidget);
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await tester.tap(find.byTooltip('Đóng ảnh'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.bySemanticsLabel(RegExp('Xem ảnh bìa')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(MediaViewer), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  testWidgets(
    'Other profile never displays private fields, including malformed backend disclosure',
    (tester) async {
      await tester.pumpWidget(
        host(ProfileScreen(changes: changes, userId: '8')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('private@'), findsNothing);
      expect(find.textContaining('private-code'), findsNothing);
      expect(find.text('Kết bạn'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Bài viết'),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Phiên đề xuất'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Profile on small screen with large font stays scrollable and opens editor',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpWidget(host(ProfileScreen(changes: changes), scale: 2));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Chỉnh sửa hồ sơ'),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chỉnh sửa hồ sơ'));
      await tester.pumpAndSettle();
      expect(find.byType(EditProfileScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'Editor persists account-scoped draft on leave and keeps input when save fails',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 600);
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetViewInsets();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpWidget(
        host(
          EditProfileScreen(
            profile: UserProfile.fromJson(profileJson()),
            changes: changes,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();
      expect(
        tester.getBottomLeft(find.text('Lưu hồ sơ')).dy,
        lessThanOrEqualTo(340),
      );
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(find.text('05-08-2004'), findsOneWidget);
      expect(find.text('Hồ Chí Minh'), findsOneWidget);
      await tester.tap(find.text('05-08-2004'));
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsOneWidget);
      Navigator.of(tester.element(find.byType(DatePickerDialog))).pop();
      await tester.pumpAndSettle();
      final nameController = tester
          .widget<TextField>(find.byType(TextField).first)
          .controller!;
      await tester.enterText(find.byType(TextField).first, 'Bản nháp của An');
      await tester.pump(const Duration(milliseconds: 600));
      connection.change(ConnectionStatus.offline);
      await tester.scrollUntilVisible(
        find.text('Lưu hồ sơ'),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lưu hồ sơ'));
      await tester.pumpAndSettle();
      expect(nameController.text, 'Bản nháp của An');
      expect(find.textContaining('Không thể kết nối mạng'), findsOneWidget);
      expect(adapter.requests, isEmpty);
      expect(draftStore.values.keys.single, contains('/7/'));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        host(
          EditProfileScreen(
            profile: UserProfile.fromJson(profileJson()),
            changes: changes,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Bản nháp của An'), findsOneWidget);
      expect(find.textContaining('Đã khôi phục bản nháp'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'Received invitation actions render and refresh failure keeps the list',
    (tester) async {
      adapter.respond = (_) async => response(
        200,
        pageJson([
          {
            'requester': {'user_id': 8, 'full_name': 'Bình'},
          },
        ]),
      );
      await tester.pumpWidget(
        host(
          RelationshipsScreen(
            changes: changes,
            initial: RelationshipList.received,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Bình'), findsOneWidget);
      connection.change(ConnectionStatus.offline);
      await tester.tap(find.text('Chấp nhận'));
      await tester.pumpAndSettle();
      expect(find.text('Bình'), findsOneWidget);
      expect(find.textContaining('Không thể kết nối mạng'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
