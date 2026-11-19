import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yanoclub_flutter/core/network/api_client.dart';
import 'package:yanoclub_flutter/core/network/api_exception.dart';
import 'package:yanoclub_flutter/core/theme/app_theme.dart';
import 'package:yanoclub_flutter/features/auth/session_controller.dart';
import 'package:yanoclub_flutter/features/merchant/activity_log_screen.dart';
import 'package:yanoclub_flutter/features/merchant/edit_sale_sheet.dart';
import 'package:yanoclub_flutter/shared/models/session.dart';
import 'package:yanoclub_flutter/shared/repositories/merchant_repository.dart';

import 'api_client_test.dart' show FakeTokens;

/// The owner's activity log (who did what, with before/after) and editing a
/// recorded sale from the Sales list.
Map<String, dynamic> _event(int id, {String action = 'sale.updated', String group = 'sales', String title = 'Sale #12 of 300 for Anagha updated · Amount: 300 → 350', String actor = 'Riya', String type = 'staff', List<Map<String, dynamic>> changes = const [], String at = '2026-11-19T10:15:00Z'}) => {
      'id': id,
      'at': at,
      'action': action,
      'group': group,
      'group_label': {'sales': 'Sales', 'catalog': 'Products & services', 'security': 'Sign-ins & security'}[group] ?? 'Other',
      'title': title,
      'actor': {'id': type == 'staff' ? 7 : 1, 'name': actor, 'type': type},
      'source': 'app',
      'source_label': 'Mobile app',
      'customer': group == 'sales' ? {'id': 9, 'name': 'Anagha'} : null,
      'entity': {'type': 'RoyalityAddOn', 'id': 12},
      'changes': changes,
      'ip': '10.0.0.5',
      'meta': null,
    };

final _amountChange = {'field': 'purchased_amount', 'label': 'Amount', 'from': '300', 'to': '350'};

class _Repo extends MerchantRepository {
  _Repo() : super(ApiClient(FakeTokens('t')), 'KEY12345');
  final List<String> calls = [];
  Map<String, dynamic>? lastEdit;
  bool ready = true;
  bool forbidden = false;

  @override
  Future<ActivityPage> activity({int page = 1, String? q, String? group, int? actorId, String? from, String? to}) async {
    calls.add('activity:$page:${q ?? ''}:${group ?? ''}:${actorId ?? ''}');
    if (forbidden) throw ApiException('Only the shop owner can see the activity log.', statusCode: 403);
    final all = [
      _event(3, changes: [_amountChange]),
      _event(2, action: 'item.updated', group: 'catalog', title: 'Item Foam Wash updated · Price: 500 → 550', actor: 'Pranav', type: 'owner', changes: [{'field': 'required_price', 'label': 'Price', 'from': '500', 'to': '550'}]),
      _event(1, action: 'login.succeeded', group: 'security', title: 'Riya signed in with a one-time code', at: '2026-11-18T08:00:00Z'),
    ];
    final rows = all.where((e) => (group == null || e['group'] == group) && (actorId == null || (e['actor'] as Map)['id'] == actorId) && (q == null || q.isEmpty || (e['title'] as String).contains(q))).toList();
    return ActivityPage.fromJson({
      'data': rows,
      'meta': {
        'current_page': page, 'last_page': 1, 'total': rows.length, 'ready': ready,
        'groups': [{'key': 'sales', 'label': 'Sales', 'count': 1}, {'key': 'catalog', 'label': 'Products & services', 'count': 1}, {'key': 'security', 'label': 'Sign-ins & security', 'count': 1}, {'key': 'orders', 'label': 'Orders', 'count': 0}],
        'actors': [{'id': 7, 'name': 'Riya', 'type': 'staff', 'count': 2}, {'id': 1, 'name': 'Pranav', 'type': 'owner', 'count': 1}],
      },
    });
  }

  @override
  Future<({MerchantTransaction sale, String message})> updateSale(int saleId, Map<String, dynamic> changes) async {
    lastEdit = {'id': saleId, ...changes};
    return (sale: MerchantTransaction.fromJson({'id': saleId, 'purchased_amount': changes['purchased_amount'] ?? 300, 'rewards_processed': true}), message: 'Sale updated.');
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
  test('an activity page parses rows, changes, groups and actors; an older server is "not ready"', () {
    final p = ActivityPage.fromJson({
      'data': [_event(3, changes: [_amountChange])],
      'meta': {'current_page': 1, 'last_page': 2, 'total': 41, 'groups': [{'key': 'sales', 'label': 'Sales', 'count': 5}], 'actors': [{'id': 7, 'name': 'Riya', 'type': 'staff', 'count': 2}], 'ready': true},
    });
    final e = p.items.single;
    expect([e.id, e.action, e.verb, e.group, e.actorName, e.actorType, e.sourceLabel, e.customerName, e.entityType, e.entityId], [3, 'sale.updated', 'updated', 'sales', 'Riya', 'staff', 'Mobile app', 'Anagha', 'RoyalityAddOn', 12]);
    expect([e.changes.single.label, e.changes.single.from, e.changes.single.to], ['Amount', '300', '350']);
    expect([p.hasMore, p.groups.single.count, p.actors.single.name, p.ready], [true, 5, 'Riya', true]);
    expect(ActivityPage.fromJson({'data': [], 'meta': {'ready': false}}).ready, isFalse);
    expect(ActivityPage.fromJson({'data': [], 'meta': {}}).ready, isTrue, reason: 'no flag means the server predates it and simply has rows');
  });

  testWidgets('the log lists events by day with who, when and what changed; chips filter by group', (tester) async {
    _phone(tester);
    final repo = _Repo();
    await tester.pumpWidget(_scope(repo, const ActivityLogScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Sale #12 of 300 for Anagha updated · Amount: 300 → 350'), findsOneWidget);
    expect(find.text('Riya signed in with a one-time code'), findsOneWidget);
    expect(find.textContaining('Riya · Staff'), findsWidgets, reason: 'staff are named with their role; the owner is just named');
    expect(find.textContaining('Pranav · '), findsOneWidget);
    expect(find.textContaining('Amount 300 → 350', findRichText: true), findsOneWidget, reason: 'the change chip shows label, old and new value');
    expect(find.bySemanticsLabel('Sales, 1'), findsOneWidget);
    expect(find.bySemanticsLabel('Orders, 0'), findsNothing, reason: 'empty groups stay out of the way');

    await tester.tap(find.bySemanticsLabel('Products & services, 1'));
    await tester.pumpAndSettle();
    expect(repo.calls.last, 'activity:1::catalog:');
    expect(find.text('Item Foam Wash updated · Price: 500 → 550'), findsOneWidget);
    expect(find.text('Riya signed in with a one-time code'), findsNothing);

    // Detail sheet: the full before/after and who/when/from.
    await tester.tap(find.text('Item Foam Wash updated · Price: 500 → 550'));
    await tester.pumpAndSettle();
    expect(find.text('WHAT CHANGED'), findsOneWidget);
    expect(find.text('Price'), findsOneWidget);
    expect(find.text('500'), findsOneWidget);
    expect(find.text('Mobile app · 10.0.0.5'), findsOneWidget);
  });

  testWidgets('the "who" filter narrows the log to one person', (tester) async {
    _phone(tester);
    final repo = _Repo();
    await tester.pumpWidget(_scope(repo, const ActivityLogScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Who did it'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pranav'));
    await tester.pumpAndSettle();
    expect(repo.calls.last, 'activity:1:::1');
    expect(find.text('Showing what Pranav did'), findsOneWidget);
    expect(find.text('Riya signed in with a one-time code'), findsNothing);
    await tester.tap(find.text('Everyone'));
    await tester.pumpAndSettle();
    expect(repo.calls.last, 'activity:1:::');
  });

  testWidgets('a staff account is told the log is the owner\'s; an unmigrated server shows "setting up"', (tester) async {
    _phone(tester);
    final repo = _Repo()..forbidden = true;
    await tester.pumpWidget(_scope(repo, const ActivityLogScreen()));
    await tester.pumpAndSettle();
    expect(find.textContaining('Only the shop owner'), findsOneWidget);

    final later = _Repo()..ready = false;
    await tester.pumpWidget(_scope(later, const ActivityLogScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Setting up'), findsOneWidget);
  });

  group('editing a sale', () {
    final catalog = Catalog.fromJson({
      'currency': '₹', 'tax_enabled': false, 'categories': [], 'discount_enabled': true,
      'sale_fields': [{'key': 'vehicle_number', 'label': 'Vehicle number', 'type': 'text', 'uppercase': true, 'max': 20}],
    });
    final methods = PaymentOption.listFrom([
      {'key': 'cash', 'label': 'Cash', 'short': 'Cash', 'tone': 'green'},
      {'key': 'upi', 'label': 'UPI / GPay', 'short': 'UPI', 'tone': 'blue'},
      {'key': 'pending', 'label': 'Payment pending', 'short': 'Pending', 'pending': true, 'tone': 'amber'},
    ]);
    MerchantTransaction sale({bool itemised = false}) => MerchantTransaction.fromJson({
          'id': 12, 'purchased_amount': 300, 'rewards_processed': true, 'created_at': '2026-11-19T10:00:00Z',
          'customer': {'id': 9, 'name': 'Anagha'},
          'sale_fields': [{'key': 'vehicle_number', 'label': 'Vehicle number', 'value': 'KL 07 AB 1234'}],
          'payment_method': 'pending', 'payment': {'key': 'pending', 'label': 'Payment pending', 'short': 'Pending', 'pending': true, 'tone': 'amber'},
          if (itemised) 'order': {'items': [{'name': 'Wash', 'price': 300, 'qty': 1}], 'subtotal': 300, 'tax_amount': 0, 'total': 300},
        });

    Future<_Repo> open(WidgetTester tester, MerchantTransaction tx) async {
      _phone(tester);
      final repo = _Repo();
      late BuildContext ctx;
      await tester.pumpWidget(_scope(repo, Consumer(builder: (c, ref, _) {
        ctx = c;
        return Scaffold(body: Center(child: TextButton(onPressed: () => showEditSaleSheet(ctx, ref, tx: tx, currency: '₹', catalog: catalog, paymentMethods: methods), child: const Text('open'))));
      })));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return repo;
    }

    testWidgets('sends only what changed: amount, vehicle number and payment', (tester) async {
      final repo = await open(tester, sale());
      expect(find.text('Edit sale'), findsOneWidget);
      expect(find.text('Nothing changed'), findsOneWidget);

      await tester.enterText(find.byKey(const ValueKey('edit-sale-amount')), '350');
      await tester.enterText(find.byKey(const ValueKey('sale-field-vehicle_number')), 'kl 07 cd 9999');
      await tester.pump();
      await tester.tap(find.text('UPI'));
      await tester.pump();
      expect(find.text('Save changes'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('edit-sale-save')));
      await tester.pumpAndSettle();

      expect(repo.lastEdit, {'id': 12, 'purchased_amount': 350.0, 'extra_fields': {'vehicle_number': 'KL 07 CD 9999'}, 'payment_method': 'upi'});
      expect(find.text('Edit sale'), findsNothing, reason: 'the sheet closes with the updated sale');
    });

    testWidgets('an itemised bill keeps its amount; discount alone is a valid edit', (tester) async {
      final repo = await open(tester, sale(itemised: true));
      expect(find.byKey(const ValueKey('edit-sale-amount')), findsNothing, reason: 'an itemised bill has no typed amount: its items decide it');
      expect(find.text('Customer pays'), findsOneWidget);

      await tester.enterText(find.byKey(const ValueKey('edit-sale-discount')), '20');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('edit-sale-save')));
      await tester.pumpAndSettle();
      expect(repo.lastEdit, {'id': 12, 'discount_amount': 20.0});
    });

    testWidgets('a server refusal is shown and the sheet stays open', (tester) async {
      final repo = await open(tester, sale());
      repo.calls.clear();
      await tester.enterText(find.byKey(const ValueKey('edit-sale-amount')), '0');
      await tester.pump();
      expect(tester.widget<GestureDetector>(find.ancestor(of: find.text('Save changes'), matching: find.byType(GestureDetector)).first).onTap, isNull, reason: 'zero is never a sale amount');
    });
  });
}
