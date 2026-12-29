import 'rating_stars.dart';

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
          final scheme = Theme.of(context).colorScheme;
          final rate = stats.totalAnswers == 0 ? null : stats.correctRate;
          final average = stats.totalRatings == 0 ? null : stats.averageRating;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              _Panel(
                icon: Icons.insights_rounded,
                title: 'Lượt trả lời',
                accent: scheme.primary,
                children: [
                  Row(
                    children: [
                      if (rate != null) ...[
                        SizedBox.square(
                          dimension: 64,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Positioned.fill(
                                child: CircularProgressIndicator(
                                  value: rate,
                                  strokeCap: StrokeCap.round,
                                  strokeWidth: 6,
                                  backgroundColor:
                                      scheme.surfaceContainerHighest,
                                  color: const Color(0xff24b883),
                                ),
                              ),
                              const Icon(
                                Icons.check_rounded,
                                color: Color(0xff24b883),
                                size: 30,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 18),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (rate != null)
                              Text(
                                'Trả lời đúng · ${(rate * 100).toStringAsFixed(1)}%',
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            if (stats.totalAnswers case final int count)
                              Text('Tổng số lượt trả lời · $count'),
                            if (rate == null && stats.totalAnswers == null)
                              const Text('Chưa có thống kê trả lời.'),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (stats.options.isNotEmpty) ...[
                    const Divider(height: 32),
                    const Text('Lượt chọn theo phương án'),
                    _Bars(stats.options, scheme.primary),
                  ],
                ],
              ),
              const SizedBox(height: 16),
              _Panel(
                icon: Icons.star_rounded,
                title: 'Đánh giá',
                accent: ratingGold,
                children: [
                  if (average != null) ...[
                    Wrap(
                      spacing: 12,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${average.toStringAsFixed(1)}/4',
                          style: Theme.of(context).textTheme.headlineMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        RatingStars(average, size: 28),
                      ],
                    ),
                  ],
                  if (stats.totalRatings case final int count)
                    Text('Tổng số lượt đánh giá · $count'),
                  if (stats.totalRatings == null && average == null)
                    const Text('Chưa có thống kê đánh giá.'),
                  _Bars(stats.ratings, ratingGold, stars: true),
                ],
              ),
            ],
          );
        },
      ),
    ),
  );
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.icon,
    required this.title,
    required this.accent,
    required this.children,
  });
  final IconData icon;
  final String title;
  final Color accent;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: accent.withValues(alpha: .13),
                  child: Icon(icon, color: accent, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _Bars extends StatelessWidget {
  const _Bars(this.values, this.color, {this.stars = false});
  final Map<String, int> values;
  final Color color;
  final bool stars;
  @override
  Widget build(BuildContext context) {
    final total = values.values.fold<int>(0, (a, b) => a + b);
    final entries = values.entries.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in stars ? entries.reversed : entries) ...[
          const SizedBox(height: 12),
          Text(
            '${entry.key}${stars ? '/4' : ''} · ${entry.value} lượt',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: total == 0 ? 0 : entry.value / total,
            color: color,
            minHeight: 7,
            borderRadius: BorderRadius.circular(6),
            backgroundColor: Theme.of(context)
                .colorScheme
                .surfaceContainerHighest,
          ),
        ],
      ],
    );
  }
}
