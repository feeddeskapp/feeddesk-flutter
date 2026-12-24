## 0.6.0

- **Changed:** the SDK no longer takes a screenshot when the panel opens and no longer attaches one to bug reports. The screen is captured only when the user taps "Add screenshot" in the form or chat.
- Feedback forms show "Choose photo" when `mediaPicker` is set.
- Live chat messages carry the same masked logs as feedback (`logs` in `POST /sdk/v1/chat/messages`), so your team sees errors in the conversation and in feedback created from it.

## 0.5.0

- AI chat assistant support: the SDK declares the `ai-sender` feature (`X-FeedDesk-Features` header and socket `auth.features`). AI replies (`sender: ai`) are shown as incoming messages with the persona name and an "AI" badge that cannot be hidden. Typing from the AI uses the persona name. When `GET /sdk/v1/chat/status` reports `ai.enabled`, a short notice appears under the chat header and a "Talk to a person" button (`POST /sdk/v1/chat/handoff`) is shown for conversations with AI replies until they are handed off. The `ai_handoff` system notice is rendered; unknown system events without a body are skipped.
- **Breaking:** retention offers are removed for the first release. The cancellation survey (`features.retention`, `checkPendingSurvey()`, `feeddesk://survey/<id>`), `identify(revenueCatAppUserId:)`, `setRevenueCatAppUserId()` and marketing opt-in stay.
- Removed APIs: `FeedDesk.init(onOfferTapped:, offerDelegate:)`, `FeedDeskOptions.onOfferTapped` / `offerDelegate`, `FeedDesk.setOfferHandler()`, `setOfferDelegate()`, `setOfferResultListener()` (and the same `FeedDeskClient` methods), `FeedDeskClient.offers`, `FeedDeskOffer`, `FeedDeskOfferPurchaseMode`, `FeedDeskOfferResult`, `FeedDeskOfferHandler`, `FeedDeskOfferDelegate`, `FeedDeskOfferResultListener`, `FeedDeskLinkType.offer`.
- The offer card, standalone offer screen and the survey's offer step are gone; the survey goes to the bug form, the missing feature form or the thank-you screen. `offer` deep links, pushes and in-app messages are ignored, and old `kind: offer` chat messages are shown as a normal team message with their text. The SDK no longer calls `POST /sdk/v1/offers/:impressionId/event`.
- The `feeddesk_revenuecat` add-on package is removed.

## 0.4.0

- Chat attach button opens one option sheet (screenshot, Choose photo, Choose PDF file, custom picker), like the Swift SDK. New `mediaPicker:` option (`FeedDeskMediaPicker`) for the built-in photo/PDF options; the `feeddesk_attachments` add-on provides it. Up to 5 attachments per message; PNG/JPEG/WebP/PDF up to 10 MB are checked before upload. `FeedDeskAttachment.pdf()`.
- Remote widget appearance: `widget.appearance` from the config (light/dark palettes, corner radius, font family) styles the panel, in-app banner and launcher; a `brandColor` or theme set in code still wins. `FeedDeskAppearance` / `FeedDeskPalette` models, `FeedDeskClient.appearance` and `brandColorFor()`.
- `FeedDesk.show(tab:, exclusive: true)` and `FeedDesk.show(tabs: [...])` open the panel with only the requested tabs (intersected with the server's enabled tabs, in the requested order); a single tab hides the tab bar and the tab keeps its own header.
- `FeedDeskSupportSection`: ready-made settings list with one row per enabled tab, descriptions and a chat unread badge.
- `FeedDeskClient.chatUnreadCount`, `activeTabRestriction`, `supportTabs()`.
- Chat: team messages with `payload.actions` show buttons that open a widget section (feedback, bug report, feature request, requests board, roadmap, what's new); sections the server turned off are hidden.
- Win-back offers: `handleNotification` / `handleDeepLink` with an `offer` link (push data or `GET /sdk/v1/inbox` item payload) open a standalone offer card when `features.retention` is on; shown, tapped and dismissed (including closing the sheet) are reported, and the tap goes to `onOfferTapped` / the RevenueCat add-on. Offer inbox items also show in the in-app banner (gift icon), so the offer is reachable without push. Links without an offer payload are ignored. `FeedDeskClient.openInboxItem()` opens any inbox item and marks it seen.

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
