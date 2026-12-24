import 'dart:ui';

import '../platform/device_context.dart';
import 'api_client.dart';
import 'chat/chat_models.dart';
import 'models.dart';
import 'pii_masker.dart';
import 'session.dart';
import 'telemetry.dart';

class FeedbackDraft {
  const FeedbackDraft({
    required this.type,
    required this.message,
    this.title,
    this.rating,
    this.email,
    this.attachment,
  });

  final FeedbackType type;
  final String message;
  final String? title;
  final int? rating;
  final String? email;
  final FeedDeskAttachment? attachment;
}

class SdkInfo {
  const SdkInfo._();

  static const name = 'feeddesk-flutter';
  static const version = '0.6.0';
}

class FeedbackService {
  FeedbackService({
    required this.api,
    required this.session,
    required this.telemetry,
    required this.device,
    required this.locale,
    required this.timezone,
    required this.viewport,
    required this.masker,
    this.customContext,
  });

  final FeedDeskApiClient api;
  final SessionManager session;
  final Telemetry telemetry;
  final DeviceContextProvider device;
  final String Function() locale;
  final String Function() timezone;
  final Size? Function() viewport;
  final PiiMasker Function() masker;
  final Map<String, Object?> Function()? customContext;

  Future<FeedbackResult> submit(FeedbackDraft draft) async {
    final attachmentIds = <String>[];
    final attachment = draft.attachment;
    if (attachment != null) {
      final uploaded = await session.authorized(
        (token) => api.uploadAttachment(
          token,
          attachment.bytes,
          filename: attachment.fileName,
          mimeType: attachment.mimeType,
          kind: attachment.kind,
        ),
      );
      attachmentIds.add(uploaded.id);
    }
    final body = await buildBody(draft, attachmentIds);
    return session.authorized((token) => api.submitFeedback(token, body));
  }

  Future<Map<String, Object?>> buildContext() async {
    final snapshot = await device.snapshot();
    final size = viewport();
    final context = <String, Object?>{
      'device': snapshot.device,
      'deviceModel': snapshot.deviceModel,
      'os': snapshot.os,
      'osVersion': snapshot.osVersion,
      'appVersion': snapshot.appVersion,
      'buildNumber': snapshot.buildNumber,
      'screen': telemetry.currentScreen,
      'locale': locale(),
      'timezone': timezone(),
      if (size != null)
        'viewport': {
          'width': size.width.round(),
          'height': size.height.round(),
        },
      'sdk': {'name': SdkInfo.name, 'version': SdkInfo.version},
      if (customContext != null) 'custom': customContext!(),
    }..removeWhere((_, value) => value == null);
    return masker().maskMap(context);
  }

  Future<Map<String, Object?>> buildBody(
    FeedbackDraft draft,
    List<String> attachmentIds,
  ) async {
    final mask = masker();
    final title = draft.title?.trim();
    final email = draft.email?.trim();
    final context = await buildContext();

    return {
      'type': draft.type.wireName,
      'message': mask.maskCards(draft.message.trim()),
      if (title != null &&
          title.isNotEmpty &&
          draft.type != FeedbackType.general)
        'title': mask.maskCards(title),
      if (draft.type == FeedbackType.general && draft.rating != null)
        'rating': draft.rating,
      if (email != null && email.isNotEmpty) 'email': email,
      'attachmentIds': attachmentIds,
      'context': context,
      'logs': buildLogs(),
    };
  }

  Map<String, Object?> buildLogs() {
    final mask = masker();
    return {
      'console': telemetry.logs.map((e) => mask.maskMap(e.toJson())).toList(),
      'network': telemetry.networkEntries
          .map((e) => mask.maskMap(e.toJson()))
          .toList(),
      'breadcrumbs': telemetry.breadcrumbs
          .map((e) => mask.maskMap(e.toJson()))
          .toList(),
    };
  }
}
