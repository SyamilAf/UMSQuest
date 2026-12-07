import 'dart:async';

/// One value read from Firestore, kept in memory for this session so tabs
/// that need the same data share a single read instead of each downloading
/// it again (the web build has no Firestore disk cache, so every `.get()`
/// is a trip to the server).
///
/// - [get] returns the kept value while it is younger than [maxAge];
///   otherwise it loads. Callers asking while a load is running share it.
/// - [value] is the last value read, however old: a screen shows it at once
///   and replaces it when its own [get] returns (stale while revalidate).
/// - [invalidate] after this device writes the data, so the next [get]
///   reads it again; a load already running when it was called is not
///   kept, because it may have started before the write.
/// - [keep] decides whether a loaded value is kept at all. Lists say no to
///   an empty result: Firestore web can answer an empty list from its
///   cache while it thinks it is offline, and that must not stick.
class SessionCache<T> {
  SessionCache(this.maxAge, {this.keep});

  final Duration maxAge;
  final bool Function(T value)? keep;

  T? _value;
  DateTime? _readAt;
  Future<T>? _pending;
  int _generation = 0;

  /// The last value read (null before the first), however old.
  T? get value => _value;

  bool get _isFresh => _readAt != null && DateTime.now().difference(_readAt!) < maxAge;

  /// The kept value while fresh, else a load ([force]: always a new load,
  /// for pull to refresh).
  Future<T> get(Future<T> Function() load, {bool force = false}) {
    if (!force) {
      if (_isFresh) return Future.value(_value as T);
      if (_pending case final pending?) return pending;
    }
    final generation = ++_generation;
    // Callers from now on share this load rather than the older value.
    _readAt = null;
    final future = load().then(
      (value) {
        if (generation == _generation) {
          _pending = null;
          if (keep?.call(value) ?? true) {
            _value = value;
            _readAt = DateTime.now();
          }
        }
        return value;
      },
      onError: (Object error, StackTrace stack) {
        if (generation == _generation) _pending = null;
        Error.throwWithStackTrace(error, stack);
      },
    );
    _pending = future;
    return future;
  }

  /// The next [get] reads again. The last value stays for [value].
  void invalidate() {
    _generation++;
    _pending = null;
    _readAt = null;
  }
}

/// A [SessionCache] per key (a user id).
class SessionCaches<T> {
  SessionCaches(this.maxAge, {this.keep});

  final Duration maxAge;
  final bool Function(T value)? keep;
  final Map<String, SessionCache<T>> _caches = {};

  SessionCache<T> operator [](String key) => _caches.putIfAbsent(key, () => SessionCache<T>(maxAge, keep: keep));

  T? valueFor(String key) => _caches[key]?.value;

  void invalidate(String key) => _caches[key]?.invalidate();
}
