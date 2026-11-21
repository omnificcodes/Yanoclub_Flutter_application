import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yanoclub_flutter/core/network/api_client.dart';
import 'package:yanoclub_flutter/core/theme/app_theme.dart';
import 'package:yanoclub_flutter/features/auth/session_controller.dart';
import 'package:yanoclub_flutter/features/merchant/customers_screens.dart';
import 'package:yanoclub_flutter/features/merchant/sale_screen.dart';
import 'package:yanoclub_flutter/shared/models/loyalty.dart';
import 'package:yanoclub_flutter/shared/models/session.dart';
import 'package:yanoclub_flutter/shared/repositories/merchant_repository.dart';

import 'api_client_test.dart' show FakeTokens;

/// A walk-in (guest) sale: billed and counted, but no customer, so no points,
/// rewards or messages.
class _Repo extends MerchantRepository {
  _Repo() : super(ApiClient(FakeTokens('t')), 'KEY12345');
  Map<String, dynamic>? guestCall;
  bool memberSaleCalled = false;

  @override
  Future<Catalog> catalog() async => Catalog.fromJson({
        'currency': '₹', 'tax_enabled': false, 'categories': [
          {'id': 1, 'name': 'Washing', 'items': [{'id': 5, 'name': 'HATCHBACKS', 'type': 'service', 'price': 300}]},
        ],
        'payment_methods': [{'key': 'cash', 'label': 'Cash', 'short': 'Cash', 'tone': 'green'}, {'key': 'upi', 'label': 'UPI / GPay', 'short': 'UPI', 'tone': 'blue'}],
        'default_payment_method': 'cash',
      });
  @override
  Future<RewardPreview> preview(double amount) async => RewardPreview(amount: amount, points: 15, currency: '₹', valuePerPoint: 1, pointsValue: 15);
  @override
  Future<List<Map<String, dynamic>>> staff() async => const [];
  @override
  Future<List<CustomerStampCard>> customerStampCards(int customerId) async => const [];
  @override
  Future<RewardsMenu> rewardsMenu() async => const RewardsMenu(currency: '₹');
  @override
  Future<List<CustomerMatch>> searchCustomers(String q, {cancelToken}) async => const [];

  @override
  Future<({MerchantTransaction sale, bool duplicate, String message})> recordGuestSale({
    required double amount,
    required String idempotencyKey,
    List<BillLine> items = const [],
    double? subtotal,
    double? taxAmount,
    String? taxBreakdown,
    Map<String, String> extraFields = const {},
    String? paymentMethod,
    double? discountAmount,
  }) async {
    guestCall = {'amount': amount, 'items': items.map((l) => l.name).toList(), 'payment': paymentMethod, 'subtotal': subtotal};
    return (sale: MerchantTransaction.fromJson({'id': 77, 'kind': 'guest', 'guest': true, 'purchased_amount': amount, 'points_earned': 0, 'rewards_processed': true}), duplicate: false, message: 'Guest bill recorded.');
  }

  @override
  Future<SaleResult> recordSale({required int customerId, required double amount, required String idempotencyKey, int? staffId, List<BillLine> items = const [], double? subtotal, double? taxAmount, double? taxPercent, String? taxBreakdown, bool stampSelection = false, int? stampCardId, Map<String, String> extraFields = const {}, String? paymentMethod, double? discountAmount}) async {
    memberSaleCalled = true;
    return const SaleResult(purchaseId: 1, pointsEarned: 15, duplicate: false, message: 'ok');
  }
}

class _FixedSession extends SessionController {
  @override
  Future<AppSession?> build() async => AppSession.fromJson({
        'user': {'id': 1, 'name': 'Pranav'},
        'role': 'merchant',
        'is_merchant': true,
        'is_customer': false,
        'merchant': {'business_id': 1, 'business_key': 'KEY12345', 'business_name': 'Cash-Wa', 'currency': '₹', 'value_per_point': 1, 'staff_role': 'owner', 'permissions': []},
      });
}

Widget _scope(_Repo repo, Widget home) => ProviderScope(
      key: UniqueKey(),
      overrides: [merchantRepositoryProvider.overrideWithValue(repo), sessionProvider.overrideWith(_FixedSession.new)],
      child: MaterialApp(theme: AppTheme.light(), home: home),
    );

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(420, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  test('the guest customer is a fixed, unmistakable value', () {
    expect(PosCustomer.guest.isGuest, isTrue);
    expect(PosCustomer.guest.id, 0);
    expect(const PosCustomer(id: 9, name: 'Anagha', points: 0, claimedPoints: 0, wallet: 0, totalSpent: 0).isGuest, isFalse);
    expect(MerchantTransaction.fromJson({'id': 3, 'purchased_amount': 100, 'kind': 'guest'}).guest, isTrue);
    expect(MerchantTransaction.fromJson({'id': 3, 'purchased_amount': 100}).guest, isFalse);
  });

  testWidgets('Find customer offers a walk-in guest only where a bill allows it', (tester) async {
    _phone(tester);
    final repo = _Repo();
    PosCustomer? picked;
    await tester.pumpWidget(_scope(repo, Builder(builder: (c) => Scaffold(body: Center(child: TextButton(onPressed: () async => picked = await showModalBottomSheet<PosCustomer>(context: c, isScrollControlled: true, builder: (_) => const Padding(padding: EdgeInsets.all(16), child: CustomerLookupSheet(allowGuest: true))), child: const Text('open')))))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Walk-in guest'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('lookup-guest')));
    await tester.pumpAndSettle();
    expect(picked?.isGuest, isTrue);

    await tester.pumpWidget(_scope(repo, Builder(builder: (c) => Scaffold(body: Center(child: TextButton(onPressed: () => showModalBottomSheet<PosCustomer>(context: c, isScrollControlled: true, builder: (_) => const Padding(padding: EdgeInsets.all(16), child: CustomerLookupSheet())), child: const Text('open')))))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Walk-in guest'), findsNothing, reason: 'adding a customer to the shop is never a guest');
  });

  testWidgets('a guest sale is billed through the guest endpoint, with no rewards, no points and no customer page', (tester) async {
    _phone(tester);
    final repo = _Repo();
    await tester.pumpWidget(_scope(repo, const NewSaleScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('HATCHBACKS').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next: customer'));
    await tester.pumpAndSettle();
    expect(find.text('Who is paying?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('customer-guest')));
    await tester.pumpAndSettle();

    expect(find.text('Walk-in guest'), findsOneWidget);
    expect(find.textContaining('no points, no rewards'), findsOneWidget);
    expect(find.text('Stamp card'), findsNothing, reason: 'rewards are never offered to a guest');
    expect(find.textContaining('earns about'), findsNothing, reason: 'no points estimate for a guest');
    expect(find.text('Record guest bill'), findsOneWidget);

    await tester.tap(find.text('Record guest bill'));
    await tester.pumpAndSettle();
    expect(repo.memberSaleCalled, isFalse);
    expect(repo.guestCall, {'amount': 300.0, 'items': ['HATCHBACKS'], 'payment': 'cash', 'subtotal': 300.0});
    expect(find.text('Guest bill recorded'), findsOneWidget);
    expect(find.text('Points added'), findsNothing);
    expect(find.textContaining('Open customer'), findsNothing);
    expect(find.text('#77'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
