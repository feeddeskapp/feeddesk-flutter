# FeedDesk Flutter SDK (`feeddesk_flutter`)

Adds a feedback widget to your app in one line: bug reports, feature requests and rated reviews. Depending on the features enabled on the server, the panel also shows Requests (voting board), Roadmap, What's new (changelog) and Message us (live chat) tabs. Users can add a screenshot and draw on it, add arrows, text and blur, or choose a photo. Every submission automatically includes the device, version, screen name, recent logs and breadcrumbs. Personal data is masked on the device.

## Installation

`pubspec.yaml`:

```yaml
dependencies:
  feeddesk_flutter: ^0.3.1
```

or:

```bash
flutter pub add feeddesk_flutter
```

Requirements: Flutter 3.38.1+ (Dart 3.10+), iOS 13+, Android minSdk at the Flutter default. No extra permission is needed for shake detection.

## Usage in 3 lines

```dart
await FeedDesk.init(key: 'pk_...');
runApp(FeedDeskScope(child: MyApp()));
FeedDesk.show();
```

Tabs open according to the `config.features` values: `board` → Requests + Roadmap, `changelog` → What's new, `chat` → Message us.

`FeedDeskScope` wraps **above** `MaterialApp`. It carries its own `Navigator`, theme and localization, so it does not touch your app's `navigatorKey` or `MaterialApp` settings. `FeedDesk.show()` can be called from anywhere (without a context). The screenshot is taken from the `RepaintBoundary` under `FeedDeskScope`; the widget itself does not appear in the image.

For optional automatic screen names:

```dart
MaterialApp(navigatorObservers: [FeedDeskNavigatorObserver()], ...)
```

The screen name is the route's `settings.name` value (can be changed with `nameExtractor`).

## Configuration

```dart
await FeedDesk.init(
  key: 'pk_...',
  apiUrl: 'https://api.feeddesk.app',
  language: 'tr',
  theme: FeedDeskThemeMode.auto,
  brandColor: const Color(0xFF14213D),
  piiMasking: true,
  captureErrors: true,
  customContext: () => {'plan': 'pro'},
  mediaPicker: FeedDeskAttachments(),
  onOpenLink: (uri) => launchUrl(uri),
);
```

| Parameter | Default | Description |
|---|---|---|
| `key` | required | The project's publishable key (`pk_...`) |
| `apiUrl` | `https://api.feeddesk.app` | `http://localhost:17430` in development |
| `language` | device language | `null` or `'auto'` uses the device language |
| `theme` | server setting, otherwise `auto` | `light`, `dark`, `auto` |
| `brandColor` | server setting, otherwise `#14213D` | Overrides on the client side |
| `piiMasking` | server setting, otherwise on | Pass `false` to turn masking off |
| `captureErrors` | `true` | Chains `FlutterError.onError` and `PlatformDispatcher.onError` (existing handlers are preserved) |
| `customContext` | none | Added to the `context.custom` field on every submission |
| `mediaPicker` | none | Adds "Choose photo" and "Choose PDF file" to the chat attach (+) sheet and "Choose photo" to the feedback form. Use `FeedDeskAttachments()` from the `feeddesk_attachments` add-on, or implement `FeedDeskMediaPicker` yourself. Without it (and without `attachmentPicker`) only a screenshot can be attached |
| `attachmentPicker` | none | Extra custom source in the attach sheet. Returns `FeedDeskAttachment(bytes:, mimeType:, fileName:)` or `FeedDeskAttachment.pdf(bytes)`. Accepted: PNG, JPEG, WebP, PDF, up to 10 MB each, 5 per message |
| `onOpenLink` | none | Called when a link in the changelog Markdown is tapped (only `http`, `https`, `mailto`) |

## API

| Call | Description |
|---|---|
| `FeedDesk.init(key:, ...)` | Stores the key and settings. Makes no network call; the synchronous part takes under 50 ms |
| `FeedDeskScope(child:, showLauncher:)` | Widget layer; `showLauncher: null` follows the server's `widget.showLauncher` setting |
| `FeedDesk.show({tab, type})` | Opens the panel. `tab`: `FeedDeskTab.feedback|board|roadmap|changelog|chat`; if `type` is given, it goes straight to the feedback form. If a disabled tab is requested, the first enabled tab is shown |
| `FeedDesk.show(tab: tab, exclusive: true)` | Opens the panel with only that tab; the tab bar is hidden and the tab keeps its own header |
| `FeedDesk.show(tabs: [a, b])` | Opens the panel with only these tabs (in this order, the first one selected). Tabs disabled on the server are dropped; if none is left, all enabled tabs are shown and a warning is logged. The restriction lasts until the panel closes; a new `show` replaces it, and `openChat`, notifications and deep links open unrestricted |
| `FeedDesk.openChat()` | Opens the chat tab on the user's single continuous chat thread |
| `FeedDesk.unreadCount` | `ValueListenable<int>`: unseen in-app messages + unread chat replies (for a badge) |
| `FeedDesk.setPushToken(token, {platform, provider, sandbox})` | `POST /sdk/v1/push-token`. Default: iOS → `apns`, Android → `fcm`. Registered again after `identify`/`reset` |
| `FeedDesk.removePushToken([token])` | Deletes the token |
| `FeedDesk.handleNotification(Map data)` | Call when a notification is tapped. Reads the `feeddesk` field (a map on APNs, a JSON string on FCM), opens the related screen and marks the in-app message as seen. Returns `false` if it is not a FeedDesk notification |
| `FeedDesk.handleDeepLink(Uri)` | Opens a `feeddesk://<chat|roadmap|feedback|changelog>/<id>` link |
| `FeedDesk.refreshInbox()` | Refreshes the in-app inbox immediately |
| `FeedDesk.setRevenueCatAppUserId(id)` | Adds the RevenueCat `appUserID` to the identity so FeedDesk can match RevenueCat cancellation events to this user for the cancellation survey |
| `FeedDesk.linkPurchase(store, id)` | `POST /sdk/v1/subscriber-links`. Links an App Store / Google Play purchase or an Adapty profile to this user (`FeedDeskPurchaseStore.appStore|playStore|adapty`). Waits for the session, never throws, sent again after `identify` and forgotten on `reset` |
| `FeedDesk.purchaseAccountToken` | The FeedDesk end user id (UUID, `null` until the first session). Pass it as StoreKit `appAccountToken` / Play Billing `obfuscatedAccountId` |
| `FeedDesk.checkPendingSurvey()` | Shows a pending cancellation survey immediately, if there is one |
| `FeedDeskMarketingOptInTile()` | Ready-made "Offer and campaign notifications" switch (Apple 4.5.4) |
| `FeedDeskSupportSection({tabs, title, showTitle, showDescriptions})` | Ready-made "Support" list for your settings screen: one row per enabled tab (icon, name, short description, unread badge on chat). A row opens the panel with only that tab. `tabs` picks and orders the rows (disabled ones are dropped) |
| `FeedDesk.hide()` | Closes the panel |
| `FeedDesk.identify(userId, traits:, email:, name:, revenueCatAppUserId:)` | Identifies the user; sent in the background through a queue. `traits` allows up to 50 keys |
| `FeedDesk.reset()` | Use on sign-out: clears identity, session and logs, and generates a new anonymous identity |
| `FeedDesk.log(message, level)` | Adds to the last 50 logs (`log`, `info`, `warn`, `error`, `debug`) |
| `FeedDesk.track(event, data)` | Adds an event to the last 50 breadcrumbs |
| `FeedDesk.setScreen(name)` | Sets the current screen name and adds a navigation breadcrumb |
| `FeedDeskNavigatorObserver()` | Calls `setScreen` on route changes |
| `FeedDesk.setMarketingOptIn(bool)` | Marketing consent; `PATCH /sdk/v1/preferences`. Returns `false` on failure and the previous value is kept |
| `FeedDesk.enableShakeToOpen(bool)` | Open on shake. Default is the server's `widget.shakeToOpen` |
| `FeedDesk.setLanguage`, `setTheme`, `setBrandColor` | Change at runtime |
| `FeedDeskLauncher()` | Floating button; you can place it anywhere (e.g. `floatingActionButton`) |
| `FeedDeskHttpClient([inner])` | `package:http` client wrapper; records only the method, URL (query masked), status, duration and error |

Calls to `log`, `track` and `identify` made before `init` are ignored; call `init` at the start of `main()`.

### Support section in settings

```dart
ListView(
  children: [
    const FeedDeskSupportSection(),
    const FeedDeskSupportSection(
      title: 'Help',
      tabs: [FeedDeskTab.chat, FeedDeskTab.feedback],
      showDescriptions: false,
    ),
    FeedDeskMarketingOptInTile(),
  ],
)
```

The rows follow the host theme (light/dark) and text scaling, read the SDK language (right-to-left for `ar`, `he`, `ur`) and update when the server config or the unread chat count changes. Until the config is known, only the Feedback row is shown.

### Network logging

```dart
final client = FeedDeskHttpClient(http.Client());
await client.get(Uri.parse('https://api.example.com/items?token=abc'));
```

The body is never recorded. Query values become `[redacted]`, and user info in the URL is dropped.

## Behavior

- **Identity:** A UUID `anonymousId` is generated once on the device and stored in `shared_preferences`. The SDK session token is also stored and reused until it expires. On `401 SDK_SESSION_EXPIRED`, the SDK silently calls `identify` again and retries the request once.
- **Lazy initialization:** `init` makes no network call. A session is opened in the background on the first `identify`, `show` or submission. Device and package info is read on first need.
- **States:** submitting, success, error, offline. `402 PLAN_LIMIT_REACHED` is shown to the user as a "can't be sent right now" message.
- **Theme:** Material 3, light, dark or automatic. Brand color; the accent color is coral `#FF6B4A`.
- **Accessibility:** All buttons have semantic labels, and headings and live-region announcements are included.
- **Markdown:** The changelog body is rendered with a small built-in parser (headings, lists, quotes, code, bold, italic, links). HTML is not interpreted; it is shown as text.
- **Language:** Requested language → mapping (`no/nn → nb`, `iw → he`, `zh-TW/zh-HK/zh-Hant → zh-Hant`, other `zh → zh-Hans`) → `en` → `tr`. Missing keys are filled in through the same chain. `ar`, `ur`, `he` are shown right-to-left.

## Appearance

Colors, corner radius and font come from the server, so the widget can be restyled without an app release. Set them in the panel (Project settings → Widget appearance) or with the MCP tool `update_widget_appearance`.

- **Colors:** separate light and dark palettes (`primary`, `onPrimary`, `accent`, `background`, `surface`, `text`, `mutedText`, `border`). The palette for the resolved theme mode is used; missing keys keep the built-in values.
- **Corner radius:** 0 to 28 (default 12). Cards, inputs, buttons, sheets, chat bubbles and chips scale with it; circles, avatars, the launcher and badges stay round.
- **Font:** `fontFamily` is applied to all SDK text. The font must be bundled in your app (`pubspec.yaml` `fonts:`); an unknown family falls back to the default font.
- **Precedence:** a `brandColor` or `theme` set in code (`FeedDesk.init`, `FeedDesk.setBrandColor`, `FeedDesk.setTheme`) wins over the panel. Without one, the palette `primary` wins over the project brand color.

## Push and in-app messages

The SDK has no Firebase or APNs dependency; your app forwards the token and notification taps:

```dart
FirebaseMessaging.instance.onTokenRefresh.listen(FeedDesk.setPushToken);
FirebaseMessaging.onMessageOpenedApp.listen((m) => FeedDesk.handleNotification(m.data));
```

If push is off, as a fallback `GET /sdk/v1/inbox` is called about 1.5 s after `FeedDeskScope` attaches (not added to startup cost) and when the app comes to the foreground. "Released", "team reply" and "chat reply" messages appear as a dismissible banner at the top; "Open" opens the related screen, and in both cases the message is marked `seen`. To turn off the banner, use `FeedDeskScope(showInboxBanner: false)`.

## My feedback

On the main screen of the Feedback tab, the "My feedback" row shows the user's own submissions, their statuses and the team's public replies (`GET /sdk/v1/feedback`). `feeddesk://feedback/<id>` opens the corresponding record directly.

## Cancellation survey

If `features.retention` is enabled and the user has been identified with `identify`, a pending cancellation survey is requested shortly after startup and when the app comes to the foreground. `feeddesk://survey/<id>`, a `survey`-type notification or an in-app message also opens the survey. Flow: reason (5 options) and optional text → a bug form or chat for `bug_report`, a "What was missing?" form for `feature_request`, otherwise a thank-you. Pass the RevenueCat `appUserID` with `identify(revenueCatAppUserId:)` or `FeedDesk.setRevenueCatAppUserId` so the survey reaches users who cancel.

## Subscription recovery without RevenueCat

FeedDesk also receives cancellations from Adapty and from App Store / Google Play server notifications. Store notifications do not say who bought, so link the purchase to the user.

Adapty: pass the Adapty profile id with `identify`.

```dart
final profile = await Adapty().getProfile();
FeedDesk.identify(user.id, adaptyProfileId: profile.profileId);
```

App Store and Google Play with the [`in_app_purchase`](https://pub.dev/packages/in_app_purchase) plugin: send the FeedDesk end user id with the purchase (`applicationUserName` becomes `obfuscatedAccountId` on Google Play and `applicationUsername` on the App Store, where Apple reports a UUID value as `appAccountToken`), and link the purchase after it completes.

```dart
await InAppPurchase.instance.buyNonConsumable(
  purchaseParam: PurchaseParam(
    productDetails: product,
    applicationUserName: FeedDesk.purchaseAccountToken,
  ),
);

InAppPurchase.instance.purchaseStream.listen((purchases) {
  for (final purchase in purchases) {
    if (purchase.status != PurchaseStatus.purchased &&
        purchase.status != PurchaseStatus.restored) {
      continue;
    }
    if (purchase is GooglePlayPurchaseDetails) {
      FeedDesk.linkPurchase(
        FeedDeskPurchaseStore.playStore,
        purchase.billingClientPurchase.purchaseToken,
      );
    } else if (purchase is AppStorePurchaseDetails) {
      final transaction = purchase.skPaymentTransaction;
      final id = transaction.originalTransaction?.transactionIdentifier ??
          transaction.transactionIdentifier;
      if (id != null) FeedDesk.linkPurchase(FeedDeskPurchaseStore.appStore, id);
    }
  }
});
```

On Google Play `purchase.verificationData.serverVerificationData` is the same purchase token. On the App Store use the original transaction id; with StoreKit 2 it is `Transaction.originalID`. `purchaseAccountToken` is `null` before the first session; call `identify` first (or link the purchase afterwards with `linkPurchase`).

## Chat

While the chat tab is open, the SDK connects to the `/sdk` socket.io namespace (`auth: {key, token}`); when the tab closes, the connection closes and replies arrive via push/in-app. If the token has expired (`connect_error: SDK_SESSION_EXPIRED`), the SDK calls `identify` again and reconnects. Two-way "typing" indicators, read receipts, older messages on scroll up, and notices for closed/converted-to-feedback chats are supported. The same message arriving over REST and the socket is shown once.

If the project has the AI assistant enabled, AI replies appear as incoming messages with the assistant's name and an "AI" badge (always shown), a short notice sits under the chat header, and a "Talk to a person" button hands the conversation to the team.

## Chat attachments

The chat's + button opens one sheet: "Add screenshot", "Choose photo" and "Choose PDF file". The feedback form offers "Add screenshot" and "Choose photo". The screen is captured only when the user taps "Add screenshot". The photo and PDF options come from the optional `packages/feeddesk_attachments` add-on (it depends on `image_picker` and `file_selector`, so the core SDK stays free of photo library code):

```dart
await FeedDesk.init(key: 'pk_...', mediaPicker: FeedDeskAttachments());
```

On iOS, add `NSPhotoLibraryUsageDescription` and `NSCameraUsageDescription` to `Info.plist` (see the add-on README). PNG, JPEG, WebP and PDF are accepted, up to 10 MB each and 5 per message.

## Privacy

- PII masking is **on** by default and runs **on the device**. Masked data never reaches the server.
- In logs, breadcrumbs, network records and context text, email addresses, phone numbers, card-number-like patterns and `password` keys/assignments are replaced with `[redacted]`.
- In messages and titles, only card-number-like patterns are masked. A contact email that the user types themselves is sent as is.
- A screenshot is taken only when the user taps "Add screenshot" and uploaded only if they submit the form. Users can hide sensitive fields with the "Blur" tool.
- Network request bodies are never collected.

## Translations

SDK strings are generated from `i18n/<lang>.json` files (source: `tr.json`; kept in sync with `sdk/shared/i18n` in the main FeedDesk repository). When a new language file is added or a string changes:

```bash
dart run tool/gen_i18n.dart
```

This command rewrites the `lib/src/i18n/strings.g.dart` file. Do not edit it by hand.

## Example app

```bash
cd example
flutter run --dart-define=FEEDDESK_KEY=pk_... --dart-define=FEEDDESK_API=http://localhost:17430
```

On an Android emulator, the API on your computer is reachable at `http://10.0.2.2:17430`. The example app allows cleartext HTTP for development only.

## Development

```bash
flutter test
flutter analyze
cd example && flutter build ios --simulator --debug
```
