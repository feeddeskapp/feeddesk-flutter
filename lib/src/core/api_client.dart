import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

class FeedDeskException implements Exception {
  const FeedDeskException(this.message);

  final String message;

  @override
  String toString() => 'FeedDeskException: $message';
}

class FeedDeskApiException extends FeedDeskException {
  const FeedDeskApiException(this.statusCode, this.code, String message)
    : super(message);

  static const invalidKey = 'INVALID_KEY';
  static const sessionExpired = 'SDK_SESSION_EXPIRED';
  static const planLimitReached = 'PLAN_LIMIT_REACHED';
  static const validationError = 'VALIDATION_ERROR';
  static const rateLimited = 'RATE_LIMITED';

  final int statusCode;
  final String? code;

  bool get isSessionExpired => statusCode == 401 && code == sessionExpired;

  bool get isUnavailable => statusCode == 402 || code == planLimitReached;

  @override
  String toString() => 'FeedDeskApiException($statusCode, $code): $message';
}

class FeedDeskNetworkException extends FeedDeskException {
  const FeedDeskNetworkException(super.message);
}

class IdentifyResult {
  const IdentifyResult({
    required this.endUserId,
    required this.token,
    required this.expiresAt,
    required this.config,
  });

  final String endUserId;
  final String token;
  final DateTime? expiresAt;
  final Map<String, Object?> config;
}

class AttachmentResult {
  const AttachmentResult({required this.id, this.url, this.width, this.height});

  final String id;
  final String? url;
  final int? width;
  final int? height;
}

class FeedbackResult {
  const FeedbackResult({required this.id, this.number});

  final String id;
  final int? number;
}

class FeedDeskApiClient {
  FeedDeskApiClient({
    required String apiUrl,
    required this.publishableKey,
    required this.acceptLanguage,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 20),
  }) : baseUri = Uri.parse(
         apiUrl.endsWith('/') ? apiUrl.substring(0, apiUrl.length - 1) : apiUrl,
       ),
       _http = httpClient ?? http.Client();

  final Uri baseUri;
  final String publishableKey;
  final String Function() acceptLanguage;
  final Duration timeout;
  final http.Client _http;

  Uri _uri(String path, [Map<String, String>? query]) => baseUri.replace(
    path: '${baseUri.path}/sdk/v1$path',
    queryParameters: query == null || query.isEmpty ? null : query,
  );

  Uri get socketUri => baseUri.replace(path: '${baseUri.path}/sdk');

  Future<Map<String, Object?>> request(
    String method,
    String path, {
    required String token,
    Map<String, Object?>? body,
    Map<String, String>? query,
  }) => _send(() async {
    final request = http.Request(method, _uri(path, query))
      ..headers.addAll(_headers(token: token, json: body != null));
    if (body != null) request.body = jsonEncode(body);
    return http.Response.fromStream(await _http.send(request));
  });

  static const features = ['ai-sender'];

  Map<String, String> _headers({String? token, bool json = true}) => {
    'X-FeedDesk-Key': publishableKey,
    'X-FeedDesk-Features': features.join(','),
    'Accept': 'application/json',
    'Accept-Language': acceptLanguage(),
    if (json) 'Content-Type': 'application/json',
    if (token != null) 'Authorization': 'Bearer $token',
  };

  Future<IdentifyResult> identify(Map<String, Object?> body) async {
    final json = await _send(
      () => _http.post(
        _uri('/identify'),
        headers: _headers(),
        body: jsonEncode(body),
      ),
    );
    final config = json['config'];
    return IdentifyResult(
      endUserId: json['endUserId'] as String? ?? '',
      token: json['token'] as String,
      expiresAt: DateTime.tryParse(json['expiresAt'] as String? ?? ''),
      config: config is Map ? config.cast<String, Object?>() : const {},
    );
  }

  Future<Map<String, Object?>> config(String token) =>
      _send(() => _http.get(_uri('/config'), headers: _headers(token: token)));

  Future<AttachmentResult> uploadAttachment(
    String token,
    Uint8List bytes, {
    String filename = 'screenshot.png',
    String mimeType = 'image/png',
    String kind = 'screenshot',
  }) async {
    final json = await _send(() async {
      final parts = mimeType.split('/');
      final request = http.MultipartRequest('POST', _uri('/attachments'))
        ..headers.addAll(_headers(token: token, json: false))
        ..fields['kind'] = kind
        ..files.add(
          http.MultipartFile.fromBytes(
            'file',
            bytes,
            filename: filename,
            contentType: MediaType(parts.first, parts.last),
          ),
        );
      return http.Response.fromStream(await _http.send(request));
    });
    return AttachmentResult(
      id: json['id'] as String,
      url: json['url'] as String?,
      width: (json['width'] as num?)?.toInt(),
      height: (json['height'] as num?)?.toInt(),
    );
  }

  Future<FeedbackResult> submitFeedback(
    String token,
    Map<String, Object?> body,
  ) async {
    final json = await _send(
      () => _http.post(
        _uri('/feedback'),
        headers: _headers(token: token),
        body: jsonEncode(body),
      ),
    );
    return FeedbackResult(
      id: json['id'] as String,
      number: (json['number'] as num?)?.toInt(),
    );
  }

  Future<Map<String, Object?>> _send(
    Future<http.Response> Function() request,
  ) async {
    http.Response response;
    try {
      response = await request().timeout(timeout);
    } on TimeoutException {
      throw const FeedDeskNetworkException('timeout');
    } on http.ClientException catch (e) {
      throw FeedDeskNetworkException(e.message);
    }
    final decoded = _decode(response.body);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return decoded;
    }
    final message = decoded['message'];
    throw FeedDeskApiException(
      response.statusCode,
      decoded['code'] as String?,
      message is List
          ? message.join(', ')
          : '${message ?? response.reasonPhrase}',
    );
  }

  static Map<String, Object?> _decode(String body) {
    if (body.isEmpty) return const {};
    try {
      final decoded = jsonDecode(body);
      return decoded is Map ? decoded.cast<String, Object?>() : const {};
    } on FormatException {
      return const {};
    }
  }

  void close() => _http.close();
}
