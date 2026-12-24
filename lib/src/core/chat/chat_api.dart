import '../api_client.dart';
import '../session.dart';
import 'chat_models.dart';

abstract interface class ChatApi {
  Future<ChatStatus> status();

  Future<MessagePage> messages({String? before, int limit = 30});

  Future<ChatMessage> send({
    String? body,
    List<String> attachmentIds = const [],
    Map<String, Object?>? context,
    Map<String, Object?>? logs,
  });

  Future<void> markRead();

  Future<bool> handoff();

  Future<String> upload(FeedDeskAttachment attachment);
}

class RestChatApi implements ChatApi {
  RestChatApi({required this.api, required this.session});

  final FeedDeskApiClient api;
  final SessionManager session;

  Future<Map<String, Object?>> _call(
    String method,
    String path, {
    Map<String, Object?>? body,
    Map<String, String>? query,
  }) => session.authorized(
    (token) =>
        api.request(method, path, token: token, body: body, query: query),
  );

  @override
  Future<ChatStatus> status() async =>
      ChatStatus.fromJson(await _call('GET', '/chat/status'));

  @override
  Future<MessagePage> messages({String? before, int limit = 30}) async =>
      MessagePage.fromJson(
        await _call(
          'GET',
          '/chat/messages',
          query: {'limit': '$limit', 'before': ?before},
        ),
      );

  @override
  Future<ChatMessage> send({
    String? body,
    List<String> attachmentIds = const [],
    Map<String, Object?>? context,
    Map<String, Object?>? logs,
  }) async => ChatMessage.fromJson(
    await _call(
      'POST',
      '/chat/messages',
      body: {
        if (body != null && body.isNotEmpty) 'body': body,
        if (attachmentIds.isNotEmpty) 'attachmentIds': attachmentIds,
        if (context != null && context.isNotEmpty) 'context': context,
        'logs': ?logs,
      },
    ),
  );

  @override
  Future<void> markRead() async {
    await _call('POST', '/chat/read');
  }

  @override
  Future<bool> handoff() async {
    final json = await _call('POST', '/chat/handoff');
    return json['handedOff'] == true;
  }

  @override
  Future<String> upload(FeedDeskAttachment attachment) async {
    final result = await session.authorized(
      (token) => api.uploadAttachment(
        token,
        attachment.bytes,
        filename: attachment.fileName,
        mimeType: attachment.mimeType,
        kind: attachment.kind,
      ),
    );
    return result.id;
  }
}
