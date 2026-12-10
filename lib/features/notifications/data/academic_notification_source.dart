import 'package:dio/dio.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/network/api_client.dart';
import '../../question_bank/question_bank_repository.dart';
import '../../question_bank/question_models.dart' as qb;
import '../models/notification_item.dart';

/// Uses only role-scoped endpoints. No mutation or impersonation of recipients.
Future<List<NotificationItem>> academicNotices(
  ApiClient api,
  String userId, {
  CancelToken? cancel,
  bool Function()? isCurrent,
}) async {
  bool current() =>
      api.session.tokens?.userId == userId && (isCurrent?.call() ?? true);
  Future<Map<String, dynamic>> read(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    if (!current()) throw AppFailure.unauthorized;
    final data = await api.get(
      path,
      cancelToken: cancel,
      query: query,
      decode: (value) {
        if (value is! Map<String, dynamic>) throw AppFailure.invalidData;
        return value;
      },
    );
    if (!current()) throw AppFailure.unauthorized;
    return data;
  }

  final profile = await read('users/me');
  if (profile['user_id']?.toString() != userId) throw AppFailure.invalidData;
  final role = profile['role'];
  final notices = <NotificationItem>[];
  if (role == 'LECTURER') {
    final classes = await api.get(
      'lecturer/course-classes/my-classes',
      cancelToken: cancel,
      decode: (value) {
        if (value is! List) throw AppFailure.invalidData;
        return {
          for (final row in value)
            if (row is Map && row['course_class_id'] is int)
              row['course_class_id'] as int,
        };
      },
    );
    if (!current()) throw AppFailure.unauthorized;
    int? after;
    final seen = <int>{};
    for (var page = 0; page < 5; page++) {
      final data = await read(
        'lecturer/sessions/reviewable',
        query: {'limit': 20, 'after': ?after, 'sort_by': 'created_at'},
      );
      if (data['items'] is! List || data['pagination'] is! Map) {
        throw AppFailure.invalidData;
      }
      for (final row in data['items'] as List) {
        if (row is! Map<String, dynamic>) throw AppFailure.invalidData;
        if (!classes.contains(row['course_class_id']) ||
            !['PENDING', 'REVIEWING'].contains(row['status'])) {
          continue;
        }
        final id = row['session_id'];
        final time = DateTime.tryParse(row['created_at']?.toString() ?? '');
        if (id is! int || id <= 0 || time == null) continue;
        final title =
            row['title'] is String && (row['title'] as String).trim().isNotEmpty
            ? row['title'] as String
            : 'Bộ câu hỏi';
        final classCode = row['class_code'] is String
            ? ' · Lớp ${row['class_code']}'
            : '';
        notices.add(
          NotificationItem(
            notificationId: 'academic:review:$id',
            type: 'QUESTION_SESSION',
            title: 'Đề xuất câu hỏi',
            body: '$title$classCode đang chờ hoàn tất duyệt.',
            createdAt: time,
            isSupplemental: true,
            // Never expose the anonymous author as a link to their real profile.
            target: NotificationTarget(type: 'LECTURER_SESSION', id: '$id'),
          ),
        );
      }
      final pagination = data['pagination'] as Map;
      if (pagination['has_next'] == false) break;
      if (pagination['has_next'] != true || (data['items'] as List).isEmpty) {
        throw AppFailure.invalidData;
      }
      final next = pagination['after'];
      if (next is! int || !seen.add(next)) throw AppFailure.invalidData;
      after = next;
    }
  } else if (role == 'STUDENT') {
    final repository = QuestionBankRepository(api);
    int? after;
    final seen = <int>{};
    final summaries = <qb.SubmissionSummary>[];
    for (var page = 0; page < 5; page++) {
      final result = await repository.mySubmissions(
        cancelToken: cancel,
        after: after,
        status: qb.SessionStatus.resolved,
        limit: 20,
      );
      if (!current()) throw AppFailure.unauthorized;
      summaries.addAll(
        result.items.where((s) => s.status == qb.SessionStatus.resolved),
      );
      if (!result.hasNext) break;
      if (result.after == null || !seen.add(result.after!)) {
        throw AppFailure.invalidData;
      }
      after = result.after;
    }
    final ids = summaries.map((s) => s.sessionId).toSet().toList();
    for (var offset = 0; offset < ids.length; offset += 4) {
      final batch = await Future.wait(
        ids.skip(offset).take(4).map((id) async {
          try {
            return await repository.submissionDetail(id, cancelToken: cancel);
          } on AppFailure catch (e) {
            if (e.kind == FailureKind.forbidden ||
                e.kind == FailureKind.notFound) {
              return null;
            }
            rethrow;
          }
        }),
      );
      if (!current()) throw AppFailure.unauthorized;
      for (final detail in batch) {
        if (detail == null || detail.status != qb.SessionStatus.resolved) {
          continue;
        }
        // Use a labeled submission date if the backend omits review time.
        // Never claim that refresh time was the time of approval.
        final time = detail.reviewedAt ?? detail.createdAt;
        if (time == null) continue;
        final accepted = detail.countWith(qb.QuestionReviewStatus.approved);
        final rejected = detail.countWith(qb.QuestionReviewStatus.rejected);
        final remaining = detail.questions.length - accepted - rejected;
        final title = detail.title.isEmpty ? 'Bộ câu hỏi' : detail.title;
        notices.add(
          NotificationItem(
            notificationId: 'academic:result:${detail.sessionId}',
            type: 'QUESTION_SESSION',
            title: 'Kết quả đề xuất',
            body:
                '$title đã được xử lý: $accepted câu được chọn, $rejected câu không được chọn.${remaining > 0 ? ' $remaining câu chưa có kết quả.' : ''}',
            createdAt: time,
            dateLabel: detail.reviewedAt == null ? 'Ngày nộp' : null,
            isSupplemental: true,
            target: NotificationTarget(
              type: 'SESSION',
              id: '${detail.sessionId}',
            ),
          ),
        );
      }
    }
  }
  return notices;
}
