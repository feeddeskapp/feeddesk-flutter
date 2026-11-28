import 'dart:convert';

import 'package:feeddesk_flutter/feeddesk_flutter.dart';
import 'package:feeddesk_flutter/src/core/models.dart';
import 'package:feeddesk_flutter/src/core/navigation.dart';
import 'package:feeddesk_flutter/src/feeddesk_client.dart';
import 'package:feeddesk_flutter/src/i18n/feeddesk_strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'home_tabs_test.dart' show pumpTabs;
import 'support/fakes.dart';

class WindowPresenter implements FeedDeskPresenter {
  final List<FeedDeskRoute> routes = [];
  bool open = false;

  @override
  bool get isPresenting => open;

  @override
  void present(FeedDeskRoute route) {
    routes.add(route);
    open = true;
  }

  @override
  void dismiss() => open = false;
}

const _all = FeedDeskTab.values;

void main() {
  group('FeedDeskTabResolution', () {
    test('keeps the requested order and drops duplicates', () {
      final resolution = FeedDeskTabResolution.resolve(
        visible: _all,
        requested: const [
          FeedDeskTab.chat,
          FeedDeskTab.feedback,
          FeedDeskTab.chat,
        ],
      );
      expect(resolution.tabs, [FeedDeskTab.chat, FeedDeskTab.feedback]);
      expect(resolution.restricted, isTrue);
      expect(resolution.showsTabBar, isTrue);
      expect(resolution.select(null), FeedDeskTab.chat);
      expect(resolution.select(FeedDeskTab.feedback), FeedDeskTab.feedback);
      expect(resolution.select(FeedDeskTab.board), FeedDeskTab.chat);
    });

    test('filters out tabs the server hides', () {
      final resolution = FeedDeskTabResolution.resolve(
        visible: const [FeedDeskTab.feedback, FeedDeskTab.roadmap],
        requested: const [FeedDeskTab.chat, FeedDeskTab.roadmap],
      );
      expect(resolution.tabs, [FeedDeskTab.roadmap]);
      expect(resolution.showsTabBar, isFalse);
    });

    test('empty intersection falls back to all visible tabs', () {
      final resolution = FeedDeskTabResolution.resolve(
        visible: const [FeedDeskTab.feedback, FeedDeskTab.board],
        requested: const [FeedDeskTab.chat],
      );
      expect(resolution.tabs, [FeedDeskTab.feedback, FeedDeskTab.board]);
      expect(resolution.restricted, isFalse);
      expect(resolution.fellBack, isTrue);
    });

    test('unrestricted keeps today behaviour', () {
      final single = FeedDeskTabResolution.resolve(
        visible: const [FeedDeskTab.feedback],
      );
      expect(single.tabs, [FeedDeskTab.feedback]);
      expect(single.showsTabBar, isFalse);
      expect(single.fellBack, isFalse);
      expect(FeedDeskTabResolution.resolve(visible: const []).tabs, [
        FeedDeskTab.feedback,
      ]);
    });

    test(
      'route selects the first restricted tab even with a feedback type',
      () {
        const route = FeedDeskRoute(
          feedbackType: FeedbackType.bug,
          restriction: [FeedDeskTab.chat, FeedDeskTab.feedback],
        );
        expect(route.selectTab(route.resolveTabs(_all)), FeedDeskTab.chat);
        const plain = FeedDeskRoute(feedbackType: FeedbackType.bug);
        expect(plain.selectTab(plain.resolveTabs(_all)), FeedDeskTab.feedback);
      },
    );

    test('support rows', () {
      expect(
        FeedDeskTabResolution.supportRows(
          configKnown: false,
          visible: _all,
          requested: const [FeedDeskTab.chat],
        ),
        [FeedDeskTab.feedback],
      );
      expect(
        FeedDeskTabResolution.supportRows(configKnown: true, visible: const []),
        [FeedDeskTab.feedback],
      );
      expect(
        FeedDeskTabResolution.supportRows(configKnown: true, visible: _all),
        _all,
      );
      expect(
        FeedDeskTabResolution.supportRows(
          configKnown: true,
          visible: const [FeedDeskTab.feedback, FeedDeskTab.chat],
          requested: const [
            FeedDeskTab.chat,
            FeedDeskTab.roadmap,
            FeedDeskTab.chat,
            FeedDeskTab.feedback,
          ],
        ),
        [FeedDeskTab.chat, FeedDeskTab.feedback],
      );
      expect(
        FeedDeskTabResolution.supportRows(
          configKnown: true,
          visible: const [FeedDeskTab.feedback],
          requested: const [FeedDeskTab.chat],
        ),
        isEmpty,
      );
    });
  });

  group('restriction lifecycle', () {
    late FeedDeskClient client;
    late WindowPresenter presenter;

    setUp(() {
      final backend = FakeBackend((request, _) => FakeBackend.identifyOk());
      client = FeedDeskClient(
        const FeedDeskOptions(key: 'pk_test', captureErrors: false),
        httpClient: backend.client,
        store: MemoryStore(),
        deviceContext: FakeDeviceContext(),
        accelerationSource: () => const Stream<List<double>>.empty(),
        engagementApi: FakeEngagementApi(),
        warmUpDelay: null,
      );
      client.session.config.value = const RemoteConfig(
        chatEnabled: true,
        boardEnabled: true,
        roadmapEnabled: true,
        changelogEnabled: true,
      );
      presenter = WindowPresenter();
      client.attachPresenter(presenter);
    });

    tearDown(() => client.dispose());

    test('exclusive show restricts and a new show replaces it', () {
      client.show(tab: FeedDeskTab.roadmap, exclusive: true);
      expect(client.activeTabRestriction, [FeedDeskTab.roadmap]);

      client.show(tabs: const [FeedDeskTab.chat, FeedDeskTab.feedback]);
      expect(client.activeTabRestriction, [
        FeedDeskTab.chat,
        FeedDeskTab.feedback,
      ]);

      client.show();
      expect(presenter.routes, hasLength(3));
      expect(client.activeTabRestriction, isNull);

      client.show();
      expect(presenter.routes, hasLength(3));

      client.show(tab: FeedDeskTab.board);
      expect(client.activeTabRestriction, isNull);
      expect(presenter.routes.last.tab, FeedDeskTab.board);
    });

    test('closing the window resets the restriction', () {
      client.show(tab: FeedDeskTab.roadmap, exclusive: true);
      client.hide();
      expect(client.activeTabRestriction, isNull);
      client.show();
      expect(presenter.routes.last.restriction, isNull);
    });

    test('push, deep link and openChat present unrestricted', () {
      client.show(tab: FeedDeskTab.roadmap, exclusive: true);
      client.openChat(conversationId: 'c1');
      expect(client.activeTabRestriction, isNull);
      expect(presenter.routes.last.tab, FeedDeskTab.chat);

      client.show(tab: FeedDeskTab.roadmap, exclusive: true);
      expect(
        client.handleNotification({
          'feeddesk': jsonEncode({'type': 'chat', 'id': 'c2'}),
        }),
        isTrue,
      );
      expect(client.activeTabRestriction, isNull);
      expect(presenter.routes.last.tab, FeedDeskTab.chat);
      expect(
        presenter.routes.last
            .resolveTabs(client.availableTabs)
            .tabs
            .contains(FeedDeskTab.chat),
        isTrue,
      );

      client.show(tab: FeedDeskTab.chat, exclusive: true);
      expect(client.handleDeepLink(Uri.parse('feeddesk://roadmap/r1')), isTrue);
      expect(client.activeTabRestriction, isNull);
      expect(presenter.routes.last.tab, FeedDeskTab.roadmap);
    });

    test('warns once when no requested tab is visible', () {
      final logs = <String?>[];
      final previous = debugPrint;
      debugPrint = (message, {wrapWidth}) => logs.add(message);
      addTearDown(() => debugPrint = previous);
      client.session.config.value = const RemoteConfig();
      client.show(tab: FeedDeskTab.chat, exclusive: true);
      client.session.config.value = const RemoteConfig(boardEnabled: true);
      expect(logs.where((m) => m!.contains('requested tabs')), hasLength(1));
    });
  });

  group('widgets', () {
    testWidgets(
      'single restricted tab hides the tab bar and keeps the tab header',
      (tester) async {
        final env = await pumpTabs(tester);
        env.client.show(tab: FeedDeskTab.changelog, exclusive: true);
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('feeddesk.tab.board')), findsNothing);
        expect(
          find.byKey(const ValueKey('feeddesk.tab.changelog')),
          findsNothing,
        );
        expect(find.byKey(const ValueKey('feeddesk.title')), findsNothing);
        expect(find.text('Koyu tema geldi'), findsOneWidget);

        env.client.show(tabs: const [FeedDeskTab.board, FeedDeskTab.changelog]);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('feeddesk.tab.board')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('feeddesk.tab.changelog')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('feeddesk.tab.chat')), findsNothing);
        expect(find.byKey(const ValueKey('feeddesk.title')), findsNothing);

        env.client.show();
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('feeddesk.tab.chat')), findsOneWidget);
      },
    );

    testWidgets(
      'support section lists visible tabs and opens one exclusively',
      (tester) async {
        final env = await pumpTabs(tester);
        await tester.pumpWidget(
          FeedDeskScope(
            client: env.client,
            showLauncher: false,
            child: MaterialApp(
              home: Scaffold(
                body: ListView(
                  children: [
                    FeedDeskSupportSection(
                      client: env.client,
                      tabs: const [
                        FeedDeskTab.chat,
                        FeedDeskTab.roadmap,
                        FeedDeskTab.chat,
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        expect(
          find.byKey(const ValueKey('feeddesk.support.feedback')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('feeddesk.support.chat')),
          findsNothing,
        );

        await env.client.session.token();
        await tester.pump();
        final tiles = tester
            .widgetList<ListTile>(find.byType(ListTile))
            .map((tile) => tile.key)
            .toList();
        expect(tiles, const [
          ValueKey('feeddesk.support.chat'),
          ValueKey('feeddesk.support.roadmap'),
        ]);
        expect(find.text('Destek'), findsOneWidget);
        expect(find.text('Ekibimizle doğrudan mesajlaşın'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('feeddesk.support.unread')),
          findsNothing,
        );

        env.client.chatUnreadCount.value = 2;
        await tester.pump();
        expect(
          find.byKey(const ValueKey('feeddesk.support.unread')),
          findsOneWidget,
        );
        expect(
          tester.getSemantics(
            find.byKey(const ValueKey('feeddesk.support.chat')),
          ),
          matchesSemantics(
            label: 'Bize yaz',
            hint: 'Ekibimizle doğrudan mesajlaşın',
            value: '2 okunmamış',
            isButton: true,
            hasTapAction: true,
          ),
        );

        await tester.tap(
          find.byKey(const ValueKey('feeddesk.support.roadmap')),
        );
        await tester.pumpAndSettle();
        expect(env.client.activeTabRestriction, [FeedDeskTab.roadmap]);
        expect(find.byKey(const ValueKey('feeddesk.tab.board')), findsNothing);
      },
    );

    testWidgets('support section options and right-to-left layout', (
      tester,
    ) async {
      final env = await pumpTabs(tester, language: 'ar');
      await env.client.session.token();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                FeedDeskSupportSection(
                  client: env.client,
                  title: 'Help',
                  showDescriptions: false,
                  tabs: const [FeedDeskTab.feedback],
                ),
                FeedDeskSupportSection(
                  client: env.client,
                  showTitle: false,
                  tabs: const [FeedDeskTab.board],
                ),
              ],
            ),
          ),
        ),
      );
      final ar = FeedDeskStrings('ar');
      expect(find.text('Help'), findsOneWidget);
      expect(find.text(ar.t('support.title')), findsNothing);
      expect(find.text(ar.t('support.feedback.description')), findsNothing);
      expect(find.text(ar.t('support.board.description')), findsOneWidget);
      final tile = find.byKey(const ValueKey('feeddesk.support.feedback'));
      expect(Directionality.of(tester.element(tile)), TextDirection.rtl);
    });

    testWidgets(
      'support section renders nothing when no requested tab is visible',
      (tester) async {
        final env = await pumpTabs(tester);
        await env.client.session.token();
        env.client.session.config.value = const RemoteConfig();
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: FeedDeskSupportSection(
                client: env.client,
                tabs: const [FeedDeskTab.chat],
              ),
            ),
          ),
        );
        expect(find.byKey(const ValueKey('feeddesk.support')), findsNothing);
        expect(find.text('Destek'), findsNothing);
      },
    );
  });
}
