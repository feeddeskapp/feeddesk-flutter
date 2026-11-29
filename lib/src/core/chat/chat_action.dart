import '../json.dart';
import '../models.dart';
import '../navigation.dart';

enum ChatActionTarget {
  feedback('feedback', FeedDeskTab.feedback, null, 'tab.feedback'),
  bug('bug', FeedDeskTab.feedback, FeedbackType.bug, 'type.bug.title'),
  feature(
    'feature',
    FeedDeskTab.feedback,
    FeedbackType.feature,
    'type.feature.title',
  ),
  board('board', FeedDeskTab.board, null, 'tab.board'),
  roadmap('roadmap', FeedDeskTab.roadmap, null, 'tab.roadmap'),
  changelog('changelog', FeedDeskTab.changelog, null, 'tab.changelog');

  const ChatActionTarget(
    this.wireName,
    this.tab,
    this.feedbackType,
    this.labelKey,
  );

  final String wireName;
  final FeedDeskTab tab;
  final FeedbackType? feedbackType;
  final String labelKey;

  static ChatActionTarget? fromWire(Object? value) {
    for (final target in values) {
      if (target.wireName == value) return target;
    }
    return null;
  }
}

class ChatAction {
  const ChatAction(this.target);

  final ChatActionTarget target;

  FeedDeskTab get tab => target.tab;

  String get labelKey => target.labelKey;

  FeedDeskRoute get route =>
      FeedDeskRoute(tab: target.tab, feedbackType: target.feedbackType);

  static List<ChatAction> parse(Map<String, Object?> payload) {
    final seen = <ChatActionTarget>{};
    return [
      for (final item in asMapList(payload['actions']))
        if (item['type'] == 'open')
          if (ChatActionTarget.fromWire(item['target']) case final target?)
            if (seen.add(target)) ChatAction(target),
    ];
  }

  @override
  bool operator ==(Object other) =>
      other is ChatAction && other.target == target;

  @override
  int get hashCode => target.hashCode;
}
