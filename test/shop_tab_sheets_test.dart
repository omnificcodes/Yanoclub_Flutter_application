import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yanoclub_flutter/app/router.dart';
import 'package:yanoclub_flutter/core/network/api_client.dart';
import 'package:yanoclub_flutter/features/auth/session_controller.dart';
import 'package:yanoclub_flutter/features/merchant/order_alerts.dart';
import 'package:yanoclub_flutter/features/merchant/rewards_screens.dart';
import 'package:yanoclub_flutter/shared/models/session.dart';

import 'api_client_test.dart' show FakeAdapter, FakeTokens;

/// Sheets opened from a tab of the merchant shell live on the root navigator
/// (above the floating tab bar). Picking something in them must still close
/// the sheet and hand the choice back, even though the tab's own context
/// belongs to the branch navigator underneath.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Map<String, Object?> merchantJson({String? category}) => {
        'user': {'id': 1, 'name': 'T'},
        'role': 'merchant',
        'is_merchant': true,
        'is_customer': false,
        'customer': null,
        'merchant': {
          'business_id': 1,
          'business_key': 'K',
          'business_name': 'Shop',
          'currency': '₹',
          'value_per_point': 1,
          'staff_role': 'owner',
          'permissions': ['manage_rewards'],
          if (category != null) 'category': category,
        },
      };

  late FakeAdapter adapter;

  ProviderContainer container() {
    adapter = FakeAdapter({
      '/owner/dashboard': (200, {'status': true, 'data': {'total_customers': 3, 'total_revenue': 100, 'points_assigned': 10}}),
      '/owner/business-settings': (200, {'status': true, 'data': {'tax': 0, 'business': {'is_public': true}}}),
      '/owner/business/category': (200, {'status': true, 'message': 'Industry saved.', 'data': {'business_category': 'bakery'}}),
      '/mobile/me': (200, {'status': true, 'data': merchantJson(category: 'bakery')}),
      '/owner/stamp-cards': (200, {'status': true, 'data': []}),
      '/owner/vouchers': (200, {'status': true, 'data': {'vouchers': []}}),
      '/mobile/merchant/orders/pulse': (200, {'status': true, 'data': {'pending': 0, 'latest_id': 0}}),
    });
    final tokens = FakeTokens('t');
    final client = ApiClient(tokens)..dio.httpClientAdapter = adapter;
    return ProviderContainer(overrides: [
      tokenStorageProvider.overrideWithValue(tokens),
      apiClientProvider.overrideWithValue(client),
      sessionProvider.overrideWith(() => _FixedSession(AppSession.fromJson(merchantJson(category: 'automotive')))),
      // The shell's order pulse is not under test; keep its periodic timer out of the fake clock.
      orderPulseProvider.overrideWith(_SilentPulse.new),
    ]);
  }

  Future<void> pumpAt(WidgetTester tester, ProviderContainer c, String location) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    addTearDown(c.dispose);
    final router = c.read(routerProvider);
    router.go(location);
    await tester.pumpWidget(UncontrolledProviderScope(container: c, child: MaterialApp.router(routerConfig: router)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 5));
  }

  testWidgets('choosing an industry on the Shop tab saves it and closes the sheet', (tester) async {
    final c = container();
    await pumpAt(tester, c, '/merchant/shop');
    await settle(tester);

    await tester.scrollUntilVisible(find.text('Industry'), 200, scrollable: find.byType(Scrollable).first);
    await settle(tester);
    expect(find.text('Automotive'), findsOneWidget, reason: 'current industry shown under the Industry row');
    await tester.tap(find.text('Industry'));
    await settle(tester);
    expect(find.text('Your industry'), findsOneWidget);

    await tester.tap(find.text('Bakery'));
    await settle(tester);

    expect(find.text('Your industry'), findsNothing, reason: 'the sheet closes with the choice');
    final save = adapter.requests.where((r) => r.path == '/owner/business/category').toList();
    expect(save, hasLength(1));
    expect(save.single.method, 'POST');
    expect((save.single.data as Map)['category'], 'bakery');
    expect(find.text('Bakery'), findsOneWidget, reason: 'the session was refreshed with the new industry');
    await done(tester);
  });

  testWidgets('picking a voucher type on the Rewards tab opens the create screen', (tester) async {
    final c = container();
    await pumpAt(tester, c, '/merchant/rewards');
    await settle(tester);

    await tester.tap(find.text('Vouchers'));
    await settle(tester);
    await tester.tap(find.byType(FloatingActionButton));
    await settle(tester);
    expect(find.text('What do you want to create?'), findsOneWidget);

    await tester.tap(find.text('Scratch card'));
    await settle(tester);
    expect(find.text('What do you want to create?'), findsNothing, reason: 'the sheet closes with the choice');
    expect(find.byType(CreateVoucherScreen), findsOneWidget, reason: 'the create screen opens with the picked type');
    expect(tester.widget<CreateVoucherScreen>(find.byType(CreateVoucherScreen)).scratch, isTrue);
    await done(tester);
  });
}

class _FixedSession extends SessionController {
  _FixedSession(this._s);
  final AppSession? _s;
  @override
  Future<AppSession?> build() async => _s;
}

class _SilentPulse extends OrderPulseController {
  @override
  OrderPulseState build() => const OrderPulseState();
}
