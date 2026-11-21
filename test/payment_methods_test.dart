import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yanoclub_flutter/core/network/api_client.dart';
import 'package:yanoclub_flutter/core/network/api_exception.dart';
import 'package:yanoclub_flutter/core/theme/app_theme.dart';
import 'package:yanoclub_flutter/features/auth/session_controller.dart';
import 'package:yanoclub_flutter/features/merchant/merchant_providers.dart';
import 'package:yanoclub_flutter/features/merchant/payment_methods.dart';
import 'package:yanoclub_flutter/features/merchant/sale_screen.dart';
import 'package:yanoclub_flutter/features/merchant/transactions_screen.dart';
import 'package:yanoclub_flutter/shared/models/loyalty.dart';
import 'package:yanoclub_flutter/shared/models/session.dart';
import 'package:yanoclub_flutter/shared/repositories/merchant_repository.dart';

import 'api_client_test.dart' show FakeAdapter, FakeTokens;

/// How a sale was paid (Cash / UPI / Card / Payment pending): the choice on New sale,
/// and the Sales list's filters, pending total and "mark as paid".

const _methods = [
  {'key': 'cash', 'label': 'Cash', 'short': 'Cash', 'pending': false, 'tone': 'green'},
  {'key': 'upi', 'label': 'UPI / GPay', 'short': 'UPI', 'pending': false, 'tone': 'blue'},
  {'key': 'card', 'label': 'Card', 'short': 'Card', 'pending': false, 'tone': 'purple'},
  {'key': 'pending', 'label': 'Payment pending', 'short': 'Pending', 'pending': true, 'tone': 'amber'},
];

Map<String, dynamic> _catalogJson({bool payments = true}) => {
      'currency': '₹',
      'tax_enabled': false,
      'categories': [
        {
          'id': 1,
          'name': 'Body Only',
          'items': [
            {'id': 11, 'name': 'HATCHBACKS', 'type': 'service', 'price': 300},
          ],
        },
      ],
      if (payments) 'payment_methods': _methods,
      if (payments) 'default_payment_method': 'cash',
    };

Map<String, dynamic> _sale(int id, {String? payment, double amount = 300, String name = 'Anagha'}) => {
      'id': id,
      'purchased_amount': amount,
      'points_earned': 15,
      'rewards_processed': true,
      'customer': {'id': 9, 'name': name, 'phone': '••••3210'},
      'created_at': '2026-11-09T10:00:00.000000Z',
      'payment_method': payment,
      'payment': payment == null ? null : _methods.firstWhere((m) => m['key'] == payment),
    };

TransactionsPage _page(List<Map<String, dynamic>> rows, {bool payments = true, int pendingCount = 1, double pendingAmount = 650}) {
  final totals = [
    for (final m in _methods) {...m, 'count': m['key'] == 'pending' ? pendingCount : (m['key'] == 'upi' ? 2 : 0), 'amount': m['key'] == 'pending' ? pendingAmount : (m['key'] == 'upi' ? 950 : 0)},
  ];
  return TransactionsPage(
    items: rows.map(MerchantTransaction.fromJson).toList(),
    page: 1,
    lastPage: 1,
    total: rows.length,
    today: const TodayStats(count: 3, sales: 1250, points: 60),
    allTime: const TodayStats(count: 9, sales: 4200, points: 210),
    currency: '₹',
    paymentMethods: payments ? PaymentOption.listFrom(_methods) : const [],
    paymentsAllTime: payments ? PaymentTotal.listFrom(totals) : const [],
    paymentsToday: payments ? PaymentTotal.listFrom(totals) : const [],
    pending: payments ? PendingPayments(count: pendingCount, amount: pendingAmount) : PendingPayments.none,
  );
}

class _Repo extends MerchantRepository {
  _Repo({this.payments = true}) : super(ApiClient(FakeTokens('t')), 'KEY12345');
  final bool payments;
  final List<String> calls = [];
  String? soldWith = 'unset';
  ApiException? failSettle;
  bool settled = false;

  @override
  Future<Catalog> catalog() async => Catalog.fromJson(_catalogJson(payments: payments));
  @override
  Future<RewardPreview> preview(double amount) async => RewardPreview(amount: amount, points: 15, currency: '₹', valuePerPoint: 1, pointsValue: 15);
  @override
  Future<List<Map<String, dynamic>>> staff() async => const [];
  @override
  Future<List<CustomerStampCard>> customerStampCards(int customerId) async => const [];
  @override
  Future<RewardsMenu> rewardsMenu() async => const RewardsMenu(currency: '₹');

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
    soldWith = paymentMethod;
    calls.add('sale:$amount:${paymentMethod ?? '-'}');
    return SaleResult(purchaseId: 77, pointsEarned: 15, duplicate: false, message: 'Sale recorded.', amount: amount);
  }

  @override
  Future<TransactionsPage> transactions({int page = 1, String? q, String? date, String? payment}) async {
    calls.add('list:${payment ?? 'all'}');
    if (!payments) return _page([_sale(1), _sale(2)], payments: false);
    final rows = [_sale(1, payment: settled ? 'upi' : 'pending', amount: 650), _sale(2, payment: 'upi'), _sale(3)];
    final shown = payment == null ? rows : rows.where((r) => r['payment_method'] == payment).toList();
    return _page(shown, pendingCount: settled ? 0 : 1, pendingAmount: settled ? 0 : 650);
  }

  @override
  Future<({MerchantTransaction sale, String message})> setSalePayment(int saleId, String paymentMethod, {bool guest = false}) async {
    calls.add('settle:$saleId:$paymentMethod');
    if (failSettle != null) throw failSettle!;
    settled = true;
    return (sale: MerchantTransaction.fromJson(_sale(saleId, payment: paymentMethod, amount: 650)), message: 'Payment received (UPI).');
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

void _phone(WidgetTester tester, {Size size = const Size(420, 1500)}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Widget _scope(_Repo repo, Widget home) => ProviderScope(
      key: UniqueKey(),
      overrides: [
        merchantRepositoryProvider.overrideWithValue(repo),
        sessionProvider.overrideWith(_FixedSession.new),
      ],
      child: MaterialApp(theme: AppTheme.light(), home: home),
    );

void main() {
  group('models', () {
    test('the catalogue carries the payment choices and the default; an older server carries none', () {
      final c = Catalog.fromJson(_catalogJson());
      expect(c.paymentMethods.map((o) => o.key), ['cash', 'upi', 'card', 'pending']);
      expect([c.initialPayment, c.paymentMethods[1].label, c.paymentMethods[1].short, c.paymentMethods[3].pending], ['cash', 'UPI / GPay', 'UPI', true]);

      final old = Catalog.fromJson(_catalogJson(payments: false));
      expect([old.paymentMethods, old.initialPayment], [isEmpty, null]);

      // A default the list does not contain falls back to the first choice.
      expect(Catalog.fromJson({..._catalogJson(), 'default_payment_method': 'cheque'}).initialPayment, 'cash');
    });

    test('a sale knows how it was paid; totals and pending parse and tolerate junk', () {
      final pending = MerchantTransaction.fromJson(_sale(1, payment: 'pending'));
      expect([pending.payment?.key, pending.paymentPending, pending.payment?.tone], ['pending', true, 'amber']);
      final old = MerchantTransaction.fromJson(_sale(2));
      expect([old.payment, old.paymentPending], [null, false]);

      final totals = PaymentTotal.listFrom([
        {'key': 'upi', 'label': 'UPI / GPay', 'short': 'UPI', 'count': 2, 'amount': 950},
        {'label': 'no key'},
        'junk',
      ]);
      expect([totals.length, totals.single.option.short, totals.single.count, totals.single.amount], [1, 'UPI', 2, 950]);
      expect([PendingPayments.fromJson({'count': 2, 'amount': 900}).any, PendingPayments.fromJson(null).any, PendingPayments.fromJson('x').amount], [true, false, 0]);
      expect(CustomerSummary.fromJson({'sales': {'pending_payments': {'count': 1, 'amount': 600}}}).pendingPayments.amount, 600);
      expect(CustomerSummary.fromJson({'sales': {}}).pendingPayments.any, isFalse);
    });

    test('recordSale sends the payment method only when one is chosen', () async {
      final adapter = FakeAdapter({'/store-purchase': (200, {'status': 'success', 'data': {'id': 5, 'points_earned': 15}})});
      final repo = MerchantRepository(ApiClient(FakeTokens('t'))..dio.httpClientAdapter = adapter, 'KEY12345');

      await repo.recordSale(customerId: 9, amount: 300, idempotencyKey: 'k1', paymentMethod: 'pending');
      await repo.recordSale(customerId: 9, amount: 300, idempotencyKey: 'k2');
      expect((adapter.requests[0].data as Map)['payment_method'], 'pending');
      expect((adapter.requests[1].data as Map).containsKey('payment_method'), isFalse);
    });
  });

  group('choosing on a sale', () {
    testWidgets('the picker shows every method, one selected, and fits a narrow phone at 1.3x text', (tester) async {
      _phone(tester, size: const Size(320, 400));
      String? picked = 'cash';
      await tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(size: Size(320, 400), textScaler: TextScaler.linear(1.3)),
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(20),
              child: StatefulBuilder(builder: (c, set) => PaymentMethodPicker(options: PaymentOption.listFrom(_methods), selected: picked, onChanged: (k) => set(() => picked = k))),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final label in ['Cash', 'UPI', 'Card', 'Pending']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(tester.getSemantics(find.bySemanticsLabel('Cash')), matchesSemantics(label: 'Cash', isButton: true, isSelected: true, hasSelectedState: true, hasTapAction: true));

      await tester.tap(find.text('Pending'));
      await tester.pumpAndSettle();
      expect(picked, 'pending');
      // With no methods (older server) it takes no space at all.
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: PaymentMethodPicker(options: const [], selected: null, onChanged: (_) {}))));
      expect(find.text('PAYMENT'), findsNothing);
    });

    testWidgets('New sale: Cash by default, changed to Pending, sent with the sale and shown on the receipt', (tester) async {
      _phone(tester, size: const Size(420, 1800));
      final repo = _Repo();
      final container = ProviderContainer(overrides: [merchantRepositoryProvider.overrideWithValue(repo), sessionProvider.overrideWith(_FixedSession.new)]);
      addTearDown(container.dispose);
      container.read(recentCustomersProvider.notifier).push(PosCustomer.fromJson({'id': 9, 'name': 'Anagha', 'total_rewards': 0, 'claimed_rewards': 0}));
      await tester.pumpWidget(UncontrolledProviderScope(container: container, child: MaterialApp(theme: AppTheme.light(), home: const NewSaleScreen(customerId: 9))));
      await tester.pumpAndSettle();

      // The bill screen is about the items only; the choice is made on the review step.
      expect(find.text('PAYMENT'), findsNothing);
      await tester.tap(find.text('HATCHBACKS').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review sale'));
      await tester.pumpAndSettle();

      expect(find.text('PAYMENT'), findsOneWidget);
      for (final label in ['Cash', 'UPI', 'Card', 'Pending']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.textContaining('pays later'), findsNothing, reason: 'Cash is selected by default');
      await tester.tap(find.text('Pending'));
      await tester.pumpAndSettle();

      // It says what "pending" means.
      expect(find.textContaining('pays later'), findsOneWidget);
      await tester.tap(find.text('Confirm & add points'));
      await tester.pumpAndSettle();

      expect(repo.soldWith, 'pending');
      expect(find.text('Sale recorded'), findsWidgets);
      expect(find.descendant(of: find.widgetWithText(Row, 'Payment'), matching: find.text('Pending')), findsOneWidget);

      // The next sale starts on Cash again.
      await tester.tap(find.text('New sale'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('HATCHBACKS').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next: customer'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });

    testWidgets('New sale on a server without payment tracking shows no choice and sends none', (tester) async {
      _phone(tester, size: const Size(420, 1800));
      final repo = _Repo(payments: false);
      final container = ProviderContainer(overrides: [merchantRepositoryProvider.overrideWithValue(repo), sessionProvider.overrideWith(_FixedSession.new)]);
      addTearDown(container.dispose);
      container.read(recentCustomersProvider.notifier).push(PosCustomer.fromJson({'id': 9, 'name': 'Anagha', 'total_rewards': 0, 'claimed_rewards': 0}));
      await tester.pumpWidget(UncontrolledProviderScope(container: container, child: MaterialApp(theme: AppTheme.light(), home: const NewSaleScreen(customerId: 9))));
      await tester.pumpAndSettle();

      await tester.tap(find.text('HATCHBACKS').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review sale'));
      await tester.pumpAndSettle();
      expect(find.text('PAYMENT'), findsNothing);
      await tester.tap(find.text('Confirm & add points'));
      await tester.pumpAndSettle();
      expect(repo.soldWith, isNull);
      expect(find.text('Sale recorded'), findsWidgets);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  });

  group('Sales list', () {
    testWidgets('shows how each sale was paid, what is pending, and filters by method', (tester) async {
      _phone(tester);
      final repo = _Repo();
      await tester.pumpWidget(_scope(repo, const MerchantTransactionsScreen()));
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('Pending, ₹650 · 1'), findsOneWidget);
      expect(find.bySemanticsLabel('UPI, 2'), findsOneWidget);
      expect(find.bySemanticsLabel('Cash'), findsOneWidget);
      expect(find.bySemanticsLabel('Payment pending, mark as paid'), findsOneWidget);
      expect(find.bySemanticsLabel('Paid by UPI, change'), findsOneWidget);
      expect(find.text("Today's amount"), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Pending, ₹650 · 1'));
      await tester.pumpAndSettle();
      expect(repo.calls.last, 'list:pending');
      expect(find.bySemanticsLabel('Paid by UPI, change'), findsNothing);
      expect(find.text("Today's amount"), findsNothing);            // the list gets the room while filtered

      await tester.tap(find.bySemanticsLabel('All'));
      await tester.pumpAndSettle();
      expect(repo.calls.last, 'list:all');
      expect(tester.takeException(), isNull);
    });

    testWidgets('a pending sale is marked as paid from its badge', (tester) async {
      _phone(tester);
      final repo = _Repo();
      await tester.pumpWidget(_scope(repo, const MerchantTransactionsScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel('Payment pending, mark as paid'));
      await tester.pumpAndSettle();
      expect(find.text('Payment received?'), findsOneWidget);
      expect(find.text('UPI / GPay'), findsOneWidget);
      expect(find.text('Payment pending'), findsNothing);              // only ways of paying are offered

      await tester.tap(find.text('UPI / GPay'));
      await tester.pumpAndSettle();
      expect(repo.calls, contains('settle:1:upi'));
      expect(find.text('Payment received (UPI).'), findsOneWidget);
      expect(find.bySemanticsLabel('Payment pending, mark as paid'), findsNothing);
      expect(find.bySemanticsLabel('Pending'), findsOneWidget);        // nothing left to collect: the chip drops its amount
    });

    testWidgets('a refused change shows the server message and keeps the sale as it was', (tester) async {
      _phone(tester);
      final repo = _Repo()..failSettle = ApiException('Payment tracking is being set up. Please try again in a minute.', statusCode: 503);
      await tester.pumpWidget(_scope(repo, const MerchantTransactionsScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel('Payment pending, mark as paid'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cash').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('being set up'), findsOneWidget);
      expect(find.bySemanticsLabel('Payment pending, mark as paid'), findsOneWidget);
    });

    testWidgets('an older server shows the list exactly as before: no filters, no badges', (tester) async {
      _phone(tester);
      final repo = _Repo(payments: false);
      await tester.pumpWidget(_scope(repo, const MerchantTransactionsScreen()));
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('All'), findsNothing);
      expect(find.byType(PaymentPill), findsNothing);
      expect(find.text("Today's amount"), findsOneWidget);
      expect(find.text('Anagha'), findsNWidgets(2));
    });
  });
}
