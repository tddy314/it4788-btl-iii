import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:it4788_btl/features/notifications/controllers/supplemental_notifications.dart';
import 'package:it4788_btl/features/notifications/models/notification_item.dart';
import 'package:it4788_btl/features/notifications/presentation/widgets/notification_deep_link_handler.dart';
import 'package:it4788_btl/features/notifications/presentation/widgets/notification_tile.dart';
import 'package:it4788_btl/features/profile/profile_models.dart';

void main() {
  final item = NotificationItem.fromJson({
    'type': 'FRIEND_REQUEST',
    'notification_id': 17,
    'body': 'Nguyễn Ngọc Ánh đã gửi cho bạn lời mời kết bạn',
    'actor': {'user_id': 42, 'full_name': 'Nguyễn Ngọc Ánh'},
    'target': {'type': 'FRIENDSHIP', 'target_id': 919},
    'created_at': '2026-12-29T01:12:10Z',
  });
  testWidgets('Tap request opens sender profile and renders their name once', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        routes: {
          ProfileRoutes.user: (context) => Scaffold(
            body: Text('Profile ${ModalRoute.of(context)!.settings.arguments}'),
          ),
        },
        home: Scaffold(
          body: Builder(
            builder: (context) => NotificationTile(
              notification: item,
              onTap: () => NotificationDeepLinkHandler.handleTap(context, item),
            ),
          ),
        ),
      ),
    );
    expect(find.text(item.body, findRichText: true), findsOneWidget);
    await tester.tap(find.byType(NotificationTile));
    await tester.pumpAndSettle();
    expect(find.text('Profile 42'), findsOneWidget);
  });
  test('Only merge the supplemental copy of the same incoming request', () {
    NotificationItem extra(String id, int seconds) => NotificationItem(
      notificationId: 'friend:$id:$seconds',
      type: 'FRIEND_REQUEST',
      title: '',
      body: '',
      actor: NotificationActor(userId: id, fullName: 'Nguyễn Ngọc Ánh'),
      createdAt: item.createdAt.subtract(Duration(seconds: seconds)),
      isSupplemental: true,
    );
    final other = extra('43', 1), older = extra('42', 180);
    expect(mergeNotificationFeeds([item], [extra('42', 2), other, older]), [
      item,
      other,
      older,
    ]);
    expect(item.isRead, isFalse);
  });
  test('Never treat friendship IDs as profile IDs without a sender', () {
    expect(
      NotificationItem.fromJson({
        'type': 'FRIEND_REQUEST',
        'target': {'type': 'FRIENDSHIP', 'target_id': 919},
      }).navigationTarget,
      isNull,
    );
    expect(
      NotificationItem.fromJson({
        'type': 'FRIEND_REQUEST',
        'target': {'type': 'USER', 'target_id': 42},
      }).navigationTarget?.id,
      '42',
    );
  });
}
