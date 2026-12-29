import 'package:flutter/material.dart';

import '../../../badges/badges_screen.dart';
import '../../../profile/profile_models.dart';
import '../../../lecturer/academic_workspace.dart';
import '../../models/notification_item.dart';
import 'session_notification_screen.dart';
import '../../../question_bank/submission_detail_screen.dart';
import 'lecturer_session_notification_screen.dart';
import 'notification_detail_screen.dart';

class NotificationDeepLinkHandler {
  static final _opening = Expando<bool>();
  static Future<void> handleTap(
    BuildContext context,
    NotificationItem item,
  ) async {
    final target = item.navigationTarget;
    final navigator = Navigator.of(context);
    if (_opening[navigator] == true) return;
    if (!item.isSupplemental &&
        RegExp(r'^[1-9][0-9]*$').hasMatch(item.notificationId) &&
        (target == null ||
            const {
              'GAME5_SEMESTER_RECAP',
              'QUESTION_ERROR_PENALTY',
              'REPORT_REVIEWED',
              'MODERATION_NOTICE',
            }.contains(item.type.toUpperCase()))) {
      _opening[navigator] = true;
      try {
        await navigator.push(
          MaterialPageRoute<void>(
            builder: (_) => _NotificationPage(
              child: NotificationDetailScreen(
                notificationId: item.notificationId,
              ),
            ),
          ),
        );
      } finally {
        _opening[navigator] = false;
      }
      return;
    }
    if (target == null) return;
    if (!RegExp(r'^[1-9][0-9]*$').hasMatch(target.id)) {
      _unavailable(context);
      return;
    }
    _opening[navigator] = true;
    try {
      switch (target.type.toUpperCase()) {
        case 'BADGE':
          await navigator.push(
            MaterialPageRoute<void>(
              builder: (_) => _NotificationPage(
                child: BadgesScreen.detail(badgeId: int.parse(target.id)),
              ),
            ),
          );
        case 'LECTURER_SESSION':
          if (!item.isSupplemental) {
            _unavailable(context);
            return;
          }
          await navigator.push(
            MaterialPageRoute<void>(
              builder: (_) => _NotificationPage(
                child: LecturerSessionNotificationScreen(
                  sessionId: int.parse(target.id),
                ),
              ),
            ),
          );
        case 'CHAT':
        case 'MESSAGE':
        case 'CONVERSATION':
          await navigator.pushNamed(
            '/chat',
            arguments: {'conversationId': target.id},
          );
        case 'POST':
          await navigator.pushNamed(
            '/posts/detail',
            arguments: {'postId': target.id},
          );
        case 'QUESTION_SESSION':
        case 'SESSION':
          await navigator.push(
            MaterialPageRoute<void>(
              builder: (_) => _NotificationPage(
                child: Scaffold(
                  body: AcademicWorkspace(
                    sessionBuilder: (lecturer) {
                      final id = int.parse(target.id);
                      if (lecturer) {
                        return LecturerSessionNotificationScreen(sessionId: id);
                      }
                      return item.isSupplemental
                          ? SubmissionDetailScreen(sessionId: id)
                          : SessionNotificationScreen(sessionId: id);
                    },
                  ),
                ),
              ),
            ),
          );
        case 'FRIEND_REQUEST':
        case 'PROFILE':
        case 'USER':
          await navigator.pushNamed(ProfileRoutes.user, arguments: target.id);
        case 'QUESTION':
          // A question ID alone only permits navigation to the catalog.
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              duration: Duration(seconds: 2),
              content: Text('Chọn bộ câu hỏi để xem nội dung liên quan.'),
            ),
          );
          await navigator.push(
            MaterialPageRoute<void>(
              builder: (_) => _NotificationPage(
                child: Scaffold(
                  appBar: AppBar(title: const Text('Ngân hàng')),
                  body: const AcademicWorkspace(openCatalog: true),
                ),
              ),
            ),
          );
        default:
          _unavailable(context);
      }
    } catch (_) {
      if (context.mounted) _unavailable(context);
    } finally {
      _opening[navigator] = false;
    }
  }

  static void _unavailable(BuildContext context) =>
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Nội dung này không còn tồn tại hoặc chưa có trang tương ứng.',
          ),
        ),
      );
}

// Keep the route inside system insets even while its async target changes.
class _NotificationPage extends StatelessWidget {
  const _NotificationPage({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.viewPaddingOf(context);
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        minimum: EdgeInsets.only(top: insets.top),
        child: ClipRect(child: child),
      ),
    );
  }
}
