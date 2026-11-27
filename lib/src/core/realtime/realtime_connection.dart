import 'dart:async';

import 'package:socket_io_client/socket_io_client.dart' as io;

import '../json.dart';

class RealtimeEvent {
  const RealtimeEvent(this.name, [this.data = const {}]);

  static const connect = 'connect';
  static const disconnect = 'disconnect';
  static const connectError = 'connect_error';

  final String name;
  final Map<String, Object?> data;
}

abstract interface class RealtimeConnection {
  Stream<RealtimeEvent> get events;

  void connect(Map<String, Object?> auth);

  void emit(String event, Map<String, Object?> data);

  void disconnect();

  void dispose();
}

typedef RealtimeConnectionFactory = RealtimeConnection Function(Uri uri);

class SocketIoConnection implements RealtimeConnection {
  SocketIoConnection(this.uri);

  static const serverEvents = [
    'ready',
    'message',
    'conversation',
    'typing',
    'read',
  ];

  final Uri uri;
  final StreamController<RealtimeEvent> _events =
      StreamController<RealtimeEvent>.broadcast();
  io.Socket? _socket;

  @override
  Stream<RealtimeEvent> get events => _events.stream;

  @override
  void connect(Map<String, Object?> auth) {
    final existing = _socket;
    if (existing != null) {
      existing.auth = auth;
      if (existing.connected) return;
      existing.dispose();
      _socket = null;
    }
    final socket = io.io(uri.toString(), <String, dynamic>{
      'transports': ['websocket'],
      'autoConnect': false,
      'forceNew': true,
      'reconnection': true,
      'reconnectionDelay': 1000,
      'reconnectionDelayMax': 10000,
      'auth': auth,
    });
    socket
      ..onConnect((_) => _add(RealtimeEvent.connect))
      ..onDisconnect(
        (reason) => _add(RealtimeEvent.disconnect, {'reason': '$reason'}),
      )
      ..onConnectError(
        (error) =>
            _add(RealtimeEvent.connectError, {'message': _errorMessage(error)}),
      );
    for (final name in serverEvents) {
      socket.on(name, (data) => _add(name, asMap(data)));
    }
    _socket = socket..connect();
  }

  static String _errorMessage(Object? error) {
    if (error is Map) return '${error['message'] ?? error}';
    final text = '$error';
    for (final code in const ['SDK_SESSION_EXPIRED', 'INVALID_KEY']) {
      if (text.contains(code)) return code;
    }
    return text;
  }

  void _add(String name, [Map<String, Object?> data = const {}]) {
    if (!_events.isClosed) _events.add(RealtimeEvent(name, data));
  }

  @override
  void emit(String event, Map<String, Object?> data) {
    final socket = _socket;
    if (socket != null && socket.connected) socket.emit(event, data);
  }

  @override
  void disconnect() => _socket?.disconnect();

  @override
  void dispose() {
    _socket?.dispose();
    _socket = null;
    unawaited(_events.close());
  }
}
