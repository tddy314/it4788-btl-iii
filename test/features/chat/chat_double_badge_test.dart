import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:it4788_btl/app/app_scope.dart';
import 'package:it4788_btl/app/app_shell.dart';
import 'package:it4788_btl/core/network/connection_monitor.dart';
import 'package:it4788_btl/features/chat/controllers/chat_inbox_session.dart';
import 'package:it4788_btl/features/chat/data/shared_stomp.dart';
import 'package:it4788_btl/features/chat/data/chat_changes.dart';
import 'package:it4788_btl/features/chat/models/chat_message.dart';
import 'package:it4788_btl/features/chat/presentation/chat_detail_screen.dart';
import 'package:it4788_btl/features/chat/presentation/widgets/chat_message_bubble.dart';

import '../question_bank/qb_fakes.dart';
import '../lecturer/lecturer_test.dart' show settleReads;
import 'chat_flows_test.dart'
    show TestStomp, TestChatRepository, controller, message;

class Transport extends TestStomp {
  int connects = 0, subscriptions = 0, sends = 0;
  void Function(String, Map<String, dynamic>)? onSend;
  Transport() {
    connected = false;
  }
  @override
  Future<void> connect() async {
    if (!connected) {
      connects++;
      connected = true;
    }
  }

  @override
  String subscribe(String destination, callback) {
    if (!callbacks.containsKey(destination)) subscriptions++;
    return super.subscribe(destination, callback);
  }

  @override
  void send(String destination, Map<String, dynamic> body) {
    sends++;
    onSend?.call(destination, body);
  }
}

Map<String, dynamic> inboxPage(
  int count, {
  bool next = false,
  String? cursor,
  String type = 'DIRECT',
}) => {
  'items': [
    {
      'conversation_id': 1,
      'type': type,
      'name': 'Bạn học',
      'unread_count': count,
    },
  ],
  'pagination': {'has_next': next, 'after': next ? 1 : null},
  'next_cursor': cursor,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Uncorrelated server echo is one visible bubble; draft retained and never replayed', () async {
    final r = TestChatRepository();
    final c = controller(r);
    await c.initialize();
    await c.sendTextMessage('hi');
    r.stomp.emit(message(11, content: 'hi'));
    expect(c.messages, hasLength(2));
    expect(c.visibleMessages, hasLength(1));
    expect(c.visibleMessages.single.messageId, '11');
    expect(c.hasSendingMessages, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 40));
    final pending = c.messages.singleWhere((m) => m.messageId.isEmpty);
    expect(pending.status, MessageStatus.unconfirmed);
    await c.retryFailedMessage(pending);
    expect(r.sends, 1);
    c.dispose();
  });

  test('An explicit late correlation removes both temporary and existing server copies', () async {
    final r = TestChatRepository();
    final c = controller(r);
    await c.initialize();
    await c.sendTextMessage('hi');
    final localId = c.messages.single.clientMsgId;
    r.stomp.emit(message(11, content: 'hi'));
    r.stomp.emit(message(11, content: 'hi', clientId: localId));
    expect(c.messages, hasLength(1));
    expect(c.messages.single.status, MessageStatus.sent);
    r.stomp.emit(message(12, content: 'hi'));
    r.stomp.emit(message(12, content: 'hi'));
    expect(c.visibleMessages, hasLength(2));
    c.dispose();
  });

  test('Shared socket subscribes once and releasing one screen preserves other receivers', () async {
    final transport = Transport();
    final hub = SharedStomp(transport);
    final inbox = hub.lease(), chat = hub.lease();
    var inboxEvents = 0, chatEvents = 0;
    inbox.subscribe('/user/queue/messages', (_) => inboxEvents++);
    chat.subscribe('/user/queue/messages', (_) => chatEvents++);
    await Future.wait([inbox.connect(), chat.connect()]);
    expect(transport.connects, 1);
    expect(transport.subscriptions, 1);
    transport.emit(message(11));
    expect(inboxEvents, 1);
    expect(chatEvents, 1);
    chat.send('/app/chat.send', {'conversation_id': 1});
    expect(transport.sends, 1);
    chat.disconnect();
    transport.emit(message(12));
    expect(inboxEvents, 2);
    expect(chatEvents, 1);
    expect(inbox.isConnected, isTrue);
    await chat.connect();
    transport.emit(message(13));
    expect(inboxEvents, 3);
    expect(chatEvents, 2);
    chat.dispose();
    expect(transport.closed, isFalse);
    hub.dispose();
    expect(transport.closed, isTrue);
  });

  testWidgets(
    'Restored temporary hi and server hi render once, with local timezone',
    (tester) async {
      final h = QbHarness();
      await h.signIn();
      final transport = Transport();
      h.adapter.json('GET', 'conversations', inboxPage(0));
      final server = message(11, content: 'hi');
      h.adapter.json('GET', 'conversations/1/messages', {
        'conversation_id': 1,
        'conversation_type': 'DIRECT',
        'messages': [server],
        'pagination': {'has_next': false},
      });
      await h.drafts.save(
        userId: '7',
        name: 'chat_draft_1',
        data: {
          'text': '',
          'outbox': [
            ChatMessage(
              messageId: '',
              clientMsgId: 'local',
              conversationId: '1',
              senderId: '7',
              senderName: 'Tôi',
              content: 'hi',
              createdAt: DateTime.now(),
              status: MessageStatus.unconfirmed,
            ).toJson(),
          ],
        },
      );
      final inbox = ChatInboxSession(
        h.dependencies,
        transportFactory: () => transport,
      );
      await tester.pumpWidget(
        AppScope(
          dependencies: h.dependencies,
          child: ChatInboxScope(
            session: inbox,
            child: const MaterialApp(
              home: ChatDetailScreen(
                conversationId: '1',
                partnerName: 'Bạn học',
              ),
            ),
          ),
        ),
      );
      await settleReads(tester);
      expect(find.byType(ChatMessageBubble), findsOneWidget);
      expect(find.text('hi'), findsOneWidget);
      await tester.drag(find.text('hi'), const Offset(120, 0));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Hủy trả lời'), findsOneWidget);
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.tap(find.byTooltip('Hủy trả lời'));
      await tester.pump();
      await tester.drag(find.text('hi'), const Offset(0, 100));
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isFalse);
      await tester.drag(find.text('hi'), const Offset(0, -100));
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isTrue);
      expect(find.text('Chưa rõ kết quả gửi.'), findsNothing);
      expect(find.text('Tải lại'), findsNothing);
      final date = DateTime.parse(server['created_at'] as String).toLocal();
      expect(
        find.textContaining(
          '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}',
        ),
        findsOneWidget,
      );
      expect(transport.sends, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      inbox.dispose();
      h.dependencies.dispose();
    },
  );

  testWidgets(
    'Send without socket echo appears in the open chat without Back',
    (tester) async {
      final h = QbHarness();
      await h.signIn();
      h.adapter.json('GET', 'conversations', inboxPage(0));
      void history(List<Map<String, dynamic>> messages) =>
          h.adapter.json('GET', 'conversations/1/messages', {
            'conversation_id': 1,
            'conversation_type': 'DIRECT',
            'messages': messages,
            'pagination': {'has_next': false},
          });
      final previous = List.generate(
        20,
        (index) => message(11 + index, content: 'Nội dung trước đó số $index'),
      );
      history(previous);
      var sends = 0;
      final transport = Transport()
        ..onSend = (destination, body) {
          if (destination != '/app/chat.send') return;
          sends++;
          history([
            ...previous,
            message(31, content: body['content'] as String),
          ]);
        };
      final inbox = ChatInboxSession(
        h.dependencies,
        transportFactory: () => transport,
      );
      await tester.pumpWidget(
        AppScope(
          dependencies: h.dependencies,
          child: ChatInboxScope(
            session: inbox,
            child: const MaterialApp(
              home: ChatDetailScreen(
                conversationId: '1',
                partnerName: 'Bạn học',
              ),
            ),
          ),
        ),
      );
      await settleReads(tester);
      await tester.drag(find.byType(ListView), const Offset(0, 450));
      await tester.pumpAndSettle();
      expect(
        tester.widget<ListView>(find.byType(ListView)).controller!.offset,
        greaterThan(0),
      );
      await tester.enterText(find.byType(TextField), 'Tin nhắn mới');
      await tester.pump();
      await tester.tap(find.byTooltip('Gửi'));
      await settleReads(tester);
      await tester.pump(const Duration(milliseconds: 300));
      await settleReads(tester);
      expect(sends, 1);
      expect(
        tester.widget<ListView>(find.byType(ListView)).controller!.offset,
        0,
      );
      expect(find.text('Tin nhắn mới'), findsOneWidget);
      expect(
        tester.widget<ListView>(find.byType(ListView)).controller!.offset,
        0,
      );
      expect(find.byType(ChatDetailScreen), findsOneWidget);
      expect(sends, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      inbox.dispose();
      h.dependencies.dispose();
    },
  );

  testWidgets(
    'Message dot scans later pages and refreshes from events; offline preserves cache',
    (tester) async {
      final h = QbHarness();
      await h.signIn();
      final transport = Transport();
      h.adapter.on(
        'GET',
        'conversations',
        (r) async => envelope(
          r.queryParameters['cursor'] == 'next'
              ? inboxPage(2)
              : inboxPage(0, next: true, cursor: 'next'),
        ),
      );
      final inbox = ChatInboxSession(
        h.dependencies,
        transportFactory: () => transport,
      );
      await tester.pumpWidget(
        MaterialApp(home: AppShell(hasUnreadMessages: inbox)),
      );
      await settleReads(tester);
      final dot = find.byWidgetPredicate((w) => w is Badge && w.isLabelVisible);
      expect(dot, findsWidgets);
      expect(h.adapter.called('GET', 'conversations'), hasLength(2));
      expect(
        h.adapter.called('GET', 'conversations').last.queryParameters['after'],
        isNull,
      );
      h.connection.change(ConnectionStatus.offline);
      await tester.runAsync(inbox.refresh);
      expect(inbox.value, isTrue);
      h.adapter.json('GET', 'conversations', inboxPage(0));
      h.connection.change(ConnectionStatus.available);
      await settleReads(tester);
      expect(dot, findsNothing);
      h.adapter.json('GET', 'conversations', inboxPage(1));
      transport.emit(message(12));
      transport.emit(message(12));
      await settleReads(tester);
      expect(dot, findsWidgets);
      await tester.pumpWidget(const SizedBox());
      inbox.dispose();
      h.dependencies.dispose();
    },
  );

  testWidgets('Account switch ignores old responses and logout removes dot', (
    tester,
  ) async {
    final h = QbHarness();
    await h.signIn();
    final old = Completer();
    h.adapter.on('GET', 'conversations', (_) async => await old.future);
    final inbox = ChatInboxSession(
      h.dependencies,
      transportFactory: Transport.new,
    );
    await settleReads(tester);
    h.adapter.json('GET', 'conversations', inboxPage(0));
    await tester.runAsync(() => h.signIn('8'));
    await settleReads(tester);
    old.complete(envelope(inboxPage(5)));
    await settleReads(tester);
    expect(inbox.value, isFalse);
    await tester.runAsync(h.session.clear);
    expect(inbox.value, isFalse);
    final requests = h.adapter.requests.length;
    await inbox.refresh();
    expect(h.adapter.requests, hasLength(requests));
    inbox.dispose();
    h.dependencies.dispose();
  });

  testWidgets(
    'Cold offline cache survives; confirmed read refresh clears message badge',
    (tester) async {
      final h = QbHarness();
      await h.signIn();
      await h.drafts.save(
        userId: '7',
        name: 'chat.inbox-unread.v1',
        data: {'unread': true},
      );
      h.connection.change(ConnectionStatus.offline);
      final inbox = ChatInboxSession(
        h.dependencies,
        transportFactory: Transport.new,
      );
      await settleReads(tester);
      expect(inbox.value, isTrue);
      expect(h.adapter.called('GET', 'conversations'), isEmpty);
      h.adapter.json('GET', 'conversations', inboxPage(0));
      h.connection.change(ConnectionStatus.available);
      await settleReads(tester);
      expect(inbox.value, isFalse);
      h.adapter.json('GET', 'conversations', inboxPage(1));
      ChatChanges.inboxChanged('7');
      await settleReads(tester);
      expect(inbox.value, isTrue);
      h.adapter.json('GET', 'conversations', inboxPage(0));
      ChatChanges.inboxChanged('7');
      expect(inbox.value, isTrue);
      await settleReads(tester);
      expect(inbox.value, isFalse);
      inbox.dispose();
      h.dependencies.dispose();
    },
  );

  testWidgets(
    'Read receipt outside chat survives opening history and offline restart',
    (tester) async {
      final h = QbHarness();
      await h.signIn();
      h.adapter.json('GET', 'conversations', inboxPage(0));
      final transport = Transport();
      final inbox = ChatInboxSession(
        h.dependencies,
        transportFactory: () => transport,
      );
      await settleReads(tester);
      transport.emit({
        'type': 'READ_RECEIPT',
        'conversation_id': 1,
        'message_id': 11,
        'user_id': 8,
      });
      transport.emit({
        'type': 'READ_RECEIPT',
        'conversation_id': 1,
        'message_id': 10,
        'user_id': 8,
      });
      transport.emit({
        'type': 'READ_RECEIPT',
        'conversation_id': 1,
        'message_id': 12,
        'user_id': 7,
      });
      await settleReads(tester);
      expect(await inbox.readMarker('1'), '11');
      final r = TestChatRepository()
        ..pending = (Completer<ChatMessagesResponse>()
          ..complete(
            ChatMessagesResponse(
              conversationId: '1',
              messages: [
                ChatMessage.fromJson(message(11)),
                ChatMessage.fromJson(message(12)),
              ],
            ),
          ));
      final c = controller(
        r,
        drafts: h.drafts,
        readMarker: () => inbox.readMarker('1'),
      );
      await c.initialize();
      expect(c.messages.singleWhere((m) => m.messageId == '11').isRead, isTrue);
      expect(
        c.messages.singleWhere((m) => m.messageId == '12').isRead,
        isFalse,
      );
      c.dispose();
      inbox.dispose();
      h.connection.change(ConnectionStatus.offline);
      final reopened = ChatInboxSession(
        h.dependencies,
        transportFactory: Transport.new,
      );
      await settleReads(tester);
      expect(await reopened.readMarker('1'), '11');
      expect(await reopened.readMarker('2'), isNull);
      expect(
        await h.drafts.read(userId: 'other', name: 'chat.read-marker.v1/1'),
        isNull,
      );
      reopened.dispose();
      h.dependencies.dispose();
    },
  );

  testWidgets(
    'A broken pagination cursor never falsely clears a known unread badge',
    (tester) async {
      final h = QbHarness();
      await h.signIn();
      h.adapter.json('GET', 'conversations', inboxPage(1));
      final inbox = ChatInboxSession(
        h.dependencies,
        transportFactory: Transport.new,
      );
      await settleReads(tester);
      expect(inbox.value, isTrue);
      h.adapter.json(
        'GET',
        'conversations',
        inboxPage(0, next: true, cursor: 'repeated'),
      );
      final before = h.adapter.requests.length;
      await tester.runAsync(inbox.refresh);
      expect(inbox.value, isTrue);
      expect(h.adapter.requests.length - before, 2);
      inbox.dispose();
      h.dependencies.dispose();
    },
  );
}
