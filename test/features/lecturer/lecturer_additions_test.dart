import 'package:it4788_btl/core/widgets/sqb_select.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:it4788_btl/app/app_scope.dart';
import 'package:it4788_btl/core/errors/app_failure.dart';
import 'package:it4788_btl/core/network/connection_monitor.dart';
import 'package:it4788_btl/features/lecturer/bank_export_screen.dart';
import 'package:it4788_btl/features/lecturer/lecturer_documents.dart';
import 'package:it4788_btl/features/lecturer/lecturer_note_editor.dart';
import 'package:it4788_btl/features/lecturer/lecturer_repository.dart';
import 'package:it4788_btl/features/posts/post_detail_screen.dart';
import 'package:it4788_btl/features/posts/post_models.dart';
import 'package:it4788_btl/features/relationships/social_scope.dart';
import 'package:it4788_btl/features/relationships/social_state.dart';

import '../question_bank/qb_fakes.dart';
import '../posts/posts_test.dart' show postJson;
import 'lecturer_test.dart' show settleReads;

void main() {
  late QbHarness h;
  late SocialChanges changes;
  late LecturerRepository repo;
  late LecturerNoteRepository notes;
  late Map<String, dynamic> post;
  setUp(() async {
    h = QbHarness();
    await h.signIn();
    changes = SocialChanges(h.session);
    repo = LecturerRepository(h.dependencies, changes.lease());
    notes = LecturerNoteRepository(repo);
    post = {
      ...postJson(),
      'post_type': 'QUESTION_APPROVED_NOTIFICATION',
      'lecturer_note': 'Ghi chú cũ',
      'can_edit_lecturer_note': true,
    };
    h.adapter.json('GET', 'users/me', {'user_id': 7, 'role': 'LECTURER'});
    h.adapter.on('GET', 'posts/10', (_) async => envelope({...post}));
    h.adapter.json('GET', 'comments', {
      'items': [],
      'pagination': {'has_next': false, 'after': null},
    });
    h.adapter.json('GET', 'lecturer/course-classes/my-classes', [
      {
        'course_class_id': 100,
        'subject_id': 10,
        'subject_name': 'Mạng máy tính',
        'active_semester': true,
      },
      {
        'course_class_id': 101,
        'subject_id': 10,
        'subject_name': 'Mạng máy tính',
        'active_semester': true,
      },
      {
        'course_class_id': 102,
        'subject_id': 11,
        'subject_name': 'Môn kỳ cũ',
        'active_semester': false,
      },
    ]);
  });
  tearDown(() {
    repo.dispose();
    changes.dispose();
    h.dependencies.dispose();
  });
  Widget app(Widget child) => AppScope(
    dependencies: h.dependencies,
    child: SocialScope(
      changes: changes,
      child: MaterialApp(home: Scaffold(body: child)),
    ),
  );

  test(
    'Note permission round-trips without deriving from post author or role',
    () {
      final allowed = Post.fromJson(post);
      expect(Post.fromJson(allowed.toJson()).canEditLecturerNote, isTrue);
      expect(Post.fromJson(postJson()).canEditLecturerNote, isFalse);
      expect(allowed.withCommentCount(4).canEditLecturerNote, isTrue);
    },
  );
  test('Empty note validates before network even offline', () async {
    h.connection.change(ConnectionStatus.offline);
    await expectLater(
      notes.save(10, ' \n ', baseNote: ''),
      throwsA(isA<AppFailure>()),
    );
    expect(h.adapter.requests, isEmpty);
  });
  test('Server permission revoked or wrong post type prevents PUT', () async {
    post['can_edit_lecturer_note'] = false;
    await expectLater(
      notes.save(10, 'Mới', baseNote: 'Ghi chú cũ'),
      throwsA(isA<AppFailure>()),
    );
    post['can_edit_lecturer_note'] = true;
    post['post_type'] = 'SOCIAL_POST';
    await expectLater(
      notes.save(10, 'Mới', baseNote: 'Ghi chú cũ'),
      throwsA(isA<AppFailure>()),
    );
    expect(h.adapter.called('PUT', 'posts/10/lecturer-notes'), isEmpty);
  });
  test('Lost note response reconciles by GET without a second PUT', () async {
    h.adapter.on('PUT', 'posts/10/lecturer-notes', (r) async {
      expect(bodyOf(r), {'content': 'Nhận xét mới'});
      post['lecturer_note'] = 'Nhận xét mới';
      timeout(r);
    });
    await expectLater(
      notes.save(10, ' Nhận xét mới ', baseNote: 'Ghi chú cũ'),
      throwsA(isA<AppFailure>()),
    );
    final saved = await notes.save(10, 'Nhận xét mới', baseNote: 'Ghi chú cũ');
    expect(saved.lecturerNote, 'Nhận xét mới');
    expect(h.adapter.called('PUT', 'posts/10/lecturer-notes'), hasLength(1));
  });
  test('Changed note is not silently overwritten by an old draft', () async {
    post['lecturer_note'] = 'Ghi chú của người khác';
    await expectLater(
      notes.save(10, 'Mới', baseNote: 'Ghi chú cũ'),
      throwsA(isA<AppFailure>().having((e) => e.statusCode, 'status', 412)),
    );
    expect(h.adapter.called('PUT', 'posts/10/lecturer-notes'), isEmpty);
  });
  testWidgets(
    'Menu exposes note editing only with server permission on honor post',
    (tester) async {
      post['author'] = {'user_id': 99, 'full_name': 'Hệ thống'};
      await tester.pumpWidget(app(const PostDetailScreen(id: 10)));
      await settleReads(tester);
      await tester.tap(find.byType(PopupMenuButton<String>).first);
      await settleReads(tester);
      expect(find.text('Sửa ghi chú giảng viên'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      post['can_edit_lecturer_note'] = false;
      await tester.pumpWidget(app(const PostDetailScreen(id: 10)));
      await settleReads(tester);
      await tester.tap(find.byType(PopupMenuButton<String>).first);
      await settleReads(tester);
      expect(find.text('Sửa ghi chú giảng viên'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'Note editor retains account draft after timeout then saves without replay',
    (tester) async {
      h.adapter.on('PUT', 'posts/10/lecturer-notes', (r) async {
        post['lecturer_note'] = 'Nội dung được giữ';
        timeout(r);
      });
      await tester.pumpWidget(app(const LecturerNoteEditor(postId: 10)));
      await settleReads(tester);
      await tester.enterText(find.byType(TextField), 'Nội dung được giữ');
      await settleReads(tester);
      await tester.ensureVisible(find.text('Lưu ghi chú'));
      await tester.tap(find.text('Lưu ghi chú'));
      await settleReads(tester);
      expect(find.textContaining('Nội dung được giữ'), findsWidgets);
      expect(
        (await h.drafts.read(
          userId: '7',
          name: 'lecturer/post-note/10',
        ))!['content'],
        'Nội dung được giữ',
      );
      await tester.tap(find.text('Lưu ghi chú'));
      await settleReads(tester);
      expect(h.adapter.called('PUT', 'posts/10/lecturer-notes'), hasLength(1));
      expect(
        await h.drafts.read(userId: '7', name: 'lecturer/post-note/10'),
        isNull,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'Text typed during initial note read is not replaced by server response',
    (tester) async {
      final response = Completer<Map<String, dynamic>>();
      h.adapter.on(
        'GET',
        'posts/10',
        (_) async => envelope(await response.future),
      );
      await tester.pumpWidget(app(const LecturerNoteEditor(postId: 10)));
      await settleReads(tester);
      await tester.enterText(find.byType(TextField), 'Đang soạn');
      response.complete({...post});
      await settleReads(tester);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Đang soạn',
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'Question export deduplicates current subjects and uses include_answer, not exam parameter',
    (tester) async {
      final calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('sqb.lecturer_documents'),
        (call) async {
          calls.add(call);
          return null;
        },
      );
      h.adapter.json('GET', 'lecturer/questions/export', {
        'download_url': 'https://storage.example/bank.xlsx?signature=ok',
      });
      await tester.pumpWidget(app(BankExportScreen(repository: repo)));
      await settleReads(tester);
      await tester.tap(find.byType(SqbSelect<int>));
      await settleReads(tester);
      expect(find.text('Mạng máy tính'), findsOneWidget);
      expect(find.text('Môn kỳ cũ'), findsNothing);
      await tester.tap(find.text('Mạng máy tính'));
      await settleReads(tester);
      await tester.tap(find.byType(SqbSelect<String>));
      await settleReads(tester);
      await tester.tap(find.text('Excel').last);
      await settleReads(tester);
      await tester.tap(find.byType(SwitchListTile));
      await settleReads(tester);
      await tester.ensureVisible(find.text('Mở / tải tài liệu'));
      await tester.tap(find.text('Mở / tải tài liệu'));
      await settleReads(tester);
      expect(
        h.adapter
            .called('GET', 'lecturer/questions/export')
            .single
            .queryParameters,
        {'subject_id': 10, 'format': 'excel', 'include_answer': false},
      );
      expect(calls.single.arguments, {
        'url': 'https://storage.example/bank.xlsx?signature=ok',
      });
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('sqb.lecturer_documents'),
        null,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'Export validates selection before checking connectivity and retains controls on failure',
    (tester) async {
      await tester.pumpWidget(app(BankExportScreen(repository: repo)));
      await settleReads(tester);
      h.adapter.requests.clear();
      h.connection.change(ConnectionStatus.offline);
      await tester.ensureVisible(find.text('Mở / tải tài liệu'));
      await tester.tap(find.text('Mở / tải tài liệu'));
      await settleReads(tester);
      expect(find.text('Chọn môn học cần xuất câu hỏi.'), findsOneWidget);
      expect(h.adapter.requests, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );
  test('Expired or unsafe export URL never opens native browser', () async {
    await expectLater(
      LecturerDocuments.open({
        'download_url': 'https://storage.example/file.pdf',
        'expires_at': '2000-01-01T00:00:00Z',
      }),
      throwsA(isA<AppFailure>()),
    );
    await expectLater(
      LecturerDocuments.open({
        'download_url': 'https://token@storage.example/file.pdf',
      }),
      throwsA(isA<AppFailure>()),
    );
  });
}
