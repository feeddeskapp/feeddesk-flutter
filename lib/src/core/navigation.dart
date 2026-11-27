import 'models.dart';
import 'push/feeddesk_link.dart';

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
  });

  const FeedDeskRoute.survey(String id) : this(surveyId: id);

  final FeedDeskTab? tab;
  final FeedbackType? feedbackType;
  final String? itemId;
  final bool compose;
  final bool myFeedback;
  final String? surveyId;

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

  FeedDeskTab resolveTab(List<FeedDeskTab> available) {
    if (available.isEmpty) return FeedDeskTab.feedback;
    final requested =
        tab ??
        (feedbackType != null || myFeedback ? FeedDeskTab.feedback : null);
    if (requested != null && available.contains(requested)) return requested;
    return available.first;
  }
}
