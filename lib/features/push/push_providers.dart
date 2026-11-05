import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/router.dart';
import '../../core/push/push_messaging.dart';
import '../auth/session_controller.dart';

/// Pushes that arrive while the app is on screen. The system shows nothing then,
/// so the merchant shell uses them to check for new orders straight away.
final pushForegroundProvider = StreamProvider<PushMessage>((ref) => ref.watch(pushRegistrarProvider).foreground);

/// Where a tapped notification leads. Only routes named here can be opened by a push.
String? pushRouteFor(PushMessage message) => message.isNewOrder ? '/merchant/orders' : null;

/// Opens the Orders tab when the shop taps a new-order notification, whether the app
/// was in the background or closed. A tap that launches the app waits here until the
/// stored session has been restored; it is dropped when nobody (or a customer) is
/// signed in, so a notification can never open a merchant screen for someone else.
class PushTapHandler {
  PushTapHandler(this._ref) {
    _sub = _ref.watch(pushRegistrarProvider).opened.listen((message) {
      _pending = pushRouteFor(message);
      _flush();
    });
    _ref.listen(sessionProvider, (_, __) => _flush());
  }

  final Ref _ref;
  StreamSubscription<PushMessage>? _sub;
  String? _pending;

  void _flush() {
    final route = _pending;
    if (route == null) return;
    final session = _ref.read(sessionProvider);
    if (session.isLoading) return;
    _pending = null;
    if (session.value?.isMerchant ?? false) _ref.read(routerProvider).go(route);
  }

  void dispose() => _sub?.cancel();
}

/// Watched by the app widget so taps are handled for as long as the app lives.
final pushTapHandlerProvider = Provider<PushTapHandler>((ref) {
  final handler = PushTapHandler(ref);
  ref.onDispose(handler.dispose);
  return handler;
});
