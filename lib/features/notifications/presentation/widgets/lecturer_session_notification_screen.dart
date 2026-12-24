import 'package:flutter/material.dart';

import '../../../../app/app_scope.dart';
import '../../../../core/errors/app_failure.dart';
import '../../../../core/widgets/app_states.dart';
import '../../../lecturer/lecturer_repository.dart';
import '../../../lecturer/review_screen.dart';
import '../../../relationships/social_state.dart';

/// Re-check role and server permission before opening a cached review notice.
class LecturerSessionNotificationScreen extends StatefulWidget {
  const LecturerSessionNotificationScreen({super.key, required this.sessionId});
  final int sessionId;
  @override
  State<LecturerSessionNotificationScreen> createState() => _State();
}

class _State extends State<LecturerSessionNotificationScreen> {
  SocialChanges? _changes;
  LecturerRepository? _repository;
  Future<void>? _check;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_repository != null) return;
    final d = AppScope.of(context);
    _changes = SocialChanges(d.session);
    _repository = LecturerRepository(d, _changes!.lease());
  }

  Future<void> _resolve() async {
    await _repository!.requireLecturer();
    // The backend enforces that this session belongs to an assigned class.
    await _repository!.review(widget.sessionId);
  }

  @override
  void dispose() {
    _repository?.dispose();
    _changes?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _check ??= _resolve(),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.done &&
          !snapshot.hasError) {
        return ReviewScreen(
          repository: _repository!,
          sessionId: widget.sessionId,
          title: 'Duyệt đề xuất',
        );
      }
      return Scaffold(
        appBar: AppBar(title: const Text('Đề xuất câu hỏi')),
        body:
            snapshot.connectionState == ConnectionState.done &&
                snapshot.hasError
            ? AppErrorState(
                message: snapshot.error is AppFailure
                    ? (snapshot.error! as AppFailure).message
                    : 'Không thể mở đề xuất.',
                onRetry: () {
                  setState(() {
                    _check = null;
                  });
                },
              )
            : const AppLoadingState(),
      );
    },
  );
}
