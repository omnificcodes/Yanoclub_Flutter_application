import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yanoclub_flutter/core/theme/app_theme.dart';
import 'package:yanoclub_flutter/features/merchant/contact_actions.dart';
import 'package:yanoclub_flutter/features/merchant/transactions_screen.dart';
import 'package:yanoclub_flutter/shared/repositories/merchant_repository.dart';

/// Call and WhatsApp buttons on customer rows and sales rows.
void main() {
  test('the number to dial always carries a country code; no number means no buttons', () {
    String? d({String? dial, String? phone, String? cc}) => ContactActions.digitsFor(dial: dial, phone: phone, countryCode: cc);
    expect(d(dial: '919876502940'), '919876502940');
    expect(d(dial: '+91 98765 02940'), '919876502940');
    expect(d(phone: '9876502940', cc: '91'), '919876502940');
    expect(d(phone: '9876502940', cc: '+971'), '9719876502940');
    expect(d(phone: '9876502940'), '919876502940', reason: 'a bare 10-digit number is Indian');
    expect(d(phone: '919876502940', cc: '91'), '919876502940', reason: 'country code not added twice');
    expect([d(), d(phone: ''), d(phone: '123'), d(dial: '••••2940')], [null, null, null, null]);
  });

  testWidgets('a sale row offers Call and WhatsApp when the server sent the number, and nothing otherwise', (tester) async {
    tester.view.physicalSize = const Size(360, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Map<String, dynamic> sale(int id, String? dial) => {
          'id': id,
          'purchased_amount': 550,
          'points_earned': 27,
          'rewards_processed': true,
          'customer': {'id': id, 'name': 'Ramsheed with quite a long name', 'phone': '••••2940', if (dial != null) 'dial': dial},
          'created_at': '2026-11-11T09:30:00.000000Z',
        };
    final withNumber = MerchantTransaction.fromJson(sale(1, '919876502940'));
    final older = MerchantTransaction.fromJson(sale(2, null));
    expect([withNumber.customerDial, withNumber.customerPhone, older.customerDial], ['919876502940', '••••2940', null]);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(body: ListView(padding: const EdgeInsets.all(16), children: [TransactionTile(tx: withNumber, currency: '₹'), TransactionTile(tx: older, currency: '₹')])),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byTooltip('Call'), findsOneWidget);
    expect(find.byTooltip('WhatsApp'), findsOneWidget);
    expect(find.text('919876502940'), findsNothing, reason: 'the list still shows the masked number');
  });
}
