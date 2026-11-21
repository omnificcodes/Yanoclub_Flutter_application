import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yanoclub_flutter/app/router.dart';
import 'package:yanoclub_flutter/core/network/api_client.dart';
import 'package:yanoclub_flutter/core/theme/app_theme.dart';
import 'package:yanoclub_flutter/core/widgets/desktop.dart';
import 'package:yanoclub_flutter/features/auth/session_controller.dart';
import 'package:yanoclub_flutter/features/merchant/held_sales.dart';
import 'package:yanoclub_flutter/features/merchant/merchant_providers.dart';
import 'package:yanoclub_flutter/features/shell/customer_shell.dart';
import 'package:yanoclub_flutter/shared/models/loyalty.dart';
import 'package:yanoclub_flutter/shared/models/session.dart';
import 'package:yanoclub_flutter/shared/models/shop.dart';
import 'package:yanoclub_flutter/shared/models/shop_order.dart';
import 'package:yanoclub_flutter/shared/repositories/merchant_repository.dart';

import 'api_client_test.dart' show FakeTokens;

/// The merchant side on a desktop-sized window: a top bar and the billing desk (items on
/// the left, the live bill on the right). Phones and tablets keep the mobile screens.

PosCustomer _customer(int id, String name) => PosCustomer.fromJson({
      'id': id,
      'name': name,
      'total_rewards': 10,
      'claimed_rewards': 0,
      'total_visits': 2,
      'user': {'phone': '9876505313', 'country_code': '91'},
    });

class _Repo extends MerchantRepository {
  _Repo() : super(ApiClient(FakeTokens('t')), 'KEY12345');
  final List<Map<String, dynamic>> sales = [];

  @override
  Future<Catalog> catalog() async => Catalog.fromJson({
        'currency': '₹',
        'tax_enabled': false,
        'discount_enabled': true,
        'categories': [
          {
            'id': 1,
            'name': 'Body Only',
            'items': [
              {'id': 11, 'name': 'HATCHBACKS', 'type': 'service', 'price': 300},
              {'id': 12, 'name': 'SUV', 'type': 'service', 'price': 550},
            ],
          },
          {
            'id': 2,
            'name': 'Wax',
            'items': [
              {'id': 21, 'name': 'Bullet', 'type': 'service', 'price': 250},
            ],
          },
        ],
        'sale_fields': [
          {'key': 'vehicle_number', 'label': 'Vehicle number', 'type': 'text', 'required': false, 'max': 20, 'uppercase': true},
        ],
      });
  @override
  Future<RewardPreview> preview(double amount) async => RewardPreview(amount: amount, points: (amount / 20).round(), currency: '₹', valuePerPoint: 1, pointsValue: amount / 20);
  @override
  Future<List<Map<String, dynamic>>> staff() async => const [];
  @override
  Future<List<CustomerStampCard>> customerStampCards(int customerId) async => const [];
  @override
  Future<RewardsMenu> rewardsMenu() async => const RewardsMenu(currency: '₹');
  @override
  Future<SaleFieldMemory> customerSaleFieldMemory(int customerId) async => SaleFieldMemory.none;
  @override
  Future<OrderPulse> orderPulse() async => OrderPulse.empty;
  @override
  Future<Paged<PosCustomer>> customers({int page = 1}) async => Paged(items: [_customer(9, 'Pranav')], page: 1, lastPage: 1, total: 1);
  @override
  Future<Map<String, dynamic>> dashboard() async => const {};
  @override
  Future<Map<String, dynamic>> settings() async => const {};
  @override
  Future<TransactionsPage> transactions({int page = 1, String? q, String? date, String? payment}) async =>
      const TransactionsPage(items: [], page: 1, lastPage: 1, total: 0, today: TodayStats(count: 4, sales: 1400, points: 69), currency: '₹');

  @override
  Future<SaleResult> recordSale({
    required int customerId,
    required double amount,
    required String idempotencyKey,
    int? staffId,
    List<BillLine> items = const [],
    double? subtotal,
    double? taxAmount,
    double? taxPercent,
    String? taxBreakdown,
    bool stampSelection = false,
    int? stampCardId,
    Map<String, String> extraFields = const {},
    String? paymentMethod,
    double? discountAmount,
  }) async {
    sales.add({'customer': customerId, 'amount': amount, 'items': [for (final l in items) '${l.qty}x${l.name}']});
    return SaleResult(purchaseId: 77, pointsEarned: (amount / 20).round(), duplicate: false, message: 'Sale recorded.', amount: amount);
  }
}

class _FixedSession extends SessionController {
  @override
  Future<AppSession?> build() async => AppSession.fromJson({
        'user': {'id': 1, 'name': 'Vishnu'},
        'role': 'merchant',
        'is_merchant': true,
        'is_customer': false,
        'merchant': {'business_id': 1, 'business_key': 'KEY12345', 'business_name': 'Cash-Wa', 'currency': '₹', 'value_per_point': 1, 'staff_role': 'owner', 'permissions': []},
      });
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<(ProviderContainer, _Repo)> _open(WidgetTester tester, Size size) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = _Repo();
  final container = ProviderContainer(overrides: [merchantRepositoryProvider.overrideWithValue(repo), sessionProvider.overrideWith(_FixedSession.new)]);
  _container = container;
  await container.read(sessionProvider.future);
  container.read(recentCustomersProvider.notifier).push(_customer(9, 'Pranav'));
  final router = container.read(routerProvider);
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: MaterialApp.router(theme: AppTheme.light(), routerConfig: router)));
  router.go('/merchant');
  await _settle(tester);
  return (container, repo);
}

ProviderContainer? _container;

/// Ends a test: the new-order check runs on a timer, so the providers are closed before the test is.
Future<void> _close(WidgetTester tester) async {
  expect(tester.takeException(), isNull);
  await tester.pumpWidget(const SizedBox());
  _container?.dispose();
  _container = null;
  await tester.pump(const Duration(seconds: 30));
}

void main() {
  testWidgets('a desktop window shows the top bar and the billing desk: a whole sale on one screen', (tester) async {
    final (_, repo) = await _open(tester, const Size(1440, 900));

    // Top bar instead of the bottom bar, with today's takings.
    expect(find.byType(FloatingNavBar), findsNothing);
    for (final tab in ['POS', 'Customers', 'Sales', 'Shop']) {
      expect(find.byKey(ValueKey('desk-tab-$tab')), findsOneWidget, reason: tab);
    }
    expect(find.descendant(of: find.byKey(const ValueKey('desk-today')), matching: find.text('₹1,400')), findsOneWidget);

    // Every category is on screen at once, and the bill panel is already there.
    expect(find.text('Body Only'), findsWidgets);
    expect(find.text('Bullet'), findsOneWidget);
    expect(find.text('Current bill'), findsOneWidget);
    expect(find.text('Add items to the bill'), findsOneWidget);

    await tester.tap(find.text('SUV').first);
    await _settle(tester);
    await tester.tap(find.text('Bullet').first);
    await _settle(tester);
    await tester.tap(find.text('Bullet').first);
    await _settle(tester);
    expect(find.descendant(of: find.byKey(const ValueKey('desk-total')), matching: find.text('₹1,050')), findsOneWidget);

    // The bill can be built before anyone is chosen; the button says what is missing.
    expect(find.text('Add the customer'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('desk-blocked')));
    await _settle(tester);
    await tester.tap(find.text('Pranav').last);
    await _settle(tester);

    // Vehicle, extras and discount are all on the same panel, no second step.
    expect(find.byKey(const ValueKey('sale-field-vehicle_number')), findsOneWidget);
    expect(find.byKey(const ValueKey('extra-row')), findsOneWidget);
    expect(find.byKey(const ValueKey('discount-row')), findsOneWidget);

    await tester.tap(find.text('Confirm & add points'));
    await _settle(tester);
    expect(repo.sales.single, {'customer': 9, 'amount': 1050.0, 'items': ['1xSUV', '2xBullet']});
    expect(find.text('Sale recorded'), findsWidgets);

    // The next bill starts clean, still on the desk.
    await tester.tap(find.text('New sale'));
    await _settle(tester);
    expect(find.text('Current bill'), findsOneWidget);
    expect(find.text('Add items to the bill'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('bills on hold are tiles on the desk, and the bill survives a visit to another tab', (tester) async {
    final (container, _) = await _open(tester, const Size(1440, 900));

    await tester.tap(find.text('HATCHBACKS').first);
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('hold-bill')));
    await _settle(tester);
    expect(find.text('1 BILL ON HOLD'), findsOneWidget);
    final held = container.read(heldSalesProvider).single;
    expect(held.subtotal, 300);

    // Start another bill, look something up in Customers, come back: nothing is lost.
    await tester.tap(find.text('SUV').first);
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('desk-tab-Customers')));
    await _settle(tester);
    expect(find.text('Name, mobile or vehicle number'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('desk-tab-POS')));
    await _settle(tester);
    expect(find.descendant(of: find.byKey(const ValueKey('desk-total')), matching: find.text('₹550')), findsOneWidget);

    // One click on the tile swaps the held bill in; the one in progress takes its place.
    await tester.tap(find.byKey(ValueKey('held-${held.id}')));
    await _settle(tester);
    expect(find.descendant(of: find.byKey(const ValueKey('desk-total')), matching: find.text('₹300')), findsOneWidget);
    expect(container.read(heldSalesProvider).single.lines.single.name, 'SUV');

    // F4 holds the bill from the keyboard.
    await tester.sendKeyEvent(LogicalKeyboardKey.f4);
    await _settle(tester);
    expect(container.read(heldSalesProvider), hasLength(2));
    expect(find.text('Add items to the bill'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('phones and tablets keep the mobile screens', (tester) async {
    await _open(tester, const Size(820, 1180)); // a tablet in portrait
    expect(find.byType(FloatingNavBar), findsOneWidget);
    expect(find.byKey(const ValueKey('desk-tab-POS')), findsNothing);
    expect(find.text('Current bill'), findsNothing);
    expect(find.text('New sale'), findsOneWidget);
    expect(kDesktopBreakpoint, greaterThan(820));
    await _close(tester);
  });
}
