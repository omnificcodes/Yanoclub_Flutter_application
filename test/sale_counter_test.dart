import 'dart:convert';

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yanoclub_flutter/core/network/api_client.dart';
import 'package:yanoclub_flutter/core/theme/app_theme.dart';
import 'package:yanoclub_flutter/features/auth/session_controller.dart';
import 'package:yanoclub_flutter/features/merchant/customers_screens.dart';
import 'package:yanoclub_flutter/features/merchant/held_sales.dart';
import 'package:yanoclub_flutter/features/merchant/merchant_providers.dart';
import 'package:yanoclub_flutter/features/merchant/sale_screen.dart';
import 'package:yanoclub_flutter/shared/models/loyalty.dart';
import 'package:yanoclub_flutter/shared/models/session.dart';
import 'package:yanoclub_flutter/shared/repositories/merchant_repository.dart';

import 'api_client_test.dart' show FakeAdapter, FakeTokens;

/// At the counter: a bill put on hold and picked up later, a discount on the bill,
/// and the vehicle numbers a customer used before.

Map<String, dynamic> _catalogJson({bool discount = true, bool vehicle = true, bool vehicleName = false}) => {
      'currency': '₹',
      'tax_enabled': false,
      'categories': [
        {
          'id': 1,
          'name': 'Body Only',
          'items': [
            {'id': 11, 'name': 'HATCHBACKS', 'type': 'service', 'price': 300},
            {'id': 12, 'name': 'SUV', 'type': 'service', 'price': 550},
          ],
        },
      ],
      if (vehicle)
        'sale_fields': [
          {'key': 'vehicle_number', 'label': 'Vehicle number', 'type': 'text', 'required': false, 'max': 20, 'uppercase': true},
          if (vehicleName) {'key': 'vehicle_name', 'label': 'Vehicle name', 'type': 'text', 'required': false, 'max': 40, 'placeholder': 'Swift, Innova, Activa'},
        ],
      if (discount) 'discount_enabled': true,
    };

class _Repo extends MerchantRepository {
  _Repo({this.discount = true, this.vehicles = const ['KL 07 AB 1234', 'KL 11 Z 9'], this.sets = const [], this.vehicleName = false}) : super(ApiClient(FakeTokens('t')), 'KEY12345');
  final List<SaleFieldSet> sets;
  final bool vehicleName;
  final List<String> searches = [];
  final bool discount;
  final List<String> vehicles;
  final List<Map<String, dynamic>> sales = [];
  final List<double> previews = [];

  @override
  Future<Catalog> catalog() async => Catalog.fromJson(_catalogJson(discount: discount, vehicleName: vehicleName));
  @override
  Future<RewardPreview> preview(double amount) async {
    previews.add(amount);
    return RewardPreview(amount: amount, points: (amount / 20).round(), currency: '₹', valuePerPoint: 1, pointsValue: amount / 20);
  }

  @override
  Future<List<Map<String, dynamic>>> staff() async => const [];
  @override
  Future<List<CustomerStampCard>> customerStampCards(int customerId) async => const [];
  @override
  Future<RewardsMenu> rewardsMenu() async => const RewardsMenu(currency: '₹');
  @override
  Future<SaleFieldMemory> customerSaleFieldMemory(int customerId) async => SaleFieldMemory(values: vehicles.isEmpty ? const {} : {'vehicle_number': vehicles}, sets: sets);
  @override
  Future<List<CustomerMatch>> searchCustomers(String q, {CancelToken? cancelToken}) async {
    searches.add(q);
    return q.toLowerCase().contains('kl07') || q.toLowerCase().contains('swift')
        ? [CustomerMatch(customer: _customer(9, 'Pranav'), sets: const [{'vehicle_number': 'KL 07 AB 1234', 'vehicle_name': 'Swift'}, {'vehicle_number': 'KL 11 Z 9'}])]
        : const [];
  }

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
    sales.add({'customer': customerId, 'amount': amount, 'discount': discountAmount, 'subtotal': subtotal, 'extra': extraFields, 'items': items.map((l) => l.name).toList(), 'prices': items.map((l) => l.total).toList()});
    return SaleResult(purchaseId: 77, pointsEarned: (amount / 20).round(), duplicate: false, message: 'Sale recorded.', amount: amount);
  }
}

class _FixedSession extends SessionController {
  @override
  Future<AppSession?> build() async => AppSession.fromJson({
        'user': {'id': 1, 'name': 'T'},
        'role': 'merchant',
        'is_merchant': true,
        'is_customer': false,
        'merchant': {'business_id': 1, 'business_key': 'KEY12345', 'business_name': 'Cash-Wa', 'currency': '₹', 'value_per_point': 1, 'staff_role': 'owner', 'permissions': []},
      });
}

void _phone(WidgetTester tester, {Size size = const Size(420, 1900)}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

PosCustomer _customer(int id, String name) => PosCustomer.fromJson({
      'id': id,
      'name': name,
      'total_rewards': 10,
      'claimed_rewards': 0,
      'user': {'phone': '9876505313'},
    });

Future<ProviderContainer> _open(WidgetTester tester, _Repo repo, {int? customerId = 9}) async {
  final container = ProviderContainer(overrides: [merchantRepositoryProvider.overrideWithValue(repo), sessionProvider.overrideWith(_FixedSession.new)]);
  addTearDown(container.dispose);
  await container.read(sessionProvider.future);
  container.read(recentCustomersProvider.notifier).push(_customer(9, 'Pranav'));
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: MaterialApp(theme: AppTheme.light(), home: NewSaleScreen(customerId: customerId))));
  await tester.pumpAndSettle();
  return container;
}

Future<void> _close(WidgetTester tester) async {
  expect(tester.takeException(), isNull);
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 5));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('models', () {
    test('the catalogue says whether a discount can be stored; a sale carries the discount it was given', () {
      expect(Catalog.fromJson(_catalogJson()).discountEnabled, isTrue);
      expect(Catalog.fromJson(_catalogJson(discount: false)).discountEnabled, isFalse);

      final tx = MerchantTransaction.fromJson({'id': 1, 'purchased_amount': 500, 'discount_amount': 50, 'rewards_processed': true});
      expect([tx.amount, tx.discount, tx.hasDiscount], [500, 50, true]);
      expect(MerchantTransaction.fromJson({'id': 2, 'purchased_amount': 500, 'rewards_processed': true}).hasDiscount, isFalse);
    });

    test('recordSale sends the discount only when one is given', () async {
      final adapter = FakeAdapter({'/store-purchase': (200, {'status': 'success', 'data': {'id': 5, 'points_earned': 25}})});
      final repo = MerchantRepository(ApiClient(FakeTokens('t'))..dio.httpClientAdapter = adapter, 'KEY12345');
      await repo.recordSale(customerId: 9, amount: 500, idempotencyKey: 'k1', discountAmount: 50);
      await repo.recordSale(customerId: 9, amount: 500, idempotencyKey: 'k2');
      await repo.recordSale(customerId: 9, amount: 500, idempotencyKey: 'k3', discountAmount: 0);
      expect([(adapter.requests[0].data as Map)['discount_amount'], (adapter.requests[0].data as Map)['purchased_amount']], [50, 500]);
      expect((adapter.requests[1].data as Map).containsKey('discount_amount'), isFalse);
      expect((adapter.requests[2].data as Map).containsKey('discount_amount'), isFalse);
    });

    test("a customer's earlier vehicle numbers parse; an older server gives none", () async {
      final adapter = FakeAdapter({
        '/mobile/merchant/customers/9/sale-fields': (200, {'status': true, 'data': {'vehicle_number': ['KL 07 AB 1234', '', null, 'KL 11 Z 9'], 'junk': 'x'}}),
        '/mobile/merchant/customers/8/sale-fields': (200, {'status': true, 'data': []}),
      });
      final repo = MerchantRepository(ApiClient(FakeTokens('t'))..dio.httpClientAdapter = adapter, 'KEY12345');
      expect(await repo.customerSaleFieldValues(9), {'vehicle_number': ['KL 07 AB 1234', 'KL 11 Z 9']});
      expect(await repo.customerSaleFieldValues(8), isEmpty);
    });

    test('a held bill survives being saved and read back', () {
      final held = HeldSale(
        id: 'h1',
        heldAt: DateTime.utc(2026, 11, 12, 10),
        itemsMode: true,
        lines: const [BillLine(itemId: 11, name: 'HATCHBACKS', price: 300, qty: 2)],
        customer: _customer(9, 'Pranav'),
        saleFields: const {'vehicle_number': 'KL 07 AB 1234'},
        discount: 50,
        payment: 'upi',
        staffId: 4,
        idempotencyKey: 'key-1',
      );
      final back = HeldSale.fromJson(jsonDecode(jsonEncode(held.toJson())) as Map<String, dynamic>);
      expect([back.id, back.itemsMode, back.subtotal, back.itemCount, back.discount, back.payment, back.staffId, back.idempotencyKey], ['h1', true, 600, 2, 50, 'upi', 4, 'key-1']);
      expect([back.customer?.id, back.customer?.name, back.customer?.phone, back.customer?.points], [9, 'Pranav', '9876505313', 10]);
      expect([back.saleFields, back.title, back.subtitle], [{'vehicle_number': 'KL 07 AB 1234'}, 'Pranav', 'KL 07 AB 1234 · 2× HATCHBACKS']);

      // Without a customer the vehicle names the bill; a typed amount has no lines.
      final walkIn = HeldSale.fromJson({'id': 'h2', 'held_at': 'junk', 'items_mode': false, 'amount_text': '450', 'sale_fields': {'vehicle_number': 'KL 01 X 1'}});
      expect([walkIn.title, walkIn.subtotal, walkIn.customer, walkIn.lines], ['KL 01 X 1', 450, null, isEmpty]);
      expect(HeldSale.fromJson({'id': 'h3', 'items_mode': false, 'amount_text': '100'}).title, 'No customer yet');
    });
  });

  group('discount', () {
    testWidgets('550 bill, customer pays 500: the sale is 500, the 50 is sent as discount and shown on the receipt', (tester) async {
      _phone(tester);
      final repo = _Repo();
      await _open(tester, repo);

      await tester.tap(find.text('SUV').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review sale'));
      await tester.pumpAndSettle();

      expect(find.text('Give a discount'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('discount-row')));
      await tester.pumpAndSettle();

      // Typing what the customer pays works out the discount.
      await tester.enterText(find.byKey(const ValueKey('discount-pays')), '500');
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byKey(const ValueKey('discount-amount'))).controller!.text, '50');
      await tester.tap(find.text('Give ₹50 discount'));
      await tester.pumpAndSettle();

      expect(find.text('Discount of ₹50 given'), findsOneWidget);
      expect(find.text('To pay'), findsOneWidget);
      expect(find.text('− ₹50'), findsOneWidget);
      expect(repo.previews.last, 500, reason: 'points are previewed on what is paid');

      await tester.tap(find.text('Confirm & add points'));
      await tester.pumpAndSettle();
      expect([repo.sales.single['amount'], repo.sales.single['discount'], repo.sales.single['subtotal']], [500, 50, 550]);
      expect(find.descendant(of: find.widgetWithText(Row, 'Paid'), matching: find.text('₹500')), findsOneWidget);
      expect(find.descendant(of: find.widgetWithText(Row, 'Discount'), matching: find.text('− ₹50')), findsWidgets);

      // The next sale starts without it.
      await tester.tap(find.text('New sale'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('SUV').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next: customer'));
      await tester.pumpAndSettle();
      await _close(tester);
    });

    testWidgets('a discount can never swallow the whole bill, and can be removed', (tester) async {
      _phone(tester);
      final repo = _Repo();
      await _open(tester, repo);
      await tester.tap(find.text('HATCHBACKS').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review sale'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('discount-row')));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const ValueKey('discount-amount')), '300');
      await tester.pumpAndSettle();
      expect(find.text('Max 299'), findsOneWidget);

      await tester.enterText(find.byKey(const ValueKey('discount-amount')), '25.50');
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byKey(const ValueKey('discount-pays'))).controller!.text, '274.50');
      await tester.tap(find.textContaining('Give ₹25.50'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Discount of ₹25.50'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('discount-row')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('discount-remove')));
      await tester.pumpAndSettle();
      expect(find.text('Give a discount'), findsOneWidget);
      expect(find.text('To pay'), findsNothing);

      await tester.tap(find.text('Confirm & add points'));
      await tester.pumpAndSettle();
      expect([repo.sales.single['amount'], repo.sales.single['discount']], [300, null]);
      await _close(tester);
    });

    testWidgets('an older server that cannot store a discount is offered none', (tester) async {
      _phone(tester);
      final repo = _Repo(discount: false);
      await _open(tester, repo);
      await tester.tap(find.text('SUV').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review sale'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('discount-row')), findsNothing);
      await _close(tester);
    });
  });

  group('vehicle numbers used before', () {
    testWidgets("the customer's vehicles are one tap away, and typing a new one still works", (tester) async {
      _phone(tester);
      final repo = _Repo();
      await _open(tester, repo);
      await tester.tap(find.text('HATCHBACKS').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review sale'));
      await tester.pumpAndSettle();

      expect(find.text('Used before'), findsOneWidget);
      expect(find.text('KL 07 AB 1234'), findsOneWidget);
      await tester.tap(find.text('KL 11 Z 9'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byKey(const ValueKey('sale-field-vehicle_number'))).controller!.text, 'KL 11 Z 9');

      await tester.tap(find.text('Confirm & add points'));
      await tester.pumpAndSettle();
      expect(repo.sales.single['extra'], {'vehicle_number': 'KL 11 Z 9'});
      await _close(tester);
    });

    testWidgets('a customer with no earlier vehicle sees just the field', (tester) async {
      _phone(tester);
      await _open(tester, _Repo(vehicles: const []));
      await tester.tap(find.text('HATCHBACKS').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review sale'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('sale-field-vehicle_number')), findsOneWidget);
      expect(find.text('Used before'), findsNothing);
      await _close(tester);
    });
  });

  group("vehicle name and the customer's vehicles", () {
    test('vehicles parse as number and name together; an older server sends none', () {
      final m = SaleFieldMemory.fromJson({
        'data': {'vehicle_number': ['KL 07 AB 1234'], 'vehicle_name': ['Swift']},
        'sets': [
          {'set': 'vehicle', 'values': {'vehicle_number': 'KL 07 AB 1234', 'vehicle_name': 'Swift'}},
          {'set': 'vehicle', 'values': {'vehicle_number': 'KL 11 Z 9', 'vehicle_name': ''}},
          {'set': 'vehicle', 'values': {}},
          'junk',
        ],
      });
      expect(m.sets, [{'vehicle_number': 'KL 07 AB 1234', 'vehicle_name': 'Swift'}, {'vehicle_number': 'KL 11 Z 9'}]);
      expect([saleFieldSetLabel(m.sets[0]), saleFieldSetLabel(m.sets[1])], ['KL 07 AB 1234 · Swift', 'KL 11 Z 9']);
      expect(SaleFieldMemory.fromJson({'data': []}).sets, isEmpty);

      final hit = CustomerMatch.fromJson({'id': 9, 'name': 'Pranav', 'total_rewards': 10, 'user': {'phone': '9876505313', 'country_code': '91'}, 'sets': [{'set': 'vehicle', 'values': {'vehicle_number': 'KL 07 AB 1234'}}]});
      expect([hit.customer.id, hit.customer.phone, hit.sets.single['vehicle_number']], [9, '9876505313', 'KL 07 AB 1234']);
    });

    testWidgets('one tap on a vehicle fills its number and name; picking one without a name clears the name', (tester) async {
      _phone(tester);
      final repo = _Repo(vehicleName: true, sets: const [{'vehicle_number': 'KL 07 AB 1234', 'vehicle_name': 'Swift'}, {'vehicle_number': 'KL 11 Z 9'}]);
      await _open(tester, repo);
      await tester.tap(find.text('HATCHBACKS').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review sale'));
      await tester.pumpAndSettle();

      String text(String key) => tester.widget<TextField>(find.byKey(ValueKey('sale-field-$key'))).controller!.text;
      expect(find.byKey(const ValueKey('sale-field-vehicle_name')), findsOneWidget);
      expect(find.text('Used before'), findsOneWidget, reason: 'one row of vehicles, not one per field');

      await tester.tap(find.byKey(const ValueKey('sale-field-set-KL 07 AB 1234')));
      await tester.pumpAndSettle();
      expect([text('vehicle_number'), text('vehicle_name')], ['KL 07 AB 1234', 'Swift']);

      await tester.tap(find.byKey(const ValueKey('sale-field-set-KL 11 Z 9')));
      await tester.pumpAndSettle();
      expect([text('vehicle_number'), text('vehicle_name')], ['KL 11 Z 9', '']);

      // A new vehicle is simply typed, with its name.
      await tester.enterText(find.byKey(const ValueKey('sale-field-vehicle_number')), 'KL 55 X 77');
      await tester.enterText(find.byKey(const ValueKey('sale-field-vehicle_name')), 'Innova');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm & add points'));
      await tester.pumpAndSettle();
      expect(repo.sales.single['extra'], {'vehicle_number': 'KL 55 X 77', 'vehicle_name': 'Innova'});
      await _close(tester);
    });

    testWidgets('Customers: typing a vehicle number finds the customer and shows which vehicle matched', (tester) async {
      _phone(tester, size: const Size(360, 700));
      final repo = _Repo();
      final container = ProviderContainer(overrides: [merchantRepositoryProvider.overrideWithValue(repo), sessionProvider.overrideWith(_FixedSession.new)]);
      addTearDown(container.dispose);
      await container.read(sessionProvider.future);
      await container.read(merchantCatalogProvider.future);
      await tester.pumpWidget(UncontrolledProviderScope(container: container, child: MaterialApp(theme: AppTheme.light(), home: const MerchantCustomersScreen())));
      await tester.pumpAndSettle();
      expect(find.text('Name, mobile or vehicle number'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'kl07');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(repo.searches, ['kl07']);
      expect(find.text('Pranav'), findsOneWidget);
      expect(find.text('KL 07 AB 1234 · Swift  +1'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'mh99');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.text('No customer with that name, number or vehicle.'), findsOneWidget);
      await _close(tester);
    });

    testWidgets('Find customer: the cashier can pick the customer by their vehicle', (tester) async {
      _phone(tester, size: const Size(400, 900));
      final repo = _Repo();
      final container = ProviderContainer(overrides: [merchantRepositoryProvider.overrideWithValue(repo), sessionProvider.overrideWith(_FixedSession.new)]);
      addTearDown(container.dispose);
      await container.read(sessionProvider.future);
      await container.read(merchantCatalogProvider.future);
      PosCustomer? picked;
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(builder: (context) => Scaffold(body: Center(child: TextButton(onPressed: () async => picked = await showModalBottomSheet<PosCustomer>(context: context, isScrollControlled: true, builder: (_) => const Padding(padding: EdgeInsets.all(16), child: CustomerLookupSheet())), child: const Text('open'))))),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const ValueKey('lookup-vehicle')), 'SWIFT');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.textContaining('KL 07 AB 1234 · Swift'), findsOneWidget);
      await tester.tap(find.text('Pranav'));
      await tester.pumpAndSettle();
      expect(picked?.id, 9);
      await _close(tester);
    });
  });

  group('extra charges', () {
    Future<void> addExtra(WidgetTester tester, String title, String charge) async {
      await tester.tap(find.byKey(const ValueKey('extra-row')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('extra-title')), title);
      await tester.enterText(find.byKey(const ValueKey('extra-charge')), charge);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('to the bill'));
      await tester.pumpAndSettle();
    }

    testWidgets('several extras are added to the bill, can be changed or removed, and are sent as their own lines', (tester) async {
      _phone(tester);
      final repo = _Repo();
      await _open(tester, repo);
      await tester.tap(find.text('HATCHBACKS').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review sale'));
      await tester.pumpAndSettle();

      expect(find.text('Add an extra charge'), findsOneWidget);
      // Nothing can be added without both a title and a charge.
      await tester.tap(find.byKey(const ValueKey('extra-row')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('extra-title')), 'Engine wash');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add to the bill'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('extra-title')), findsOneWidget, reason: 'still open: no charge yet');
      await tester.enterText(find.byKey(const ValueKey('extra-charge')), '150');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add ₹150 to the bill'));
      await tester.pumpAndSettle();

      await addExtra(tester, 'Polish', '80.50');
      await addExtra(tester, 'Pickup', '40');
      expect(find.text('Add another extra'), findsOneWidget);
      expect(find.text('₹570.50'), findsOneWidget, reason: '300 + 150 + 80.50 + 40');
      expect(repo.previews.last, 570.5, reason: 'extras earn points like the rest of the bill');

      // Change one, remove another.
      await tester.tap(find.byKey(const ValueKey('extra-line-1')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('extra-charge')), '100');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('extra-line-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('extra-remove')));
      await tester.pumpAndSettle();
      expect(find.text('Pickup'), findsNothing);
      expect(find.text('₹550'), findsOneWidget);

      await tester.tap(find.text('Confirm & add points'));
      await tester.pumpAndSettle();
      final sale = repo.sales.single;
      expect([sale['amount'], sale['subtotal'], sale['items'], sale['prices']], [550.0, 550.0, ['HATCHBACKS', 'Engine wash', 'Polish'], [300.0, 150.0, 100.0]]);
      // The receipt after the sale lists them too.
      expect(find.text('Engine wash'), findsOneWidget);
      expect(find.byKey(const ValueKey('extra-row')), findsNothing);

      // The next sale starts without them.
      await tester.tap(find.text('New sale'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('HATCHBACKS').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next: customer'));
      await tester.pumpAndSettle();
      await _close(tester);
    });

    testWidgets('a typed amount with an extra becomes two lines that add up; a discount still comes off the whole bill', (tester) async {
      _phone(tester);
      final repo = _Repo();
      await _open(tester, repo);
      await tester.tap(find.text('Enter amount'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '500');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review sale'));
      await tester.pumpAndSettle();
      await addExtra(tester, 'Air freshener', '50');
      expect(find.text('Bill amount'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('discount-row')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('discount-pays')), '500');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Give ₹50 discount'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm & add points'));
      await tester.pumpAndSettle();
      final sale = repo.sales.single;
      expect([sale['amount'], sale['discount'], sale['subtotal'], sale['items'], sale['prices']], [500.0, 50.0, 550.0, ['Bill amount', 'Air freshener'], [500.0, 50.0]]);
      await _close(tester);
    });

    testWidgets('a bill put on hold keeps its extras', (tester) async {
      _phone(tester);
      final repo = _Repo();
      final container = await _open(tester, repo);
      await tester.tap(find.text('SUV').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review sale'));
      await tester.pumpAndSettle();
      await addExtra(tester, 'Engine wash', '150');
      await tester.tap(find.byKey(const ValueKey('hold-bill')));
      await tester.pumpAndSettle();

      final held = container.read(heldSalesProvider).single;
      expect([held.extras.single.name, held.subtotal], ['Engine wash', 700]);
      expect(HeldSale.fromJson(jsonDecode(jsonEncode(held.toJson())) as Map<String, dynamic>).extras.single.price, 150);

      await tester.tap(find.byKey(const ValueKey('held-bills')));
      await tester.pumpAndSettle();
      expect(find.text('₹700'), findsWidgets);
      await tester.tap(find.byKey(ValueKey('held-${held.id}')));
      await tester.pumpAndSettle();
      expect(find.text('1 extra'), findsOneWidget, reason: 'the bill screen says the total includes an extra');
      await tester.tap(find.text('Review sale'));
      await tester.pumpAndSettle();
      expect(find.text('Engine wash'), findsOneWidget);
      await tester.tap(find.text('Confirm & add points'));
      await tester.pumpAndSettle();
      expect([repo.sales.single['amount'], repo.sales.single['items']], [700.0, ['SUV', 'Engine wash']]);
      await _close(tester);
    });
  });

  group('bills on hold', () {
    testWidgets('hold a bill, serve the next customer, then pick the first one back up exactly as it was', (tester) async {
      _phone(tester);
      final repo = _Repo();
      final container = await _open(tester, repo);

      // First customer: SUV, vehicle picked, 50 off. Then they step away.
      expect(find.byKey(const ValueKey('hold-bill')), findsNothing, reason: 'nothing to hold yet');
      await tester.tap(find.text('SUV').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review sale'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('KL 07 AB 1234'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('discount-row')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('discount-amount')), '50');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Give ₹50 discount'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('hold-bill')));
      await tester.pumpAndSettle();

      // A clean bill for the next customer; nothing was recorded.
      expect(find.text('New sale'), findsOneWidget);
      expect(find.text('1 bill on hold'), findsOneWidget);
      expect(repo.sales, isEmpty);
      expect(container.read(heldSalesProvider).single.customer?.name, 'Pranav');
      expect(jsonDecode((await SharedPreferences.getInstance()).getString('held_sales_KEY12345')!) as List, hasLength(1), reason: 'saved on the phone');

      // Second customer starts a bill, then the first one returns.
      await tester.tap(find.text('HATCHBACKS').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('held-bills')));
      await tester.pumpAndSettle();
      expect(find.text('Bills on hold'), findsOneWidget);
      expect(find.text('Pranav'), findsOneWidget);
      expect(find.text('₹500'), findsWidgets);
      await tester.tap(find.text('Pranav'));
      await tester.pumpAndSettle();

      // The first bill is back; the second one took its place on hold.
      expect(find.text('1 bill on hold'), findsOneWidget);
      expect([container.read(heldSalesProvider).single.customer, container.read(heldSalesProvider).single.lines.single.name], [null, 'HATCHBACKS']);
      await tester.tap(find.text('Review sale'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byKey(const ValueKey('sale-field-vehicle_number'))).controller!.text, 'KL 07 AB 1234');
      expect(find.text('Discount of ₹50 given'), findsOneWidget);
      await tester.tap(find.text('Confirm & add points'));
      await tester.pumpAndSettle();

      expect(repo.sales.single, {'customer': 9, 'amount': 500.0, 'discount': 50.0, 'subtotal': 550.0, 'extra': {'vehicle_number': 'KL 07 AB 1234'}, 'items': ['SUV'], 'prices': [550.0]});
      expect(container.read(heldSalesProvider), hasLength(1), reason: 'the other bill is still waiting');
      await _close(tester);
    });

    testWidgets('held bills are still there after the app is closed, and one can be removed', (tester) async {
      _phone(tester);
      final saved = HeldSale(id: 'h1', heldAt: DateTime.now().subtract(const Duration(minutes: 12)), itemsMode: false, amountText: '450', customer: _customer(9, 'Pranav'));
      SharedPreferences.setMockInitialValues({'held_sales_KEY12345': jsonEncode([saved.toJson()]), 'held_sales_OTHERSHOP': jsonEncode([saved.toJson(), saved.toJson()])});
      final repo = _Repo();
      final container = await _open(tester, repo, customerId: null);

      expect(find.text('1 bill on hold'), findsOneWidget, reason: "only this shop's bills");
      await tester.tap(find.byKey(const ValueKey('held-bills')));
      await tester.pumpAndSettle();
      expect(find.text('Held 12 min ago'), findsOneWidget);
      expect(find.text('₹450'), findsOneWidget);

      await tester.tap(find.byTooltip('Remove this bill'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep'));
      await tester.pumpAndSettle();
      expect(container.read(heldSalesProvider), hasLength(1));
      await tester.tap(find.byTooltip('Remove this bill'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(container.read(heldSalesProvider), isEmpty);
      expect(find.text('No bills on hold.'), findsOneWidget);
      expect(jsonDecode((await SharedPreferences.getInstance()).getString('held_sales_KEY12345')!) as List, isEmpty);
      await _close(tester);
    });

    testWidgets('a typed amount can be held and resumed too', (tester) async {
      _phone(tester);
      final repo = _Repo();
      final container = await _open(tester, repo);
      await tester.tap(find.text('Enter amount'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '820');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('hold-bill')));
      await tester.pumpAndSettle();
      expect(container.read(heldSalesProvider).single.subtotal, 820);

      await tester.tap(find.byKey(const ValueKey('held-bills')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('held-${container.read(heldSalesProvider).single.id}')));
      await tester.pumpAndSettle();
      expect(container.read(heldSalesProvider), isEmpty);
      expect(tester.widget<TextField>(find.byType(TextField).first).controller!.text, '820');
      expect(find.text('₹820'), findsWidgets);
      await _close(tester);
    });
  });
}
