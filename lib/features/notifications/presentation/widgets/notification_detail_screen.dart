import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../../../app/app_scope.dart';
import '../../../../core/errors/app_failure.dart';
import '../../../../core/widgets/app_states.dart';
import '../../data/notification_repository.dart';
import '../../models/notification_item.dart';

class NotificationDetailScreen extends StatefulWidget {
  const NotificationDetailScreen({super.key, required this.notificationId});

  final String notificationId;

  @override
  State<NotificationDetailScreen> createState() =>
      _NotificationDetailScreenState();
}

class _NotificationDetailScreenState extends State<NotificationDetailScreen> {
  final _cancel = CancelToken();
  Future<NotificationDetail>? _detail;

  Future<NotificationDetail> _fetch() {
    final dependencies = AppScope.of(context);
    return NotificationRepository(
      api: dependencies.api,
      cache: dependencies.cache,
      privateStore: dependencies.drafts,
    ).fetchDetail(widget.notificationId, cancelToken: _cancel);
  }

  @override
  void dispose() {
    _cancel.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Chi tiết thông báo')),
    body: SafeArea(
      child: FutureBuilder<NotificationDetail>(
        future: _detail ??= _fetch(),
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const AppLoadingState();
          }
          final detail = snapshot.data;
          if (detail == null) {
            final error = snapshot.error;
            return AppErrorState(
              message: error is AppFailure
                  ? error.message
                  : 'Chưa tải được thông báo.',
              onRetry: () => setState(() {
                _detail = null;
              }),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                detail.item.title,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(
                MaterialLocalizations.of(context)
                    .formatCompactDate(detail.item.createdAt.toLocal()),
              ),
              const SizedBox(height: 12),
              SelectableText(detail.item.body),
              for (final question in detail.confirmedQuestions) ...[
                const Divider(height: 24),
                if (question.subject.isNotEmpty) Text(question.subject),
                if (question.snippet.isNotEmpty)
                  SelectableText(question.snippet),
                if (question.points case final num points) Text('$points điểm'),
              ],
            ],
          );
        },
      ),
    ),
  );
}
