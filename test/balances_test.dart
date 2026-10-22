import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yanoclub_flutter/features/customer/balances_screen.dart';
import 'package:yanoclub_flutter/features/customer/customer_providers.dart';
import 'package:yanoclub_flutter/shared/models/loyalty.dart';

CustomerHome _home() => const CustomerHome(
      totalPoints: 460,
      walletBalance: 170,
      businessCount: 3,
      activeVouchers: 0,
      scratchCards: 0,
      businesses: [
        Membership(businessId: 51, name: 'Bean Street Cafe', currency: '₹', valuePerPoint: 0.1, points: 120, wallet: 0, totalSpent: 0, claimedPoints: 0),
        Membership(businessId: 84, name: 'We Match', currency: '₹', valuePerPoint: 0.5, points: 340, wallet: 50, totalSpent: 0, claimedPoints: 0),
        Membership(businessId: 87, name: 'Ebas Cafe', currency: '₹', valuePerPoint: 1, points: 0, wallet: 120, totalSpent: 0, claimedPoints: 0),
      ],
    );

Widget _wrap(Widget child) => ProviderScope(
      overrides: [customerHomeProvider.overrideWith((ref) async => _home())],
      child: MaterialApp(home: child),
    );

void main() {
  testWidgets('points page lists only shops with points, highest first, with worth', (tester) async {
    await tester.pumpWidget(_wrap(const BalancesScreen(kind: BalanceKind.points)));
    await tester.pumpAndSettle();
    expect(find.text('460'), findsOneWidget); // server total, not a client sum
    expect(find.text('We Match'), findsOneWidget);
    expect(find.text('Bean Street Cafe'), findsOneWidget);
    expect(find.text('Ebas Cafe'), findsNothing); // zero points there
    expect(find.text('340 pts'), findsOneWidget);
    expect(find.text('worth ₹170'), findsOneWidget); // 340 × 0.5
    final weMatch = tester.getTopLeft(find.text('We Match'));
    final bean = tester.getTopLeft(find.text('Bean Street Cafe'));
    expect(weMatch.dy, lessThan(bean.dy));
  });

  testWidgets('cashback page lists only shops with cashback', (tester) async {
    await tester.pumpWidget(_wrap(const BalancesScreen(kind: BalanceKind.cashback)));
    await tester.pumpAndSettle();
    expect(find.text('₹170'), findsOneWidget);
    expect(find.text('Ebas Cafe'), findsOneWidget);
    expect(find.text('₹120'), findsOneWidget);
    expect(find.text('We Match'), findsOneWidget);
    expect(find.text('Bean Street Cafe'), findsNothing);
  });

  testWidgets('hero chips show the two totals', (tester) async {
    await tester.pumpWidget(_wrap(const Scaffold(body: ColoredBox(color: Colors.blue, child: Padding(padding: EdgeInsets.all(16), child: HeroBalances())))));
    await tester.pumpAndSettle();
    expect(find.text('POINTS'), findsOneWidget);
    expect(find.text('460'), findsOneWidget);
    expect(find.text('CASHBACK'), findsOneWidget);
    expect(find.text('₹170'), findsOneWidget);
  });
}
