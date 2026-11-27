import '../api_client.dart';
import '../json.dart';
import '../session.dart';
import 'chat_models.dart';

abstract interface class ChatApi {
  Future<ChatStatus> status();

  Future<List<Conversation>> conversations();

  Future<StartedConversation> start({
    required String message,
    List<String> attachmentIds = const [],
    Map<String, Object?>? context,
  });

  Future<MessagePage> messages(
    String conversationId, {
    String? before,
    int limit = 30,
  });

  Future<ChatMessage> send(
    String conversationId, {
    String? body,
    List<String> attachmentIds = const [],
  });

  Future<void> markRead(String conversationId);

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

  static String _id(String id) => Uri.encodeComponent(id);

  @override
  Future<ChatStatus> status() async =>
      ChatStatus.fromJson(await _call('GET', '/chat/status'));

  @override
  Future<List<Conversation>> conversations() async {
    final json = await _call('GET', '/conversations');
    return asMapList(json['items']).map(Conversation.fromJson).toList();
  }

  @override
  Future<StartedConversation> start({
    required String message,
    List<String> attachmentIds = const [],
    Map<String, Object?>? context,
  }) async {
    final json = await _call(
      'POST',
      '/conversations',
      body: {
        'message': message,
        if (attachmentIds.isNotEmpty) 'attachmentIds': attachmentIds,
        if (context != null && context.isNotEmpty) 'context': context,
      },
    );
    return StartedConversation(
      conversation: Conversation.fromJson(asMap(json['conversation'])),
      message: ChatMessage.fromJson(asMap(json['message'])),
    );
  }

  @override
  Future<MessagePage> messages(
    String conversationId, {
    String? before,
    int limit = 30,
  }) async => MessagePage.fromJson(
    await _call(
      'GET',
      '/conversations/${_id(conversationId)}/messages',
      query: {'limit': '$limit', 'before': ?before},
    ),
  );

  @override
  Future<ChatMessage> send(
    String conversationId, {
    String? body,
    List<String> attachmentIds = const [],
  }) async => ChatMessage.fromJson(
    await _call(
      'POST',
      '/conversations/${_id(conversationId)}/messages',
      body: {
        if (body != null && body.isNotEmpty) 'body': body,
        if (attachmentIds.isNotEmpty) 'attachmentIds': attachmentIds,
      },
    ),
  );

  @override
  Future<void> markRead(String conversationId) async {
    await _call('POST', '/conversations/${_id(conversationId)}/read');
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
