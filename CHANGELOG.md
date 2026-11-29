## Unreleased

- `FeedDesk.show(tab:, exclusive: true)` and `FeedDesk.show(tabs: [...])` open the panel with only the requested tabs (intersected with the server's enabled tabs, in the requested order); a single tab hides the tab bar and the tab keeps its own header.
- `FeedDeskSupportSection`: ready-made settings list with one row per enabled tab, descriptions and a chat unread badge.
- `FeedDeskClient.chatUnreadCount`, `activeTabRestriction`, `supportTabs()`.
- Chat: team messages with `payload.actions` show buttons that open a widget section (feedback, bug report, feature request, requests board, roadmap, what's new); sections the server turned off are hidden.

## 0.3.1

- Minimum SDK lowered to Dart 3.10 / Flutter 3.38.1.

## 0.3.0

- My feedback screen (`GET /sdk/v1/feedback`); `feeddesk://feedback/<id>` opens it.
- Subscription recovery survey and offer card (survey, chat), `onOfferTapped` / `setOfferHandler`.
- Separate plugin: `packages/feeddesk_revenuecat` (`FeedDeskRevenueCat.attach()`).
- `identify` sends the SDK's active language as `locale`; marketing consent is read via `GET /sdk/v1/preferences`.
- `features.roadmap` is a separate tab flag; socket `ready.teamOnline` updates the online status; `chat.reopened` system message.

## 0.2.0

- Panel tabs (`config.features`): Requests, Roadmap, What's new, Message us.
- Voting board: sorting, search, pagination, optimistic voting, detail and team replies, new request.
- Built-in safe Markdown rendering for the changelog.
- Live chat: socket.io `/sdk`, typing, read receipts, older message pagination, image attachments (`attachmentPicker`).
- Push: `setPushToken`, `removePushToken`, `handleNotification`, `handleDeepLink`.
- In-app inbox banner and `FeedDesk.unreadCount`.
- `FeedDeskMarketingOptInTile`; `setMarketingOptIn` now calls `PATCH /sdk/v1/preferences`.
- Breaking: `FeedDesk.show({tab, type})` (previously `show([FeedbackType])`).

## 0.1.0

* Phase 0: feedback (bug, feature, review), screenshot and annotation, context, logs and breadcrumbs, PII masking.
