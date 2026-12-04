import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yanoclub_flutter/core/network/api_client.dart';
import 'package:yanoclub_flutter/core/network/api_exception.dart';
import 'package:yanoclub_flutter/core/theme/app_theme.dart';
import 'package:yanoclub_flutter/core/utils/format.dart';
import 'package:yanoclub_flutter/features/auth/session_controller.dart';
import 'package:yanoclub_flutter/features/merchant/credits_screen.dart';
import 'package:yanoclub_flutter/shared/models/credits.dart';
import 'package:yanoclub_flutter/shared/models/session.dart';
import 'package:yanoclub_flutter/shared/repositories/merchant_repository.dart';

import 'api_client_test.dart' show FakeTokens;

/// Shop > Message credits: the balance of SMS, email and WhatsApp, and buying more.
Map<String, dynamic> _payload({bool canBuy = true, int sms = 120, int email = 40, int whatsapp = 0, List<Map<String, dynamic>> purchases = const []}) => {
      'balances': {'sms': sms, 'email': email, 'whatsapp': whatsapp},
      'used_this_month': {'sms': 42, 'email': 0, 'whatsapp': 4},
      'currency': 'INR',
      'prices': {
        'sms': {'price': 0.5, 'min': 50},
        'email': {'price': 0.25, 'min': 100},
        'whatsapp': {'price': 1, 'min': 50},
      },
      'max_qty': 100000,
      'can_buy': canBuy,
      'buy_note': canBuy ? null : 'Only the shop owner can buy credits.',
      'purchases': purchases,
    };

class _Repo extends MerchantRepository {
  _Repo({this.canBuy = true}) : super(ApiClient(FakeTokens('t')), 'KEY12345');
  final bool canBuy;
  Map<String, int>? bought;
  String? refuse;

  @override
  Future<MessageCredits> credits() async => MessageCredits.fromJson(_payload(canBuy: canBuy, purchases: [
        {'id': 7, 'sms': 200, 'email': 0, 'whatsapp': 100, 'amount': 200, 'currency': 'INR', 'at': '2026-11-20T10:00:00Z'},
      ]));

  @override
  Future<CreditCheckout> creditCheckout({int sms = 0, int email = 0, int whatsapp = 0}) async {
    if (refuse != null) throw ApiException(refuse!, statusCode: 422);
    bought = {'sms': sms, 'email': email, 'whatsapp': whatsapp};
    return const CreditCheckout(url: 'https://yanoclub.com/credits/app-pay/9?signature=abc', amount: 75, currency: 'INR');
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

Widget _scope(_Repo repo) => ProviderScope(
      key: UniqueKey(),
      overrides: [merchantRepositoryProvider.overrideWithValue(repo), sessionProvider.overrideWith(_FixedSession.new)],
      child: MaterialApp(theme: AppTheme.light(), home: const CreditsScreen()),
    );

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(420, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  test('credits parse balances, usage, prices and purchases', () {
    final c = MessageCredits.fromJson(_payload(purchases: [
      {'id': 7, 'sms': 200, 'email': 0, 'whatsapp': 100, 'amount': 200, 'currency': 'INR', 'at': '2026-11-20T10:00:00Z'},
    ]));

    expect([c.balance(CreditKind.sms), c.balance(CreditKind.email), c.balance(CreditKind.whatsapp)], [120, 40, 0]);
    expect([c.used(CreditKind.sms), c.used(CreditKind.whatsapp)], [42, 4]);
    expect([c.prices[CreditKind.sms]!.price, c.prices[CreditKind.email]!.min, c.currencySymbol, c.canBuy], [0.5, 100, '₹', true]);
    expect(c.purchases.single.summary, '200 SMS · 100 WhatsApp');
  });

  test('the amount and what is wrong with a choice are worked out before paying', () {
    final c = MessageCredits.fromJson(_payload());

    expect(c.total({CreditKind.sms: 100, CreditKind.email: 200, CreditKind.whatsapp: 50}), 150);
    expect(c.problem({}), 'Choose how many credits to buy.');
    expect(c.problem({CreditKind.sms: 49}), 'The smallest SMS pack is 50 credits.');
    expect(c.problem({CreditKind.email: 99}), 'The smallest email pack is 100 credits.');
    expect(c.problem({CreditKind.whatsapp: 100001}), 'At most ${Fmt.group(100000)} WhatsApp credits at a time.');
    expect(c.problem({CreditKind.sms: 50, CreditKind.email: 0}), isNull);

    // Very small prices: a pack can cost less than the gateway takes, and the price is still shown as it is.
    final cheap = MessageCredits.fromJson({..._payload(), 'min_amount': 1, 'prices': {'sms': {'price': 0.004, 'min': 50}, 'email': {'price': 0.001, 'min': 50}, 'whatsapp': {'price': 0.01, 'min': 50}}});
    expect(cheap.problem({CreditKind.sms: 50}), 'The smallest payment is ₹1. Add more credits.');
    expect(cheap.problem({CreditKind.sms: 250}), isNull);
    expect([cheap.prices[CreditKind.sms]!.shown, cheap.prices[CreditKind.email]!.shown, cheap.prices[CreditKind.whatsapp]!.shown, c.prices[CreditKind.sms]!.shown], ['0.004', '0.001', '0.01', '0.50']);
  });

  test('a server with no price list means nothing can be bought, and nothing breaks', () {
    final c = MessageCredits.fromJson({'balances': {'sms': 5}, 'prices': null, 'can_buy': false});

    expect([c.balance(CreditKind.sms), c.balance(CreditKind.email), c.prices.isEmpty, c.canBuy, c.total({CreditKind.sms: 100})], [5, 0, true, false, 0]);
    expect(MessageCredits.fromJson({'currency': 'AED'}).currencySymbol, 'AED');
  });

  testWidgets('the owner sees each balance, picks a pack and is sent to the payment page for that choice', (tester) async {
    _phone(tester);
    final repo = _Repo();
    await tester.pumpWidget(_scope(repo));
    await tester.pumpAndSettle();

    expect(find.text('SMS credits'), findsOneWidget);
    expect(find.text('120'), findsOneWidget);
    expect(find.text('42 used this month'), findsOneWidget);
    expect(find.text('Running low'), findsOneWidget, reason: '40 email credits');
    expect(find.text('Empty'), findsOneWidget, reason: 'no WhatsApp credits');
    expect(find.text('200 SMS · 100 WhatsApp'), findsOneWidget);

    // Nothing chosen: nothing to pay.
    expect(find.text('₹0.00'), findsOneWidget);

    // The smallest SMS pack and the smallest WhatsApp pack.
    await tester.tap(find.widgetWithText(ActionChip, '+50').first);
    await tester.tap(find.widgetWithText(ActionChip, '+50').last);
    await tester.pumpAndSettle();
    expect(find.text('₹75.00'), findsOneWidget, reason: '50 SMS at 0.50 and 50 WhatsApp at 1.00');

    await tester.tap(find.text('Continue to payment'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(repo.bought, {'sms': 50, 'email': 0, 'whatsapp': 50});

    // Leave the screen: it stops looking for the payment.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 7));
  });

  testWidgets('a choice below the smallest pack is refused before anything is sent', (tester) async {
    _phone(tester);
    final repo = _Repo();
    await tester.pumpWidget(_scope(repo));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '10');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue to payment'));
    await tester.pump();

    expect(find.text('The smallest SMS pack is 50 credits.'), findsOneWidget);
    expect(repo.bought, isNull);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('what the server refuses is shown as it says', (tester) async {
    _phone(tester);
    final repo = _Repo()..refuse = 'The payment could not be started. Please try again in a minute.';
    await tester.pumpWidget(_scope(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(ActionChip, '+50').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue to payment'));
    await tester.pump();

    expect(find.text('The payment could not be started. Please try again in a minute.'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('staff see the balance but no way to buy', (tester) async {
    _phone(tester);
    await tester.pumpWidget(_scope(_Repo(canBuy: false)));
    await tester.pumpAndSettle();

    expect(find.text('SMS credits'), findsOneWidget);
    expect(find.text('Only the shop owner can buy credits.'), findsOneWidget);
    expect(find.text('Continue to payment'), findsNothing);
    expect(find.byType(TextField), findsNothing);
  });
}
