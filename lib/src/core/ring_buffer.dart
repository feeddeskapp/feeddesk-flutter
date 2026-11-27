import 'dart:collection';

class RingBuffer<T> {
  RingBuffer(this.capacity) : assert(capacity > 0);

  final int capacity;
  final ListQueue<T> _items = ListQueue<T>();

  int get length => _items.length;

  bool get isEmpty => _items.isEmpty;

  void add(T item) {
    if (_items.length == capacity) _items.removeFirst();
    _items.addLast(item);
  }

  List<T> toList() => List<T>.unmodifiable(_items);

  void clear() => _items.clear();
}
