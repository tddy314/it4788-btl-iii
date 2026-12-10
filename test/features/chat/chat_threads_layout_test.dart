import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:it4788_btl/app/theme/app_theme.dart';
import 'package:it4788_btl/core/widgets/app_network_image.dart';
import 'package:it4788_btl/features/chat/models/chat_message.dart';
import 'package:it4788_btl/features/chat/presentation/widgets/chat_input_bar.dart';
import 'package:it4788_btl/features/chat/presentation/widgets/chat_message_bubble.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets(
      'Chat remains readable at narrow width and large font (${dark ? 'dark' : 'light'})',
      (tester) async {
        tester.view.physicalSize = const Size(320, 700);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final sent = <String>[];
        ChatMessage incoming(String id, String text) => ChatMessage(
          messageId: id,
          clientMsgId: id,
          conversationId: '1',
          senderId: '8',
          senderName: 'Bạn học',
          content: text,
          createdAt: DateTime(2026, 12, 5, 15),
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? AppTheme.dark : AppTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(1.6)),
              child: child!,
            ),
            home: Scaffold(
              body: Column(
                children: [
                  Expanded(
                    child: ListView(
                      children: [
                        ChatMessageBubble(
                          message: incoming('1', 'Chào bạn!'),
                          currentUserId: '7',
                          onRetry: () {},
                          showAvatar: false,
                          showTime: false,
                          showStatus: false,
                          groupedWithNewer: true,
                        ),
                        ChatMessageBubble(
                          message: incoming(
                            '2',
                            'Mình cùng ôn tập môn phát triển ứng dụng nhé.',
                          ),
                          currentUserId: '7',
                          onRetry: () {},
                          showTime: false,
                          showStatus: false,
                          groupedWithOlder: true,
                        ),
                        ChatMessageBubble(
                          message: ChatMessage(
                            messageId: '3',
                            clientMsgId: '3',
                            conversationId: '1',
                            senderId: '7',
                            senderName: 'Tôi',
                            content: 'Được nhé!',
                            createdAt: DateTime(2026, 12, 5, 15, 1),
                            isRead: true,
                          ),
                          currentUserId: '7',
                          onRetry: () {},
                          showTime: false,
                        ),
                      ],
                    ),
                  ),
                  ChatInputBar(
                    initialText: '',
                    onTextChanged: (_) {},
                    onSendText: (text) async {
                      sent.add(text);
                      return true;
                    },
                    onPickImage: () {},
                  ),
                ],
              ),
            ),
          ),
        );
        expect(find.byType(AppAvatar), findsOneWidget);
        expect(find.text('Đã xem'), findsOneWidget);
        expect(find.textContaining('Chưa rõ'), findsNothing);
        await tester.enterText(find.byType(TextField), 'Xin chào 👋');
        await tester.pump();
        await tester.tap(find.byTooltip('Gửi'));
        await tester.pump();
        expect(sent, ['Xin chào 👋']);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          isEmpty,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
