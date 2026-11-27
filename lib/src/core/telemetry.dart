import 'models.dart';
import 'ring_buffer.dart';

class Telemetry {
  Telemetry({this.capacity = 50, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now,
      _logs = RingBuffer<LogEntry>(capacity),
      _breadcrumbs = RingBuffer<Breadcrumb>(capacity),
      _network = RingBuffer<NetworkEntry>(capacity);

  static const maxMessageLength = 2000;

  final int capacity;
  final DateTime Function() _clock;
  final RingBuffer<LogEntry> _logs;
  final RingBuffer<Breadcrumb> _breadcrumbs;
  final RingBuffer<NetworkEntry> _network;

  String? currentScreen;

  String now() => isoNow(_clock);

  void log(String message, FeedDeskLogLevel level) {
    _logs.add(LogEntry(level, _truncate(message), now()));
  }

  void breadcrumb(
    BreadcrumbType type,
    String message, [
    Map<String, Object?>? data,
  ]) {
    _breadcrumbs.add(Breadcrumb(type, _truncate(message), now(), data));
  }

  void network(NetworkEntry entry) => _network.add(entry);

  void screen(String name) {
    if (name.isEmpty || name == currentScreen) return;
    currentScreen = name;
    breadcrumb(BreadcrumbType.navigation, name);
  }

  List<LogEntry> get logs => _logs.toList();

  List<Breadcrumb> get breadcrumbs => _breadcrumbs.toList();

  List<NetworkEntry> get networkEntries => _network.toList();

  void clear() {
    _logs.clear();
    _breadcrumbs.clear();
    _network.clear();
  }

  static String _truncate(String value) => value.length <= maxMessageLength
      ? value
      : value.substring(0, maxMessageLength);
}
