import '../../app/app_dependencies.dart';
import '../../core/errors/app_failure.dart';
import '../../core/network/connection_monitor.dart';
import '../question_bank/question_models.dart';
import '../question_bank/question_bank_repository.dart';

typedef GameData = Map<String, dynamic>;

enum Challenge {
  participants('Số sinh viên nộp bài', 'participants', 'GAME_1_PARTICIPANTS'),
  approvals(
    'Số câu được duyệt',
    'approved-questions',
    'GAME_2_APPROVED_QUESTIONS',
  ),
  size('Quy mô ngân hàng', 'bank-size', 'GAME_4_SUBJECT_BANK_SIZE'),
  ai('Truy tìm AI', 'submit', 'GAME_6_LLM_IDENTIFICATION');

  const Challenge(this.label, this.endpoint, this.type);
  final String label, endpoint, type;
}

String? aiSessionNotice(GameData session) {
  final start = DateTime.tryParse('${session['start_time']}');
  final end = DateTime.tryParse('${session['end_time']}');
  if (start == null || end == null || !end.isAfter(start)) {
    throw AppFailure.invalidData;
  }
  final now = DateTime.now();
  if (now.isBefore(start)) return 'Mở lúc ${qbFormatDate(start)}';
  if (!now.isBefore(end)) return 'Phiên đã kết thúc';
  return null;
}

String gameName(Object? type) => switch (type) {
  'GAME_3_AUTHOR_CONFIDENCE' => 'Mức độ yêu thích',
  'GAME_5_REPORT_ERROR' => 'Thợ săn lỗi',
  _ =>
    Challenge.values.where((g) => g.type == type).firstOrNull?.label ??
        'Dự đoán',
};

String gameResult(GameData row) {
  if (row['status'] == 'PENDING') return 'Chờ kết quả';
  if (row['status'] != 'RESOLVED') return 'Chưa có kết quả';
  final data = row['actual_data'];
  return switch (data is Map ? data['outcome'] : null) {
    'INSUFFICIENT_RATINGS' => 'Chưa đủ đánh giá',
    'WON' => 'Chính xác',
    'LOST' => 'Chưa chính xác',
    _ => switch (row['is_correct']) {
      true => 'Chính xác',
      false => 'Chưa chính xác',
      _ => 'Đã tổng kết',
    },
  };
}

String vietnamDay(DateTime time) => time
    .toUtc()
    .add(const Duration(hours: 7))
    .toIso8601String()
    .substring(0, 10);

class GameRepository {
  GameRepository(this.d)
    : user = d.session.tokens!.userId,
      generation = d.session.generation,
      bank = QuestionBankRepository(d.api);
  final AppDependencies d;
  final String user;
  final int generation;
  final QuestionBankRepository bank;
  bool get active =>
      d.session.generation == generation && d.session.tokens?.userId == user;
  void guard() {
    if (!active) throw AppFailure.unauthorized;
    if (d.connection.status == ConnectionStatus.offline) {
      throw AppFailure.offline;
    }
  }

  Future<void> student() async {
    guard();
    final profile = await d.api.get('users/me', decode: qbObject);
    if (profile['role'] != 'STUDENT' || profile['user_id'].toString() != user) {
      throw const AppFailure(
        FailureKind.forbidden,
        'Trò chơi dành cho sinh viên.',
      );
    }
  }

  Future<GameData> read(String path, [GameData? query]) {
    guard();
    return d.api.get('games/$path', query: query, decode: qbObject);
  }

  Future<List<GameData>> classes() {
    guard();
    return d.api.get(
      'games/prediction/game-1/classes',
      decode: (data) => qbList(data).map(qbObject).toList(),
    );
  }

  Future<GameData> checkStatus() async {
    final data = await read('check-in');
    if (data['has_checked_in_today'] is! bool ||
        (qbIntOrNull(data['current_streak']) ?? -1) < 0) {
      throw AppFailure.invalidData;
    }
    return data;
  }

  Future<GameData> checkIn() {
    guard();
    return d.api.request(
      'games/check-in',
      method: 'POST',
      decode: (data) {
        final result = qbObject(data);
        qbRequiredInt(result['current_streak']);
        return result;
      },
    );
  }

  Future<GameData> predict(Challenge game, GameData body) {
    guard();
    return d.api.request(
      'games/prediction/${game.endpoint}',
      method: 'POST',
      data: body,
      decode: (data) {
        final result = qbObject(data);
        qbRequiredInt(result['prediction_id']);
        if (result['game_type'] != game.type ||
            result['target_id'] != body[targetKey(game)]) {
          throw AppFailure.invalidData;
        }
        return result;
      },
    );
  }

  static String targetKey(Challenge game) => switch (game) {
    Challenge.participants => 'course_class_id',
    Challenge.approvals => 'session_id',
    Challenge.size => 'subject_id',
    Challenge.ai => 'minigame_session_id',
  };
  Future<GameData?> draft(String key) => d.drafts.read(userId: user, name: key);
  Future<void> save(String key, GameData value) =>
      d.drafts.save(userId: user, name: key, data: value);
  Future<void> clear(String key) => d.drafts.remove(userId: user, name: key);

  // Only an exact game and target can settle a previous ambiguous write.
  Future<bool> submitted(Challenge game, int id) async {
    if (game == Challenge.participants) {
      final row = (await classes())
          .where((e) => e['course_class_id'] == id)
          .firstOrNull;
      if (row == null || row['already_predicted'] is! bool) {
        throw AppFailure.invalidData;
      }
      return row['already_predicted'] == true;
    }
    int? after;
    final seen = <int>{};
    for (int i = 0; i < 20; i++) {
      final page = await read('my-predictions', {'limit': 50, 'after': ?after});
      if (page['contents'] is! List) throw AppFailure.invalidData;
      if (qbList(page['contents'])
          .map(qbObject)
          .any(
            (r) =>
                r['game_type'] == game.type &&
                r['target_id'] == id &&
                (game != Challenge.size || r['status'] == 'PENDING'),
          )) {
        return true;
      }
      final pagination = qbObject(page['pagination']);
      if (pagination['has_next'] == false) return false;
      after = qbRequiredInt(pagination['after']);
      if (!seen.add(after)) break;
    }
    throw const AppFailure(
      FailureKind.invalidData,
      'Chưa kiểm tra hết lịch sử. Hãy thử lại.',
    );
  }
}

String gameError(Object e) =>
    e is AppFailure ? e.message : 'Chưa tải được dữ liệu. Hãy thử lại.';
