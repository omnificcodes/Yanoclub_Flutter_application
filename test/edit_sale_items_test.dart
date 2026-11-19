import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yanoclub_flutter/core/network/api_client.dart';
import 'package:yanoclub_flutter/core/theme/app_theme.dart';
import 'package:yanoclub_flutter/features/auth/session_controller.dart';
import 'package:yanoclub_flutter/features/merchant/edit_sale_sheet.dart';
import 'package:yanoclub_flutter/shared/models/session.dart';
import 'package:yanoclub_flutter/shared/repositories/merchant_repository.dart';

import 'api_client_test.dart' show FakeTokens;

/// Editing the items of a recorded bill: add a service, change a quantity,
/// remove a line. The amount follows the items (with the shop's tax), and only
/// what changed is sent.
class _Repo extends MerchantRepository {
  _Repo() : super(ApiClient(FakeTokens('t')), 'KEY12345');
  Map<String, dynamic>? lastEdit;

  @override
  Future<({MerchantTransaction sale, String message})> updateSale(int saleId, Map<String, dynamic> changes) async {
    lastEdit = {'id': saleId, ...changes};
    return (sale: MerchantTransaction.fromJson({'id': saleId, 'purchased_amount': 1, 'rewards_processed': true}), message: 'Sale updated.');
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

final _catalog = Catalog.fromJson({
  'currency': '₹', 'tax_enabled': true, 'tax_percent': 18, 'tax_lines': [{'name': 'GST', 'percent': 18}], 'discount_enabled': true,
  'categories': [
    {'id': 1, 'name': 'Washing', 'items': [{'id': 5, 'name': 'Bike Wash', 'type': 'service', 'price': 300}, {'id': 7, 'name': 'Interior Clean', 'type': 'service', 'price': 200}, {'id': 9, 'name': 'Dashboard Polish', 'type': 'service', 'price': 0}]},
  ],
});

MerchantTransaction _sale({bool itemised = true}) => MerchantTransaction.fromJson({
      'id': 12, 'purchased_amount': itemised ? 354 : 300, 'rewards_processed': true, 'created_at': '2026-11-19T10:00:00Z',
      'customer': {'id': 9, 'name': 'Ashique'},
      if (itemised) 'order': {'items': [{'id': 5, 'name': 'Bike Wash', 'price': 300, 'qty': 1}], 'subtotal': 300, 'tax_amount': 54, 'total': 354},
    });

Future<_Repo> _open(WidgetTester tester, MerchantTransaction tx) async {
  tester.view.physicalSize = const Size(420, 1700);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = _Repo();
  await tester.pumpWidget(ProviderScope(
    key: UniqueKey(),
    overrides: [merchantRepositoryProvider.overrideWithValue(repo), sessionProvider.overrideWith(_FixedSession.new)],
    child: MaterialApp(
      theme: AppTheme.light(),
      home: Consumer(builder: (c, ref, _) => Scaffold(body: Center(child: TextButton(onPressed: () => showEditSaleSheet(c, ref, tx: tx, currency: '₹', catalog: _catalog), child: const Text('open'))))),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  testWidgets('adding a service and a second wash sends the new lines with tax, and the total follows', (tester) async {
    final repo = await _open(tester, _sale());
    expect(find.text('Bike Wash'), findsOneWidget);
    expect(find.byKey(const ValueKey('edit-sale-amount')), findsNothing, reason: 'an itemised bill has no typed amount');
    expect(tester.widget<Text>(find.byKey(const ValueKey('edit-sale-total'))).data, '₹354');

    await tester.tap(find.byKey(const ValueKey('edit-sale-add-item')));
    await tester.pumpAndSettle();
    expect(find.text('Add to the bill'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('add-item-7')));
    await tester.pumpAndSettle();
    expect(find.text('Interior Clean'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byKey(const ValueKey('edit-sale-line-0')), matching: find.bySemanticsLabel('One more')));
    await tester.pump();
    // 2 × 300 + 200 = 800, + 18% = 944
    expect(tester.widget<Text>(find.byKey(const ValueKey('edit-sale-total'))).data, '₹944');

    await tester.tap(find.byKey(const ValueKey('edit-sale-save')));
    await tester.pumpAndSettle();
    expect(repo.lastEdit, {
      'id': 12,
      'items': [
        {'id': 5, 'name': 'Bike Wash', 'price': 300.0, 'qty': 2},
        {'id': 7, 'name': 'Interior Clean', 'price': 200.0, 'qty': 1},
      ],
      'subtotal': 800.0,
      'tax_amount': 144.0,
      'tax_breakdown': 'GST 18% ₹144',
    });
  });

  testWidgets('a discount is taken off the itemised total; removing the last line blocks saving', (tester) async {
    final repo = await _open(tester, _sale());
    await tester.enterText(find.byKey(const ValueKey('edit-sale-discount')), '54');
    await tester.pump();
    expect(tester.widget<Text>(find.byKey(const ValueKey('edit-sale-total'))).data, '₹300');
    await tester.tap(find.byKey(const ValueKey('edit-sale-save')));
    await tester.pumpAndSettle();
    expect(repo.lastEdit, {'id': 12, 'discount_amount': 54.0}, reason: 'unchanged items are not re-sent');

    final again = await _open(tester, _sale());
    await tester.tap(find.descendant(of: find.byKey(const ValueKey('edit-sale-line-0')), matching: find.bySemanticsLabel('Remove')));
    await tester.pump();
    expect(find.textContaining('at least one item'), findsOneWidget);
    expect(tester.widget<GestureDetector>(find.ancestor(of: find.text('Save changes'), matching: find.byType(GestureDetector)).first).onTap, isNull);
    expect(again.lastEdit, isNull);
  });

  testWidgets('a plain amount sale can be given items; a priced-at-counter item asks for its price', (tester) async {
    final repo = await _open(tester, _sale(itemised: false));
    expect(find.byKey(const ValueKey('edit-sale-amount')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('edit-sale-add-item')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('add-item-9')));
    await tester.pumpAndSettle();
    expect(find.text('Custom line'), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const ValueKey('add-item-name'))).controller!.text, 'Dashboard Polish');
    await tester.enterText(find.byKey(const ValueKey('add-item-price')), '150');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('add-item-custom-save')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('edit-sale-amount')), findsNothing, reason: 'once there are items the amount is theirs');
    expect(tester.widget<Text>(find.byKey(const ValueKey('edit-sale-total'))).data, '₹177');
    await tester.tap(find.byKey(const ValueKey('edit-sale-save')));
    await tester.pumpAndSettle();
    expect(repo.lastEdit!['items'], [{'id': null, 'name': 'Dashboard Polish', 'price': 150.0, 'qty': 1}]);
    expect(repo.lastEdit!['tax_amount'], 27.0);
  });
}
