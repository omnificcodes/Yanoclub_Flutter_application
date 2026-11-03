import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:yanoclub_flutter/app/router.dart';
import 'package:yanoclub_flutter/core/network/api_client.dart';
import 'package:yanoclub_flutter/features/auth/session_controller.dart';
import 'package:yanoclub_flutter/shared/models/session.dart';

import 'api_client_test.dart' show FakeAdapter, FakeTokens;

/// Route guards are driven by the trusted session, never by client flags.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  AppSession session({required bool merchant}) => AppSession.fromJson({
        'user': {'id': 1, 'name': 'T'},
        'role': merchant ? 'merchant' : 'customer',
        'is_merchant': merchant,
        'is_customer': !merchant,
        'customer': merchant ? null : {'id': 5, 'total_points': 0},
        'merchant': merchant ? {'business_id': 1, 'business_key': 'K', 'business_name': 'Shop', 'currency': '₹', 'value_per_point': 1, 'staff_role': 'owner', 'permissions': []} : null,
      });

  ProviderContainer containerWith(AppSession? s, {String? token}) {
    final adapter = FakeAdapter({
      '/public/shops': (200, {'status': true, 'data': [], 'meta': {}}),
      '/public/offers': (200, {'status': true, 'data': [], 'meta': {}}),
      '/public/categories': (200, {'status': true, 'data': {'shop_categories': [], 'offer_categories': []}}),
      '/mobile/me': (401, {'message': 'Unauthenticated.'}),
    });
    final tokens = FakeTokens(token);
    final client = ApiClient(tokens)..dio.httpClientAdapter = adapter;
    return ProviderContainer(overrides: [
      tokenStorageProvider.overrideWithValue(tokens),
      apiClientProvider.overrideWithValue(client),
      sessionProvider.overrideWith(() => _FixedSession(s)),
    ]);
  }

  Future<GoRouter> pumpAt(WidgetTester tester, ProviderContainer c, String location) async {
    // Phone-sized surface; disposing the container cancels provider keep-alive timers.
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    addTearDown(c.dispose);
    final router = c.read(routerProvider);
    router.go(location);
    await tester.pumpWidget(UncontrolledProviderScope(container: c, child: MaterialApp.router(routerConfig: router)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    return router;
  }

  String loc(GoRouter r) => r.routerDelegate.currentConfiguration.uri.toString();

  /// Let provider keep-alive timers elapse so the test binding sees none pending.
  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 5));
  }

  testWidgets('guest can open the home tab without a login wall', (tester) async {
    final c = containerWith(null);
    final r = await pumpAt(tester, c, '/');
    expect(loc(r), '/');
    expect(find.byType(AlertDialog), findsNothing);
    await done(tester);
  });

  testWidgets('guest is bounced away from the merchant POS', (tester) async {
    final c = containerWith(null);
    final r = await pumpAt(tester, c, '/merchant');
    expect(loc(r), '/');
    await done(tester);
  });

  testWidgets('guest opening a private customer route lands on sign-in', (tester) async {
    final c = containerWith(null);
    final r = await pumpAt(tester, c, '/me/qr');
    expect(loc(r), '/auth');
    await done(tester);
  });

  testWidgets('customer cannot reach merchant routes', (tester) async {
    final c = containerWith(session(merchant: false));
    final r = await pumpAt(tester, c, '/merchant/customers');
    expect(loc(r), '/');
    await done(tester);
  });

  testWidgets('merchant reaches the POS and is kept off /auth', (tester) async {
    final c = containerWith(session(merchant: true));
    final r = await pumpAt(tester, c, '/merchant');
    expect(loc(r), '/merchant');
    r.go('/auth');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(loc(r), '/merchant');
    await done(tester);
  });

  testWidgets('business account never sees the customer home: / opens the POS', (tester) async {
    final c = containerWith(session(merchant: true));
    final r = await pumpAt(tester, c, '/');
    expect(loc(r), '/merchant');
    await done(tester);
  });

  testWidgets('business account is kept off customer tabs and wallet screens', (tester) async {
    final c = containerWith(session(merchant: true));
    final r = await pumpAt(tester, c, '/merchant');
    for (final path in ['/explore', '/offers', '/rewards', '/profile', '/me/qr', '/search']) {
      r.go(path);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(loc(r), '/merchant', reason: path);
    }
    await done(tester);
  });

  testWidgets('business account can still preview its shop page', (tester) async {
    final c = containerWith(session(merchant: true));
    final r = await pumpAt(tester, c, '/shops/1');
    expect(loc(r), '/shops/1');
    await done(tester);
  });

  testWidgets('signed-in customer opening /auth goes home', (tester) async {
    final c = containerWith(session(merchant: false));
    final r = await pumpAt(tester, c, '/auth');
    expect(loc(r), '/');
    await done(tester);
  });

  test('a stored token that the server rejects yields guest mode and clears the token', () async {
    final adapter = FakeAdapter({'/mobile/me': (401, {'message': 'Unauthenticated.'})});
    final tokens = FakeTokens('dead-token');
    final client = ApiClient(tokens)..dio.httpClientAdapter = adapter;
    final c = ProviderContainer(overrides: [tokenStorageProvider.overrideWithValue(tokens), apiClientProvider.overrideWithValue(client)]);
    final s = await c.read(sessionProvider.future);
    expect(s, isNull);
    expect(await tokens.read(), isNull);
  });

  test('sign-out clears the token and invalidates registered private providers', () async {
    final adapter = FakeAdapter({'/logout': (200, {'status': 'success'})});
    final tokens = FakeTokens('t');
    final client = ApiClient(tokens)..dio.httpClientAdapter = adapter;
    var builds = 0;
    final private = Provider<int>((ref) => ++builds);
    privateDataProviders.add(private);
    final c = ProviderContainer(overrides: [
      tokenStorageProvider.overrideWithValue(tokens),
      apiClientProvider.overrideWithValue(client),
      sessionProvider.overrideWith(() => _FixedSession(session(merchant: false))),
    ]);
    c.read(private);
    await c.read(sessionProvider.future);
    await c.read(sessionProvider.notifier).signOut();
    expect(await tokens.read(), isNull);
    expect(c.read(sessionProvider).value, isNull);
    c.read(private);
    expect(builds, 2, reason: 'private data must be rebuilt for the next account');
  });
}

class _FixedSession extends SessionController {
  _FixedSession(this._s);
  final AppSession? _s;
  @override
  Future<AppSession?> build() async => _s;
}
