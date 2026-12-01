import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

// Web only (imported only by CampusMapWebScreen): keeps the phone's screen
// on during navigation with the browser's Screen Wake Lock API. No plugin,
// so nothing is added to the Android app.

/// Keeps the screen on between [acquire] and [release].
///
/// Browsers drop the lock whenever the page is hidden (another tab, the
/// phone locked), so it is asked for again when the page comes back. If the
/// browser doesn't support it or refuses (e.g. battery saver), nothing
/// happens and navigation carries on as normal.
class WebWakeLock {
  bool _wanted = false;

  /// Bumped on every acquire/release, so a request that finishes after
  /// navigation has ended (or restarted) gives its lock straight back.
  int _generation = 0;
  web.WakeLockSentinel? _sentinel;
  JSFunction? _visibilityListener;

  static bool get _supported {
    try {
      return (web.window.navigator as JSObject).has('wakeLock');
    } catch (_) {
      return false;
    }
  }

  /// Call it straight from a tap where possible: some browsers only grant
  /// the lock in response to the user.
  void acquire() {
    if (_wanted) return;
    _wanted = true;
    _generation++;
    if (!_supported) return;
    final listener = _visibilityListener ??= ((web.Event _) {
      final sentinel = _sentinel;
      if (_wanted && web.document.visibilityState == 'visible' && (sentinel == null || sentinel.released)) {
        _request(_generation);
      }
    }).toJS;
    web.document.addEventListener('visibilitychange', listener);
    _request(_generation);
  }

  void release() {
    if (!_wanted) return;
    _wanted = false;
    _generation++;
    final listener = _visibilityListener;
    if (listener != null) web.document.removeEventListener('visibilitychange', listener);
    final sentinel = _sentinel;
    _sentinel = null;
    if (sentinel != null) _letGo(sentinel);
  }

  Future<void> _request(int generation) async {
    try {
      final sentinel = await web.window.navigator.wakeLock.request('screen').toDart;
      if (!_wanted || generation != _generation) {
        _letGo(sentinel);
        return;
      }
      final old = _sentinel;
      _sentinel = sentinel;
      if (old != null && old != sentinel) _letGo(old);
    } catch (_) {
      // Not allowed right now (hidden page, battery saver...): ignore.
    }
  }

  static void _letGo(web.WakeLockSentinel sentinel) {
    try {
      unawaited(sentinel.release().toDart.then((_) {}, onError: (Object _) {}));
    } catch (_) {}
  }
}
