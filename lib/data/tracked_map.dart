import 'dart:collection';

/// A string-keyed map that can report which keys were written or removed
/// since a reader last looked, so a reader can find changes without scanning
/// the whole map. Tracking is off until [tracking] is set, so a store with no
/// reader pays nothing.
class TrackedMap<V> extends MapBase<String, V> {
  TrackedMap([Map<String, V>? inner]) : _inner = inner ?? <String, V>{};

  Map<String, V> _inner;
  bool _tracking = false;
  bool _all = false;
  final Set<String> _dirty = <String>{};

  /// Past this many distinct keys the journal gives up and reports "unknown".
  static const int journalCap = 20000;

  bool get tracking => _tracking;

  set tracking(bool on) {
    _tracking = on;
    _all = false;
    _dirty.clear();
  }

  /// Swaps the whole contents (a load, a merge result, a reset).
  void replace(Map<String, V> next) {
    _inner = next;
    if (_tracking) {
      _all = true;
      _dirty.clear();
    }
  }

  /// The keys touched since the last call, or null when that is unknown
  /// (the map was replaced or the journal overflowed) and the reader has to
  /// look at everything. Clears the journal.
  Set<String>? drainChanged() {
    if (_all) {
      _all = false;
      _dirty.clear();
      return null;
    }
    final out = Set<String>.of(_dirty);
    _dirty.clear();
    return out;
  }

  void _mark(String key) {
    if (!_tracking || _all) return;
    _dirty.add(key);
    if (_dirty.length > journalCap) {
      _all = true;
      _dirty.clear();
    }
  }

  @override
  V? operator [](Object? key) => _inner[key];

  @override
  void operator []=(String key, V value) {
    _inner[key] = value;
    _mark(key);
  }

  @override
  V? remove(Object? key) {
    final had = _inner.containsKey(key);
    final v = _inner.remove(key);
    if (had && key is String) _mark(key);
    return v;
  }

  @override
  void clear() {
    if (_inner.isNotEmpty && _tracking) {
      _all = true;
      _dirty.clear();
    }
    _inner.clear();
  }

  @override
  Iterable<String> get keys => _inner.keys;

  @override
  Iterable<V> get values => _inner.values;

  @override
  Iterable<MapEntry<String, V>> get entries => _inner.entries;

  @override
  int get length => _inner.length;

  @override
  bool get isEmpty => _inner.isEmpty;

  @override
  bool get isNotEmpty => _inner.isNotEmpty;

  @override
  bool containsKey(Object? key) => _inner.containsKey(key);

  @override
  void forEach(void Function(String key, V value) action) =>
      _inner.forEach(action);
}
