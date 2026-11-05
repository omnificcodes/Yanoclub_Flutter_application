import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:yanoclub_flutter/app/router.dart';
import 'package:yanoclub_flutter/core/network/api_client.dart';
import 'package:yanoclub_flutter/core/push/push_messaging.dart';
import 'package:yanoclub_flutter/core/push/push_registrar.dart';
import 'package:yanoclub_flutter/features/auth/session_controller.dart';
import 'package:yanoclub_flutter/features/merchant/merchant_screens.dart';
import 'package:yanoclub_flutter/features/merchant/order_alerts.dart';
import 'package:yanoclub_flutter/features/push/push_providers.dart';
import 'package:yanoclub_flutter/shared/models/session.dart';
import 'package:yanoclub_flutter/shared/models/shop_order.dart';
import 'package:yanoclub_flutter/shared/repositories/merchant_repository.dart';

import 'api_client_test.dart' show FakeAdapter, FakeTokens;

/// Push notifications for new orders: registering this device for a signed-in merchant,
/// keeping the token fresh, removing it on sign-out, and opening the Orders tab from a
/// tapped notification. The phone's push service is always a fake.

class FakePush implements PushMessaging {
  FakePush({this.available = true, this.currentToken = 'fcm-token-1', this.launchedBy});

  bool available;
  String? currentToken;
  PushMessage? launchedBy;
  bool failToken = false;

  int inits = 0;
  int permissionAsks = 0;
  int deletes = 0;
  final refresh = StreamController<String>.broadcast();
  final foreground = StreamController<PushMessage>.broadcast();
  final opened = StreamController<PushMessage>.broadcast();

  @override
  String get platform => 'android';

  @override
  Future<bool> init() async {
    inits++;
    return available;
  }

  @override
  Future<bool> requestPermission() async {
    permissionAsks++;
    return true;
  }

  @override
  Future<String?> token() async {
    if (failToken) throw StateError('no play services');
    return currentToken;
  }

  @override
  Future<void> deleteToken() async {
    deletes++;
    currentToken = null;
  }

  @override
  Stream<String> get onTokenRefresh => refresh.stream;
  @override
  Stream<PushMessage> get onForegroundMessage => foreground.stream;
  @override
  Stream<PushMessage> get onOpened => opened.stream;
  @override
  Future<PushMessage?> initialMessage() async => launchedBy;
}

const _newOrder = PushMessage({'type': 'new_order', 'order_id': '42', 'order_no': 'YC42', 'route': '/merchant/orders'});

AppSession _session({required bool merchant}) => AppSession.fromJson({
      'user': {'id': 1, 'name': 'T'},
      'role': merchant ? 'merchant' : 'customer',
      'is_merchant': merchant,
      'is_customer': !merchant,
      'customer': merchant ? null : {'id': 5, 'total_points': 0},
      'merchant': merchant ? {'business_id': 1, 'business_key': 'KEY12345', 'business_name': 'Cash-Wa', 'currency': '₹', 'value_per_point': 1, 'staff_role': 'owner', 'permissions': []} : null,
    });

Map<String, dynamic> _me({required bool merchant}) => {
      'status': true,
      'data': {
        'user': {'id': 1, 'name': 'T'},
        'role': merchant ? 'merchant' : 'customer',
        'is_merchant': merchant,
        'is_customer': !merchant,
        'customer': merchant ? null : {'id': 5, 'total_points': 0},
        'merchant': merchant ? {'business_id': 1, 'business_key': 'KEY12345', 'business_name': 'Cash-Wa', 'currency': 'Rs', 'value_per_point': 1, 'staff_role': 'owner', 'permissions': []} : null,
      },
    };

/// A session that is already known (no network), like the other suites use.
class _FixedSession extends SessionController {
  _FixedSession(this._s);
  final AppSession? _s;
  @override
  Future<AppSession?> build() async => _s;
}

/// A session whose restore can be held back, to act out a cold start.
class _SlowSession extends SessionController {
  _SlowSession(this._gate);
  final Completer<AppSession?> _gate;
  @override
  Future<AppSession?> build() => _gate.future;
}

class _PulseRepo extends MerchantRepository {
  _PulseRepo() : super(ApiClient(FakeTokens('t'))..dio.httpClientAdapter = FakeAdapter({}), 'KEY12345');
  int pulses = 0;
  int latestId = 10;
  @override
  Future<OrderPulse> orderPulse() async {
    pulses++;
    return OrderPulse(pending: 1, open: 1, latestId: latestId, latestTitle: 'Ravi Kumar', latestText: 'Foam Car Wash');
  }
}

class _Player implements OrderAlertPlayer {
  int plays = 0;
  @override
  Future<void> play() async => plays++;
}

void main() {
  late FakeAdapter adapter;
  late FakeTokens tokens;
  late ApiClient client;

  setUp(() {
    adapter = FakeAdapter({
      '/mobile/devices': (200, {'status': true, 'data': {'registered': true, 'push_enabled': true}}),
      '/mobile/devices/remove': (200, {'status': true, 'data': {'removed': true}}),
      '/logout': (200, {'status': 'success', 'message': 'Logged out successfully'}),
      '/mobile/me': (200, _me(merchant: true)),
    });
    tokens = FakeTokens('tok-123');
    client = ApiClient(tokens)..dio.httpClientAdapter = adapter;
  });

  List<String> paths() => adapter.requests.map((r) => r.path).toList();
  Map<String, dynamic> body(RequestOptions r) => r.data is String ? jsonDecode(r.data as String) as Map<String, dynamic> : Map<String, dynamic>.from(r.data as Map);
  List<RequestOptions> sentTo(String path) => adapter.requests.where((r) => r.path == path).toList();

  /// Let queued microtasks and stream events run.
  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

  group('PushRegistrar', () {
    test('registers the device of a signed-in merchant, with its bearer token', () async {
      final push = FakePush();
      final registrar = PushRegistrar(client, push);

      await registrar.sync(isMerchant: true);

      expect(push.permissionAsks, 1);
      final sent = sentTo('/mobile/devices');
      expect(sent, hasLength(1));
      expect(body(sent.single), {'token': 'fcm-token-1', 'platform': 'android'});
      expect(sent.single.headers['Authorization'], 'Bearer tok-123');
      expect(registrar.registeredToken, 'fcm-token-1');
    });

    test('guests and customers are never asked for permission and never touch the push service', () async {
      final push = FakePush();
      final registrar = PushRegistrar(client, push);

      await registrar.sync(isMerchant: false);
      await registrar.unregister();

      expect([push.inits, push.permissionAsks, push.deletes], [0, 0, 0]);
      expect(adapter.requests, isEmpty);
    });

    test('a build without Firebase stays quiet: no prompt, no request, no error', () async {
      final push = FakePush(available: false);
      final registrar = PushRegistrar(client, push);

      await registrar.sync(isMerchant: true);
      await registrar.unregister();

      expect(push.permissionAsks, 0);
      expect(push.deletes, 0);
      expect(adapter.requests, isEmpty);
    });

    test('a replaced token is sent again while signed in, and ignored after sign-out', () async {
      final push = FakePush();
      final registrar = PushRegistrar(client, push);
      await registrar.sync(isMerchant: true);

      push.refresh.add('fcm-token-2');
      await settle();
      expect(sentTo('/mobile/devices').map((r) => body(r)['token']), ['fcm-token-1', 'fcm-token-2']);
      expect(registrar.registeredToken, 'fcm-token-2');

      await registrar.unregister();
      push.refresh.add('fcm-token-3');
      await settle();
      expect(sentTo('/mobile/devices'), hasLength(2));
    });

    test('signing out removes the device from the server and discards the token', () async {
      final push = FakePush();
      final registrar = PushRegistrar(client, push);
      await registrar.sync(isMerchant: true);

      await registrar.unregister();

      expect(body(sentTo('/mobile/devices/remove').single), {'token': 'fcm-token-1'});
      expect(push.deletes, 1);
      expect(registrar.registeredToken, isNull);

      await registrar.unregister(); // twice is harmless
      expect(sentTo('/mobile/devices/remove'), hasLength(1));
      expect(push.deletes, 1);
    });

    test('a session the server already dropped only discards the token locally', () async {
      final push = FakePush();
      final registrar = PushRegistrar(client, push);
      await registrar.sync(isMerchant: true);

      await registrar.unregister(remote: false);

      expect(sentTo('/mobile/devices/remove'), isEmpty);
      expect(push.deletes, 1);
    });

    test('no network, an older server or a missing token never throw', () async {
      final push = FakePush();
      final registrar = PushRegistrar(client, push);

      adapter.failNetworkTimes = 1;
      await registrar.sync(isMerchant: true);
      expect(registrar.registeredToken, isNull);

      adapter.routes.remove('/mobile/devices'); // server without the endpoint: 404
      await registrar.sync(isMerchant: true);
      expect(registrar.registeredToken, isNull);

      push.failToken = true;
      await registrar.sync(isMerchant: true);

      adapter.routes.remove('/mobile/devices/remove');
      await registrar.unregister();
      expect(push.deletes, 1);
    });

    test('signing in again after a sign-out registers the new token', () async {
      final push = FakePush();
      final registrar = PushRegistrar(client, push);
      await registrar.sync(isMerchant: true);
      await registrar.unregister();

      push.currentToken = 'fcm-token-new';
      await registrar.sync(isMerchant: true);

      expect(body(sentTo('/mobile/devices').last)['token'], 'fcm-token-new');
      expect(registrar.registeredToken, 'fcm-token-new');
    });
  });

  group('session', () {
    ProviderContainer container(FakePush push, {SessionController Function()? session}) {
      final c = ProviderContainer(overrides: [
        tokenStorageProvider.overrideWithValue(tokens),
        apiClientProvider.overrideWithValue(client),
        pushMessagingProvider.overrideWithValue(push),
        if (session != null) sessionProvider.overrideWith(session),
      ]);
      addTearDown(c.dispose);
      return c;
    }

    test('restoring a merchant session at launch registers the device', () async {
      final push = FakePush();
      final c = container(push);

      final session = await c.read(sessionProvider.future);
      await settle();

      expect(session?.isMerchant, isTrue);
      expect(paths(), ['/mobile/me', '/mobile/devices']);
    });

    test('a customer session registers nothing', () async {
      adapter.routes['/mobile/me'] = (200, _me(merchant: false));
      final push = FakePush();
      final c = container(push);

      await c.read(sessionProvider.future);
      await settle();

      expect(paths(), ['/mobile/me']);
      expect(push.permissionAsks, 0);
    });

    test('signing in registers, signing out unregisters before the session token is given up', () async {
      tokens = FakeTokens(null);
      client = ApiClient(tokens)..dio.httpClientAdapter = adapter;
      final push = FakePush();
      final c = container(push);
      expect(await c.read(sessionProvider.future), isNull);

      await c.read(sessionProvider.notifier).establish('tok-new', _session(merchant: true));
      await settle();
      expect(paths(), ['/mobile/devices']);
      expect(sentTo('/mobile/devices').single.headers['Authorization'], 'Bearer tok-new');

      await c.read(sessionProvider.notifier).signOut();

      expect(paths(), ['/mobile/devices', '/mobile/devices/remove', '/logout']);
      expect(sentTo('/mobile/devices/remove').single.headers['Authorization'], 'Bearer tok-new');
      expect(push.deletes, 1);
      expect(await tokens.read(), isNull);
      expect(c.read(sessionProvider).value, isNull);
    });

    test('a failing push service never blocks signing out', () async {
      final push = FakePush();
      final c = container(push);
      await c.read(sessionProvider.future);
      await settle();
      adapter.routes['/mobile/devices/remove'] = (500, {'message': 'Server Error'});

      await c.read(sessionProvider.notifier).signOut();

      expect(await tokens.read(), isNull);
      expect(c.read(sessionProvider).value, isNull);
    });
  });

  group('tapping a notification', () {
    test('only a new-order push leads anywhere', () {
      expect(pushRouteFor(_newOrder), '/merchant/orders');
      expect(pushRouteFor(const PushMessage({'type': 'promo', 'route': '/merchant/settings/system'})), isNull);
      expect(pushRouteFor(const PushMessage({})), isNull);
    });

    Future<GoRouter> pump(WidgetTester tester, ProviderContainer c) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      addTearDown(c.dispose);
      final router = c.read(routerProvider);
      c.read(pushTapHandlerProvider);
      await tester.pumpWidget(UncontrolledProviderScope(container: c, child: MaterialApp.router(routerConfig: router)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      return router;
    }

    String loc(GoRouter r) => r.routerDelegate.currentConfiguration.uri.toString();

    Future<void> done(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 5));
    }

    ProviderContainer container(FakePush push, SessionController Function() session, {_PulseRepo? repo, _Player? player}) {
      final quiet = FakeAdapter({
        '/public/shops': (200, {'status': true, 'data': [], 'meta': {}}),
        '/public/offers': (200, {'status': true, 'data': [], 'meta': {}}),
        '/public/categories': (200, {'status': true, 'data': {'shop_categories': [], 'offer_categories': []}}),
        '/mobile/devices': (200, {'status': true, 'data': {'registered': true, 'push_enabled': true}}),
      });
      final api = ApiClient(tokens)..dio.httpClientAdapter = quiet;
      return ProviderContainer(overrides: [
        tokenStorageProvider.overrideWithValue(tokens),
        apiClientProvider.overrideWithValue(api),
        pushMessagingProvider.overrideWithValue(push),
        sessionProvider.overrideWith(session),
        if (repo != null) merchantRepositoryProvider.overrideWithValue(repo),
        orderAlertPlayerProvider.overrideWithValue(player ?? _Player()),
        orderPulseIntervalProvider.overrideWithValue(const Duration(hours: 1)),
      ]);
    }

    testWidgets('with the app in the background it opens the Orders tab', (tester) async {
      final push = FakePush();
      final c = container(push, () => _FixedSession(_session(merchant: true)), repo: _PulseRepo());
      final router = await pump(tester, c);
      router.go('/merchant');
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(() => c.read(pushRegistrarProvider).sync(isMerchant: true));

      push.opened.add(_newOrder);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 50));

      expect(loc(router), '/merchant/orders');
      await done(tester);
    });

    testWidgets('a tap that launches the app waits for the session, then opens the Orders tab', (tester) async {
      final push = FakePush(launchedBy: _newOrder);
      final gate = Completer<AppSession?>();
      final c = container(push, () => _SlowSession(gate), repo: _PulseRepo());
      final router = await pump(tester, c);
      await tester.runAsync(() => c.read(pushRegistrarProvider).sync(isMerchant: true));
      await tester.pump(const Duration(milliseconds: 50));
      expect(loc(router), '/', reason: 'nothing moves while the stored session is still being restored');

      gate.complete(_session(merchant: true));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 50));

      expect(loc(router), '/merchant/orders');
      await done(tester);
    });

    testWidgets('a customer (or nobody) signed in is never taken to a merchant screen', (tester) async {
      final push = FakePush();
      final c = container(push, () => _FixedSession(_session(merchant: false)));
      final router = await pump(tester, c);
      await tester.runAsync(() => c.read(pushRegistrarProvider).sync(isMerchant: true)); // e.g. a stale registration

      push.opened.add(_newOrder);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 50));

      expect(loc(router), '/');
      await done(tester);
    });

    testWidgets('a push while the app is open checks for the order now; the pulse still rings the chime', (tester) async {
      final push = FakePush();
      final repo = _PulseRepo();
      final player = _Player();
      final c = container(push, () => _FixedSession(_session(merchant: true)), repo: repo, player: player);
      final router = await pump(tester, c);
      router.go('/merchant');
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(() => c.read(pushRegistrarProvider).sync(isMerchant: true));
      expect(find.byType(MerchantShell), findsOneWidget);
      final before = repo.pulses;
      expect(before, greaterThan(0), reason: 'the in-app pulse runs as before');
      expect(player.plays, 0, reason: 'orders already waiting at launch do not chime');

      repo.latestId = 11; // the order the push is about
      push.foreground.add(_newOrder);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));

      expect(repo.pulses, before + 1);
      expect(player.plays, 1);
      expect(find.text('Ravi Kumar'), findsOneWidget); // the banner
      await tester.pump(const Duration(seconds: 13)); // let the banner hide itself
      await done(tester);
    });
  });
}
