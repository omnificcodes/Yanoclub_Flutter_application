import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yanoclub_flutter/core/network/api_client.dart';
import 'package:yanoclub_flutter/core/network/api_exception.dart';
import 'package:yanoclub_flutter/core/theme/app_theme.dart';
import 'package:yanoclub_flutter/features/auth/session_controller.dart';
import 'package:yanoclub_flutter/features/merchant/customers_screens.dart';
import 'package:yanoclub_flutter/shared/models/loyalty.dart';
import 'package:yanoclub_flutter/shared/repositories/merchant_repository.dart';

import 'api_client_test.dart' show FakeTokens;

/// Only the reward-changing endpoints are scripted; reads are overridden at the
/// provider level so the screen renders without a network.
class _Repo extends MerchantRepository {
  _Repo() : super(ApiClient(FakeTokens('t')), 'KEY12345');
  final List<String> calls = [];
  /// When set, the next action waits on it: the test decides when the server answers.
  Completer<void>? gate;
  ApiException? failWith;

  Future<String> _act(String name) async {
    calls.add(name);
    final g = gate;
    gate = null;
    if (g != null) await g.future;
    if (failWith != null) throw failWith!;
    return '$name ok';
  }

  @override
  Future<Map<String, dynamic>> claimCashback({required int customerId, required int customerCashbackId, double? billAmount}) async => {'message': await _act('cashback:$customerCashbackId')};
  @override
  Future<String> claimCatalog({required int customerId, required int productServiceId}) => _act('catalog:$productServiceId');
  @override
  Future<Claimables> claimables(int customerId) async => _claimables;
  @override
  Future<List<CustomerStampCard>> customerStampCards(int customerId) async => const [];
  @override
  Future<Map<String, dynamic>> recentActivity(int customerId) async => {'data': []};
  @override
  Future<TransactionsPage> transactions({int page = 1, String? q, String? date, String? payment}) async => const TransactionsPage(items: [], page: 1, lastPage: 1, total: 0, today: TodayStats(count: 0, sales: 0, points: 0), currency: '₹');
}

final _claimables = Claimables.fromJson({
  'available_points': 500,
  'expired_points': 0,
  'currency': '₹',
  'value_per_point': 0.1,
  'cashbacks': [
    {'id': 11, 'name': 'Welcome back', 'value': 50, 'is_available': true},
  ],
  'vouchers': [],
  'products_services': [
    {'id': 21, 'name': 'Free cappuccino', 'required_points': 100},
  ],
});

Widget _app(_Repo repo) => ProviderScope(
      overrides: [merchantRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp(theme: AppTheme.light(), home: const MerchantCustomerDetailScreen(customerId: 9)),
    );

/// Taps the row's action button (Use / Claim) and confirms the dialog.
Future<void> _tapAndConfirm(WidgetTester tester, String rowTitle) async {
  final card = find.ancestor(of: find.textContaining(rowTitle), matching: find.byType(Row)).first;
  final button = find.descendant(of: card, matching: find.byType(FilledButton)).first;
  await tester.tap(button);
  await tester.pumpAndSettle();
  // Confirmation dialog: the filled button is the affirmative action.
  final confirm = find.descendant(of: find.byType(AlertDialog), matching: find.byType(FilledButton));
  expect(confirm, findsOneWidget);
  await tester.tap(confirm);
  await tester.pump();
}

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('a second reward action while one is in flight is ignored (single-flight guard)', (tester) async {
    _tall(tester);
    final repo = _Repo()..gate = Completer<void>();
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();
    expect(find.textContaining('Welcome back'), findsOneWidget);

    await _tapAndConfirm(tester, 'Welcome back'); // server has not answered yet (gate)
    await _tapAndConfirm(tester, 'Free cappuccino'); // user confirms a second action meanwhile
    await tester.pump();
    expect(repo.calls, ['cashback:11']); // catalog claim never sent while the first is in flight
    repo.gate?.complete();
    await tester.pumpAndSettle();
    expect(repo.calls, ['cashback:11']);
  });

  testWidgets('after the first action settles, the next one is allowed', (tester) async {
    _tall(tester);
    final repo = _Repo();
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();
    await _tapAndConfirm(tester, 'Welcome back');
    await tester.pumpAndSettle();
    await _tapAndConfirm(tester, 'Free cappuccino');
    await tester.pumpAndSettle();
    expect(repo.calls, ['cashback:11', 'catalog:21']);
  });

  testWidgets('with no merchant session (expired / signed out) the screen renders nothing instead of crashing', (tester) async {
    _tall(tester);
    await tester.pumpWidget(ProviderScope(
      overrides: [merchantRepositoryProvider.overrideWithValue(null)],
      child: MaterialApp(theme: AppTheme.light(), home: const MerchantCustomerDetailScreen(customerId: 9)),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.takeException(), isNull);
    expect(find.byType(Scaffold), findsNothing); // router redirects on the next frame
  });

  testWidgets('a rejected action shows the server message and releases the guard', (tester) async {
    _tall(tester);
    final repo = _Repo()
      ..failWith = ApiException('Cashback can be used only after 3 days.', statusCode: 400);
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();
    await _tapAndConfirm(tester, 'Welcome back');
    await tester.pumpAndSettle();
    expect(find.textContaining('only after 3 days'), findsOneWidget);
    repo.failWith = null;
    await _tapAndConfirm(tester, 'Free cappuccino');
    await tester.pumpAndSettle();
    expect(repo.calls, ['cashback:11', 'catalog:21']);
  });
}
