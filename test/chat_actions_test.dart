import 'package:feeddesk_flutter/feeddesk_flutter.dart';
import 'package:feeddesk_flutter/src/core/chat/chat_action.dart';
import 'package:feeddesk_flutter/src/core/chat/chat_models.dart';
import 'package:feeddesk_flutter/src/i18n/feeddesk_strings.dart';
import 'package:feeddesk_flutter/src/ui/chat/chat_thread_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'home_tabs_test.dart' show pumpTabs;

Map<String, Object?> _teamMessage(String id, List<Object?> actions) => {
  'id': id,
  'conversationId': 'c1',
  'sender': 'team',
  'kind': 'text',
  'body': null,
  'payload': {'actions': actions},
  'createdAt': DateTime.now().toUtc().toIso8601String(),
  'senderName': 'Ayşe',
  'attachments': [],
};

void main() {
  group('ChatAction.parse', () {
    test('keeps known open targets in order and drops the rest', () {
      final actions = ChatAction.parse({
        'actions': [
          {'type': 'open', 'target': 'roadmap'},
          {'type': 'open', 'target': 'bug'},
          {'type': 'open', 'target': 'roadmap'},
          {'type': 'open', 'target': 'chat'},
          {'type': 'link', 'target': 'board'},
          'board',
          {'target': 'changelog'},
        ],
      });
      expect(actions.map((a) => a.target), [
        ChatActionTarget.roadmap,
        ChatActionTarget.bug,
      ]);
    });

    test('tolerates missing or malformed payloads', () {
      expect(ChatAction.parse(const {}), isEmpty);
      expect(ChatAction.parse(const {'actions': 'roadmap'}), isEmpty);
      expect(ChatAction.parse(const {'actions': null}), isEmpty);
    });

    test('maps targets to routes and labels', () {
      const bug = ChatAction(ChatActionTarget.bug);
      expect(bug.route.tab, FeedDeskTab.feedback);
      expect(bug.route.feedbackType, FeedbackType.bug);
      expect(bug.labelKey, 'type.bug.title');
      const board = ChatAction(ChatActionTarget.board);
      expect(board.route.tab, FeedDeskTab.board);
      expect(board.route.feedbackType, isNull);
      expect(board.labelKey, 'tab.board');
      final strings = FeedDeskStrings('en');
      for (final target in ChatActionTarget.values) {
        expect(strings.t(target.labelKey), isNot(target.labelKey));
      }
    });

    test('only team text messages carry actions', () {
      final payload = {
        'actions': [
          {'type': 'open', 'target': 'roadmap'},
        ],
      };
      ChatMessage message(String sender, String kind) => ChatMessage.fromJson({
        'id': 'm',
        'conversationId': 'c1',
        'sender': sender,
        'kind': kind,
        'payload': payload,
        'createdAt': DateTime.now().toUtc().toIso8601String(),
      });
      expect(message('team', 'text').actions, hasLength(1));
      expect(message('end_user', 'text').actions, isEmpty);
      expect(message('team', 'offer').actions, isEmpty);
      expect(message('system', 'system').actions, isEmpty);
    });
  });

  testWidgets('team action buttons open the matching widget section', (
    tester,
  ) async {
    final env = await pumpTabs(tester);
    env.client.openChat();
    await tester.pumpAndSettle();

    env.socket.server('message', {
      'conversationId': 'c1',
      'message': _teamMessage('m2', [
        {'type': 'open', 'target': 'bug'},
        {'type': 'open', 'target': 'roadmap'},
        {'type': 'open', 'target': 'changelog'},
        {'type': 'open', 'target': 'unknown'},
      ]),
    });
    await tester.pumpAndSettle();

    final tr = FeedDeskStrings('tr');
    final bug = find.byKey(const ValueKey('feeddesk.chat.action.m2.bug'));
    expect(bug, findsOneWidget);
    expect(
      find.descendant(of: bug, matching: find.text(tr.t('type.bug.title'))),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('feeddesk.chat.action.m2.changelog')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('feeddesk.chat.action.m2.roadmap')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('feeddesk.chat.action.m2.unknown')),
      findsNothing,
    );

    await tester.tap(bug);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('feeddesk.chat.input')), findsNothing);
    expect(find.byKey(const ValueKey('feeddesk.title')), findsOneWidget);
    expect(find.text(tr.t('type.bug.title')), findsWidgets);
  });

  testWidgets('hides buttons for sections the server turned off', (
    tester,
  ) async {
    final strings = FeedDeskStrings('en');
    final message = ChatMessage.fromJson(
      _teamMessage('m4', [
        {'type': 'open', 'target': 'roadmap'},
        {'type': 'open', 'target': 'feedback'},
      ]),
    );
    const visible = [FeedDeskTab.feedback, FeedDeskTab.chat];
    ChatAction? tapped;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatBubble(
            message: message,
            strings: strings,
            actions: [
              for (final action in message.actions)
                if (visible.contains(action.tab)) action,
            ],
            onAction: (action) => tapped = action,
          ),
        ),
      ),
    );
    expect(
      find.byKey(const ValueKey('feeddesk.chat.action.m4.roadmap')),
      findsNothing,
    );
    await tester.tap(
      find.byKey(const ValueKey('feeddesk.chat.action.m4.feedback')),
    );
    expect(tapped?.target, ChatActionTarget.feedback);
    expect(find.text(strings.t('tab.feedback')), findsOneWidget);
  });

  testWidgets('old offer messages render as a team message with the body', (
    tester,
  ) async {
    final message = ChatMessage.fromJson({
      ..._teamMessage('m5', []),
      'kind': 'offer',
      'body': 'Size özel %50',
      'payload': {'impressionId': 'imp-1', 'offeringId': 'winback'},
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatBubble(message: message, strings: FeedDeskStrings('tr')),
        ),
      ),
    );
    expect(find.text('Size özel %50'), findsOneWidget);
  });

  testWidgets('changelog action switches tabs inside an open widget', (
    tester,
  ) async {
    final env = await pumpTabs(tester);
    env.client.show(tab: FeedDeskTab.chat, exclusive: true);
    env.client.openChat();
    await tester.pumpAndSettle();

    env.socket.server('message', {
      'conversationId': 'c1',
      'message': _teamMessage('m3', [
        {'type': 'open', 'target': 'changelog'},
      ]),
    });
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('feeddesk.chat.action.m3.changelog')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Koyu tema geldi'), findsOneWidget);
    expect(find.byKey(const ValueKey('feeddesk.chat.input')), findsNothing);
  });
}
