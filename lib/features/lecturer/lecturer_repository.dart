import 'package:dio/dio.dart';

import '../../app/app_dependencies.dart';
import '../../core/errors/app_failure.dart';
import '../question_bank/question_bank_cache.dart';
import '../relationships/social_state.dart';
import 'lecturer_cache.dart';

typedef Record = Map<String, dynamic>;

Record lecturerObject(Object? value) {
  if (value is! Map<String, dynamic>) throw AppFailure.invalidData;
  return Map<String, dynamic>.from(value);
}

List<Record> lecturerItems(Object? value) {
  if (value is! List) throw AppFailure.invalidData;
  return value.map(lecturerObject).toList();
}

int lecturerId(Object? value) {
  final id = value is int ? value : int.tryParse('$value');
  if (id == null || id <= 0) throw AppFailure.invalidData;
  return id;
}

String lecturerText(Object? value) => value is String ? value : '';

String lecturerError(Object error) => error is AppFailure
    ? error.message
    : 'Không thể xử lý dữ liệu. Vui lòng thử lại.';

/// Validate required shapes before persistence/rendering, including disk data.
Object? validateLecturerData(String path, Object? value) {
  if (path == 'lecturer/course-classes/my-classes') {
    for (final row in lecturerItems(value)) {
      lecturerId(row['course_class_id']);
      lecturerId(row['subject_id']);
    }
  } else if (path.endsWith('/students')) {
    for (final row in lecturerItems(value)) {
      lecturerId(row['user_id']);
    }
  } else if (RegExp(r'^lecturer/subjects/\d+/topics$').hasMatch(path)) {
    for (final row in lecturerItems(value)) {
      lecturerId(row['id']);
      if (row['name'] is! String ||
          row['active'] is! bool ||
          row['version'] is! int) {
        throw AppFailure.invalidData;
      }
    }
  } else if (path == 'lecturer/sessions/reviewable' ||
      path == 'lecturer/exams/my-exams') {
    final page = lecturerObject(value);
    for (final row in lecturerItems(page['items'])) {
      lecturerId(row[path.contains('sessions') ? 'session_id' : 'exam_id']);
    }
    final paging = lecturerObject(page['pagination']);
    if (paging['has_next'] is! bool ||
        (paging['has_next'] == true && paging['after'] == null)) {
      throw AppFailure.invalidData;
    }
    if (paging['after'] != null) {
      lecturerId(paging['after']);
    }
  } else if (RegExp(r'^lecturer/sessions/\d+$').hasMatch(path)) {
    final detail = lecturerObject(value);
    if (![
      'PENDING',
      'REVIEWING',
      'RESOLVED',
    ].contains(detail['session_status'])) {
      throw AppFailure.invalidData;
    }
    for (final question in lecturerItems(detail['items'])) {
      lecturerId(question['question_id']);
      lecturerItems(question['options']);
    }
    if (detail['duplicate_warnings'] != null) {
      lecturerItems(detail['duplicate_warnings']);
    }
  } else if (RegExp(r'^lecturer/exams/\d+$').hasMatch(path)) {
    final detail = lecturerObject(value);
    lecturerId(detail['exam_id']);
    for (final question in lecturerItems(detail['questions'])) {
      lecturerId(question['question_id']);
      lecturerItems(question['options']);
    }
  }
  return value;
}

/// Uses the existing account lease, API envelope handling and encrypted cache.
/// Writes are never replayed. A cached response never authorizes a mutation.
class LecturerRepository {
  LecturerRepository(this.dependencies, this.lease)
    : cache = LecturerCache(
        drafts: dependencies.drafts,
        legacy: dependencies.cache,
      ) {
    lease.owner.addListener(_changed);
  }
  final AppDependencies dependencies;
  final SocialLease lease;
  final QuestionBankCache cache;
  final cancel = CancelToken();
  void _changed() {
    if (!lease.active) cancel.cancel();
  }

  Future<Object?> read(String path, {Record? query}) async {
    lease.check();
    final data = await dependencies.api.get<Object?>(
      path,
      query: query,
      decode: (data) => validateLecturerData(path, data),
      cancelToken: cancel,
    );
    lease.check();
    return data;
  }

  Future<void> requireLecturer() async {
    final profile = lecturerObject(await read('users/me'));
    if (lecturerId(profile['user_id']).toString() != lease.userId ||
        profile['role'] != 'LECTURER') {
      throw const AppFailure(
        FailureKind.forbidden,
        'Tài khoản không có quyền giảng viên.',
      );
    }
  }

  Future<Object?> write(
    String path, {
    Record? data,
    String method = 'POST',
  }) async {
    await requireLecturer();
    final result = await dependencies.api.request<Object?>(
      path,
      method: method,
      data: data,
      decode: (value) => value,
      cancelToken: cancel,
    );
    lease.check();
    return result;
  }

  Future<Record> review(int sessionId) async =>
      lecturerObject(await read('lecturer/sessions/$sessionId'));

  Future<List<Record>> duplicateMatches(int sessionId, int questionId) async {
    final items = lecturerItems(
      await read(
        'lecturer/sessions/$sessionId/questions/$questionId/duplicate-matches',
      ),
    );
    for (final question in items) {
      lecturerId(question['question_id']);
      if (question['options'] != null) lecturerItems(question['options']);
    }
    return items;
  }

  Future<void> retryDuplicateCheck(int sessionId, int questionId) async {
    final detail = await _editable(sessionId, questionId);
    final question = lecturerItems(detail['items'])
        .firstWhere((item) => lecturerId(item['question_id']) == questionId);
    if (question['status'] != 'PENDING' ||
        question['can_retry_duplicate_check'] != true) {
      throw const AppFailure(
        FailureKind.rejected,
        'Câu hỏi hiện không thể dò trùng lại.',
      );
    }
    await write('lecturer/questions/$questionId/retry-duplicate-check');
  }

  Future<void> saveTopic(
    int subjectId, {
    required String name,
    required bool active,
    Record? previous,
  }) async {
    final path = 'lecturer/subjects/$subjectId/topics';
    final normalizedName = name.trim();
    if (normalizedName.isEmpty || normalizedName.runes.length > 100) {
      throw const AppFailure(
        FailureKind.rejected,
        'Nhập tên chủ đề từ 1 đến 100 ký tự.',
      );
    }
    if (previous == null) {
      final topics = lecturerItems(await read(path));
      if (topics.any(
        (row) =>
            lecturerText(row['name']).trim().toLowerCase() ==
            normalizedName.toLowerCase(),
      )) {
        throw const AppFailure(
          FailureKind.rejected,
          'Môn học đã có chủ đề này.',
        );
      }
    }
    try {
      final result = lecturerObject(
        await write(
          previous == null ? path : '$path/${lecturerId(previous['id'])}',
          method: previous == null ? 'POST' : 'PUT',
          data: {
            'name': normalizedName,
            'active': active,
            if (previous != null) 'version': previous['version'],
          },
        ),
      );
      final id = lecturerId(result['id']);
      if (previous != null && id != lecturerId(previous['id'])) {
        throw AppFailure.invalidData;
      }
    } on AppFailure catch (error) {
      if (error.statusCode == 412) {
        throw const AppFailure(
          FailureKind.rejected,
          'Chủ đề vừa được cập nhật. Mở lại chủ đề để xem phiên bản mới.',
        );
      }
      rethrow;
    }
  }

  Future<Record> _editable(int sessionId, int? questionId) async {
    final detail = await review(sessionId);
    if (detail['session_status'] == 'RESOLVED') {
      throw const AppFailure(
        FailureKind.rejected,
        'Phiên đã chốt. Vui lòng tải lại để xem kết quả.',
      );
    }
    if (questionId != null &&
        !lecturerItems(detail['items'])
            .any((item) => lecturerId(item['question_id']) == questionId)) {
      throw AppFailure.invalidData;
    }
    return detail;
  }

  Future<void> decide(
    int sessionId,
    int questionId, {
    required bool approve,
    String? reason,
    String? rejectionCode,
  }) async {
    if (!approve &&
        (reason == null ||
            reason.trim().isEmpty ||
            reason.runes.length > 1000)) {
      throw const AppFailure(
        FailureKind.rejected,
        'Nhập lý do từ chối từ 1 đến 1000 ký tự.',
      );
    }
    final detail = await _editable(sessionId, questionId);
    final current = lecturerItems(detail['items'])
        .firstWhere((item) => lecturerId(item['question_id']) == questionId);
    if (current['status'] == (approve ? 'APPROVED' : 'REJECTED') &&
        (approve ||
            (current['rejection_reason'] == reason?.trim() &&
                current['rejection_code'] == rejectionCode))) {
      return;
    }
    await write(
      'lecturer/sessions/${approve ? 'approve' : 'reject'}',
      data: {
        'question_ids': [questionId],
        if (!approve) 'reason': reason!.trim(),
        if (!approve) 'rejection_code': rejectionCode ?? 'OTHER',
      },
    );
  }

  Future<void> edit(int sessionId, int questionId, Record data) async {
    final content = lecturerText(data['content']).trim();
    final options = lecturerItems(data['options']);
    if (content.isEmpty ||
        options.length < 2 ||
        options.any((o) => lecturerText(o['text']).trim().isEmpty) ||
        options.where((o) => o['is_correct'] == true).length != 1) {
      throw const AppFailure(
        FailureKind.rejected,
        'Nhập nội dung, ít nhất 2 lựa chọn và chọn đúng một đáp án.',
      );
    }
    final detail = await _editable(sessionId, questionId);
    final current = lecturerItems(detail['items'])
        .firstWhere((item) => lecturerId(item['question_id']) == questionId);
    // Reconcile identical desired state after a lost response.
    bool sameOptions = false;
    final old = lecturerItems(current['options']);
    if (old.length == options.length) {
      sameOptions = List.generate(
        old.length,
        (i) => [
          'key',
          'text',
          'is_correct',
          'media_url',
          'media_id',
        ].every((key) => old[i][key] == options[i][key]),
      ).every((equal) => equal);
    }
    if (current['content'] == content &&
        lecturerText(current['explanation']) == data['explanation'] &&
        current['difficulty'] == data['difficulty'] &&
        (!data.containsKey('topic_id') ||
            '${data['topic_id']}' == '${current['topic_id']}') &&
        (data['clear_topic'] != true || current['topic_id'] == null) &&
        sameOptions) {
      return;
    }
    await write('lecturer/questions/$questionId', method: 'PUT', data: data);
  }

  Future<void> complete(int sessionId) async {
    final detail = await review(sessionId);
    if (detail['session_status'] == 'RESOLVED') return;
    await write('lecturer/sessions/$sessionId/complete-review');
    final confirmed = await review(sessionId);
    if (confirmed['session_status'] != 'RESOLVED') {
      throw const AppFailure(
        FailureKind.rejected,
        'Chưa hoàn tất duyệt. Hãy tải lại để kiểm tra.',
      );
    }
  }

  void dispose() {
    lease.owner.removeListener(_changed);
    cancel.cancel();
  }
}
