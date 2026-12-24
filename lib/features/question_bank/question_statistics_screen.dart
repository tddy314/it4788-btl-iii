import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../app/app_scope.dart';
import '../../core/errors/app_failure.dart';
import '../../core/widgets/app_states.dart';
import 'question_bank_repository.dart';
import 'question_models.dart';

class QuestionStatisticsScreen extends StatefulWidget {
  const QuestionStatisticsScreen({super.key, required this.questionId});

  final int questionId;

  @override
  State<QuestionStatisticsScreen> createState() =>
      _QuestionStatisticsScreenState();
}

class _QuestionStatisticsScreenState extends State<QuestionStatisticsScreen> {
  final _cancel = CancelToken();
  Future<QuestionStatistics>? _statistics;

  Future<QuestionStatistics> _fetch() =>
      QuestionBankRepository(AppScope.of(context).api)
          .statistics(widget.questionId, cancelToken: _cancel);

  @override
  void dispose() {
    _cancel.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Thống kê câu hỏi')),
    body: SafeArea(
      child: FutureBuilder<QuestionStatistics>(
        future: _statistics ??= _fetch(),
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const AppLoadingState();
          }
          final stats = snapshot.data;
          if (stats == null) {
            final error = snapshot.error;
            return AppErrorState(
              message: error is AppFailure
                  ? error.message
                  : 'Chưa tải được thống kê.',
              onRetry: () => setState(() {
                _statistics = null;
              }),
            );
          }
          final title = Theme.of(context).textTheme.titleMedium;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('Lượt trả lời', style: title),
              if (stats.totalAnswers case final int count)
                Text('Tổng số lượt trả lời · $count'),
              if (stats.totalAnswers != 0 && stats.correctRate != null)
                Text(
                  'Trả lời đúng · ${(stats.correctRate! * 100).toStringAsFixed(1)}%',
                ),
              if (stats.totalAnswers == null && stats.correctRate == null)
                const Text('Chưa có thống kê trả lời.'),
              if (stats.options.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text('Lượt chọn theo phương án'),
                for (final entry in stats.options.entries)
                  Text('${entry.key} · ${entry.value} lượt'),
              ],
              const Divider(height: 32),
              Text('Đánh giá', style: title),
              if (stats.totalRatings case final int count)
                Text('Tổng số lượt đánh giá · $count'),
              if (stats.totalRatings != 0 && stats.averageRating != null)
                Text(
                  'Điểm trung bình · ${stats.averageRating!.toStringAsFixed(1)}/4',
                ),
              if (stats.totalRatings == null && stats.averageRating == null)
                const Text('Chưa có thống kê đánh giá.'),
              for (final entry in stats.ratings.entries)
                Text('${entry.key}/4 · ${entry.value} lượt'),
            ],
          );
        },
      ),
    ),
  );
}
