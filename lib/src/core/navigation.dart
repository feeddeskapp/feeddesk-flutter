import 'models.dart';
import 'push/feeddesk_link.dart';
import 'retention/retention_api.dart';

enum FeedDeskTab {
  feedback('feedback'),
  board('board'),
  roadmap('roadmap'),
  changelog('changelog'),
  chat('chat');

  const FeedDeskTab(this.wireName);

  final String wireName;

  static List<FeedDeskTab> available(RemoteConfig? config) => [
    if (config?.feedbackEnabled ?? true) FeedDeskTab.feedback,
    if (config?.boardEnabled ?? false) FeedDeskTab.board,
    if (config?.roadmapEnabled ?? false) FeedDeskTab.roadmap,
    if (config?.changelogEnabled ?? false) FeedDeskTab.changelog,
    if (config?.chatEnabled ?? false) FeedDeskTab.chat,
  ];
}

class FeedDeskRoute {
  const FeedDeskRoute({
    this.tab,
    this.feedbackType,
    this.itemId,
    this.compose = false,
    this.myFeedback = false,
    this.surveyId,
    this.offer,
    this.restriction,
  });

  const FeedDeskRoute.survey(String id) : this(surveyId: id);

  const FeedDeskRoute.offer(RetentionOffer offer) : this(offer: offer);

  final FeedDeskTab? tab;
  final FeedbackType? feedbackType;
  final String? itemId;
  final bool compose;
  final bool myFeedback;
  final String? surveyId;
  final RetentionOffer? offer;
  final List<FeedDeskTab>? restriction;

  bool get isPlain =>
      tab == null &&
      feedbackType == null &&
      surveyId == null &&
      offer == null &&
      restriction == null;

  static FeedDeskRoute? fromLink(FeedDeskLink link) => switch (link.type) {
    FeedDeskLinkType.chat => FeedDeskRoute(
      tab: FeedDeskTab.chat,
      itemId: link.id,
    ),
    FeedDeskLinkType.roadmap => FeedDeskRoute(
      tab: FeedDeskTab.roadmap,
      itemId: link.id,
    ),
    FeedDeskLinkType.feedback => FeedDeskRoute(
      tab: FeedDeskTab.feedback,
      myFeedback: true,
      itemId: link.id,
    ),
    FeedDeskLinkType.changelog => FeedDeskRoute(
      tab: FeedDeskTab.changelog,
      itemId: link.id,
    ),
    FeedDeskLinkType.survey =>
      link.id == null ? null : FeedDeskRoute.survey(link.id!),
    FeedDeskLinkType.offer => null,
  };

  FeedDeskTabResolution resolveTabs(List<FeedDeskTab> visible) =>
      FeedDeskTabResolution.resolve(visible: visible, requested: restriction);

  FeedDeskTab selectTab(FeedDeskTabResolution resolution) =>
      resolution.restricted
      ? resolution.select(tab)
      : resolveTab(resolution.tabs);

  FeedDeskTab resolveTab(List<FeedDeskTab> available) {
    if (available.isEmpty) return FeedDeskTab.feedback;
    final requested =
        tab ??
        (feedbackType != null || myFeedback ? FeedDeskTab.feedback : null);
    if (requested != null && available.contains(requested)) return requested;
    return available.first;
  }
}

class FeedDeskTabResolution {
  const FeedDeskTabResolution._({
    required this.tabs,
    required this.restricted,
    required this.fellBack,
  });

  factory FeedDeskTabResolution.resolve({
    required List<FeedDeskTab> visible,
    List<FeedDeskTab>? requested,
  }) {
    final base = visible.isEmpty ? const [FeedDeskTab.feedback] : visible;
    if (requested == null) {
      return FeedDeskTabResolution._(
        tabs: base,
        restricted: false,
        fellBack: false,
      );
    }
    final shown = intersect(requested, base);
    if (shown.isEmpty) {
      return FeedDeskTabResolution._(
        tabs: base,
        restricted: false,
        fellBack: true,
      );
    }
    return FeedDeskTabResolution._(
      tabs: shown,
      restricted: true,
      fellBack: false,
    );
  }

  final List<FeedDeskTab> tabs;
  final bool restricted;
  final bool fellBack;

  bool get showsTabBar => tabs.length > 1;

  FeedDeskTab select(FeedDeskTab? preferred) =>
      preferred != null && tabs.contains(preferred) ? preferred : tabs.first;

  static List<FeedDeskTab> intersect(
    List<FeedDeskTab> requested,
    List<FeedDeskTab> visible,
  ) => [
    for (final tab in requested.toSet())
      if (visible.contains(tab)) tab,
  ];

  static List<FeedDeskTab> supportRows({
    required bool configKnown,
    required List<FeedDeskTab> visible,
    List<FeedDeskTab>? requested,
  }) {
    if (!configKnown || visible.isEmpty) return const [FeedDeskTab.feedback];
    if (requested == null) return List.unmodifiable(visible);
    return List.unmodifiable(intersect(requested, visible));
  }
}
