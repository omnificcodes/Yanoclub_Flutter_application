import 'dart:async';

import '../network/api_client.dart';
import 'push_messaging.dart';

/// Keeps the server's list of this shop's devices in step with who is signed in here,
/// so a new online order can ring the phone while the app is closed.
///
/// - Only merchants (owner or staff) are registered, and only they are asked for
///   notification permission. Guests and customers never touch the push service.
/// - The token is sent after sign-in, on every start while signed in, and whenever
///   the push service replaces it.
/// - Signing out removes it from the server and discards it on the device.
///
/// Nothing here can fail a sign-in or a sign-out: a build without Firebase, a refused
/// permission, no network or an older server all leave the app working as before
/// (the in-app alert while it is open, plus the shop's order email).
class PushRegistrar {
  PushRegistrar(this._api, this._push);

  final ApiClient _api;
  final PushMessaging _push;

  bool _active = false;
  bool _listening = false;
  String? _registered;
  StreamSubscription<String>? _refresh;
  final List<StreamSubscription<PushMessage>> _subs = [];
  // Taps are kept until the app is ready to act on them; arrivals are only of interest live.
  final _opened = StreamController<PushMessage>();
  final _foreground = StreamController<PushMessage>.broadcast();

  /// Taps on a notification, including the one that launched the app. Single listener.
  Stream<PushMessage> get opened => _opened.stream;

  /// Pushes that arrive while the app is on screen.
  Stream<PushMessage> get foreground => _foreground.stream;

  /// The token the server currently holds for this device (null when not registered).
  String? get registeredToken => _registered;

  /// Call whenever the signed-in account is known: at launch and after sign-in.
  Future<void> sync({required bool isMerchant}) async {
    if (!isMerchant) return;
    _active = true;
    try {
      if (!await _push.init()) return;
      _listen();
      await _push.requestPermission();
      // Registered even when the user said no: allowing notifications later in the
      // phone's settings then works without opening the app again.
      final token = await _push.token();
      if (token == null || !_active) return;
      await _send(token);
      _refresh ??= _push.onTokenRefresh.listen((t) {
        if (_active) _send(t);
      });
    } catch (_) {
      // Push is an extra: the app keeps working without it.
    }
  }

  /// Call before the session ends. [remote] is false when the server has already
  /// dropped the session (expired token, deleted account).
  Future<void> unregister({bool remote = true}) async {
    if (!_active) return;
    _active = false;
    await _refresh?.cancel();
    _refresh = null;
    final token = _registered;
    _registered = null;
    try {
      if (!await _push.init()) return;
      if (remote && token != null) {
        await _api.post('/mobile/devices/remove', data: {'token': token}, allow401: true).timeout(const Duration(seconds: 8));
      }
    } catch (_) {
      // Signing out on the server removes the device too.
    }
    try {
      // The old token must not keep ringing for a shop nobody is signed in to here.
      await _push.deleteToken();
    } catch (_) {}
  }

  Future<void> _send(String token) async {
    try {
      await _api.post('/mobile/devices', data: {'token': token, 'platform': _push.platform});
      if (_active) _registered = token;
    } catch (_) {
      // Offline, or a server without the endpoint yet: the next start tries again.
    }
  }

  void _listen() {
    if (_listening) return;
    _listening = true;
    _subs.add(_push.onOpened.listen(_opened.add, onError: (_) {}));
    _subs.add(_push.onForegroundMessage.listen(_foreground.add, onError: (_) {}));
    _push.initialMessage().then((m) {
      if (m != null && !_opened.isClosed) _opened.add(m);
    }).catchError((_) {});
  }

  void dispose() {
    _refresh?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    _opened.close();
    _foreground.close();
  }
}
