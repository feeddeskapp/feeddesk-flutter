import 'package:http/http.dart' as http;

import 'models.dart';
import 'pii_masker.dart';
import 'telemetry.dart';

typedef NetworkSink = void Function(NetworkEntry entry);

class FeedDeskHttpClient extends http.BaseClient {
  FeedDeskHttpClient([http.Client? inner, NetworkSink? sink])
    : _inner = inner ?? http.Client(),
      _sink = sink;

  static NetworkSink? defaultSink;

  final http.Client _inner;
  final NetworkSink? _sink;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final stopwatch = Stopwatch()..start();
    final timestamp = DateTime.now().toUtc().toIso8601String();
    try {
      final response = await _inner.send(request);
      _record(request, timestamp, stopwatch, status: response.statusCode);
      return response;
    } catch (error) {
      _record(request, timestamp, stopwatch, error: error.toString());
      rethrow;
    }
  }

  void _record(
    http.BaseRequest request,
    String timestamp,
    Stopwatch stopwatch, {
    int? status,
    String? error,
  }) {
    final sink = _sink ?? defaultSink;
    if (sink == null) return;
    sink(
      NetworkEntry(
        method: request.method,
        url: PiiMasker.maskUrlQuery(request.url.toString()),
        status: status,
        durationMs: stopwatch.elapsedMilliseconds,
        timestamp: timestamp,
        error: error == null
            ? null
            : error.length > Telemetry.maxMessageLength
            ? error.substring(0, Telemetry.maxMessageLength)
            : error,
      ),
    );
  }

  @override
  void close() => _inner.close();
}
