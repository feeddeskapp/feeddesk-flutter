import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/navigation.dart';
import '../board/board_tab.dart';
import '../board/changelog_tab.dart';
import '../board/roadmap_tab.dart';
import '../chat/chat_tab.dart';
import '../common/sheet_context.dart';
import '../common/widgets.dart';
import '../feedback/my_feedback_view.dart';
import '../feedback_flow.dart';
import '../retention/offer_view.dart';
import '../retention/survey_view.dart';

class FeedDeskHome extends StatefulWidget {
  const FeedDeskHome({super.key, required this.route});

  final ValueListenable<FeedDeskRoute> route;

  @override
  State<FeedDeskHome> createState() => _FeedDeskHomeState();
}

class _FeedDeskHomeState extends State<FeedDeskHome> {
  FeedDeskTab? _selected;
  int _routeSerial = 0;
  bool _myFeedback = false;

  @override
  void initState() {
    super.initState();
    widget.route.addListener(_onRoute);
  }

  @override
  void didUpdateWidget(FeedDeskHome oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.route != widget.route) {
      oldWidget.route.removeListener(_onRoute);
      widget.route.addListener(_onRoute);
    }
  }

  @override
  void dispose() {
    widget.route.removeListener(_onRoute);
    super.dispose();
  }

  void _onRoute() => setState(() {
    _selected = null;
    _myFeedback = false;
    _routeSerial++;
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: FeedDeskSheetContext.of(context).client,
    builder: (context, _) => _build(context),
  );

  Widget _build(BuildContext context) {
    final sheet = FeedDeskSheetContext.of(context);
    final route = widget.route.value;
    final surveyId = route.surveyId;
    if (surveyId != null) {
      return _expanded(
        SurveyView(
          key: ValueKey('survey-$surveyId-$_routeSerial'),
          surveyId: surveyId,
        ),
        null,
      );
    }
    final offer = route.offer;
    if (offer != null) {
      return _expanded(
        OfferView(
          key: ValueKey('offer-${offer.impressionId}-$_routeSerial'),
          offer: offer,
        ),
        null,
      );
    }
    final resolution = route.resolveTabs(sheet.client.availableTabs);
    final tabs = resolution.tabs;
    final initial = route.selectTab(resolution);
    final active = _selected != null && tabs.contains(_selected)
        ? _selected!
        : initial;
    final fromRoute = _selected == null && initial == active;
    final effective = fromRoute ? route : const FeedDeskRoute();
    final strip = resolution.showsTabBar ? _strip(context, tabs, active) : null;
    final showMine =
        active == FeedDeskTab.feedback &&
        (_myFeedback || (fromRoute && route.myFeedback));
    if (showMine) {
      return _expanded(
        MyFeedbackView(
          key: ValueKey('mine-$_routeSerial-${effective.itemId}'),
          initialId: route.myFeedback ? effective.itemId : null,
          onBack: () => setState(() {
            _myFeedback = false;
            _selected = FeedDeskTab.feedback;
          }),
        ),
        strip,
      );
    }
    final content = _tab(active, effective);
    if (active != FeedDeskTab.feedback) return _expanded(content, strip);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?strip,
        Flexible(child: content),
      ],
    );
  }

  Widget _expanded(Widget content, Widget? strip) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : MediaQuery.sizeOf(context).height * 0.85;
        return SizedBox(
          height: height,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ?strip,
              Expanded(child: content),
            ],
          ),
        );
      },
    );
  }

  Widget _tab(FeedDeskTab tab, FeedDeskRoute route) {
    final key = ValueKey('${tab.wireName}-$_routeSerial-${route.itemId}');
    final sheet = FeedDeskSheetContext.of(context);
    return switch (tab) {
      FeedDeskTab.feedback => FeedbackFlow(
        key: key,
        client: sheet.client,
        strings: sheet.strings,
        screenshot: sheet.screenshot,
        initialType: route.feedbackType,
        onClose: sheet.onClose,
        onOpenMyFeedback: () => setState(() => _myFeedback = true),
      ),
      FeedDeskTab.board => BoardTab(
        key: key,
        initialItemId: route.itemId,
        compose: route.compose,
      ),
      FeedDeskTab.roadmap => RoadmapTab(key: key, highlightId: route.itemId),
      FeedDeskTab.changelog => ChangelogTab(
        key: key,
        highlightId: route.itemId,
      ),
      FeedDeskTab.chat => ChatTab(
        key: key,
        conversationId: route.itemId,
        compose: route.compose,
      ),
    };
  }

  Widget _strip(
    BuildContext context,
    List<FeedDeskTab> tabs,
    FeedDeskTab active,
  ) {
    final s = FeedDeskSheetContext.of(context).strings;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: SizedBox(
        height: 40,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              for (final tab in tabs)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ChoiceChip(
                    key: ValueKey('feeddesk.tab.${tab.wireName}'),
                    showCheckmark: false,
                    avatar: Icon(
                      feedDeskTabIcons[tab],
                      size: 18,
                      color: tab == active
                          ? scheme.onSecondaryContainer
                          : scheme.onSurfaceVariant,
                    ),
                    label: Text(s.t('tab.${tab.wireName}')),
                    selected: tab == active,
                    onSelected: (_) => setState(() => _selected = tab),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
