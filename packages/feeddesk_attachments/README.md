# feeddesk_attachments

Optional photo and PDF picker for the FeedDesk Flutter SDK. With it, the feedback form offers "Choose photo" and the chat's + button offers "Choose photo" and "Choose PDF file" next to the screenshot option. It uses `image_picker` (system photo picker, HEIC is converted to JPEG) and `file_selector` (Files / document picker, PDF only).

```bash
flutter pub add feeddesk_flutter feeddesk_attachments
```

```dart
await FeedDesk.init(key: 'pk_...', mediaPicker: FeedDeskAttachments());
```

Accepted by FeedDesk: PNG, JPEG, WebP and PDF, up to 10 MB each and 5 per message. Photos are scaled to at most 2560 px (`maxDimension`) with quality 85 (`imageQuality`).

## Platform setup

iOS: `image_picker` references the photo library and camera APIs, so App Store Connect asks for their purpose strings. Add to `ios/Runner/Info.plist`:

```xml
<key>NSPhotoLibraryUsageDescription</key>
<string>Choose photos to attach to support messages.</string>
<key>NSCameraUsageDescription</key>
<string>Take photos to attach to support messages.</string>
```

The picker itself uses PHPicker and never asks for photo library permission. Android needs no permission (Android Photo Picker and the system document picker).

If you don't want these dependencies, implement `FeedDeskMediaPicker` yourself and pass it as `mediaPicker`.
