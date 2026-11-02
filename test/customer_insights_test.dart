import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yanoclub_flutter/core/theme/app_theme.dart';
import 'package:yanoclub_flutter/features/merchant/customer_insights.dart';
import 'package:yanoclub_flutter/shared/repositories/merchant_repository.dart';

void main() {
  Widget wrap(Widget child) => MaterialApp(theme: AppTheme.light(), home: Scaffold(body: SingleChildScrollView(padding: const EdgeInsets.all(20), child: child)));

  testWidgets('customer overview shows sales, points, rewards and profile facts', (tester) async {
    tester.view.physicalSize = const Size(390, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final s = CustomerSummary.fromJson({
      'customer': {'id': 1, 'name': 'Haritha', 'phone': '9876549441', 'country_code': '+91', 'email': 'h@example.test', 'birthday': '1995-04-12', 'joined_at': '2026-01-05T10:00:00Z', 'referred_by': 'Anu'},
      'sales': {'count': 19, 'total': 136750, 'average': 7197.37, 'biggest': 13600, 'first_at': '2025-11-28T03:46:38Z', 'last_at': DateTime.now().subtract(const Duration(days: 3)).toIso8601String(), 'last_30_count': 2, 'last_30_total': 2000, 'visits_per_month': 1.7},
      'points': {'total_earned': 13675, 'redeemed': 4376, 'from_purchases': 13000, 'from_referrals': 675, 'from_reviews': 0, 'expired': 120},
      'wallet': 0,
      'cashback': {'total': 2, 'used': 1, 'used_value': 50, 'open': 1, 'open_value': 50},
      'vouchers': {'total': 3, 'used': 1, 'open': 2},
      'coupons': {'total': 0, 'used': 0, 'open': 0},
      'gift_cards': {'total': 0, 'used': 0, 'open': 0},
      'catalog': {'total': 0, 'used': 0, 'open': 0},
      'stamp_cards': {'total': 1, 'completed': 0, 'active': 1},
      'referrals': 2,
      'reviews': 0,
      'currency': '₹',
    });

    await tester.pumpWidget(wrap(CustomerInsights(summary: s)));
    await tester.pump();

    expect(find.text('Customer overview'), findsOneWidget);
    expect(find.text('19'), findsOneWidget);
    expect(find.text('2 in last 30 days'), findsOneWidget);
    expect(find.textContaining('1,36,750'), findsOneWidget);
    expect(find.text('1.7 visits / month'), findsOneWidget);
    expect(find.text('13,675'), findsOneWidget);
    expect(find.text('4,376'), findsOneWidget);
    expect(find.textContaining('675 from referrals'), findsOneWidget);
    expect(find.textContaining('1 available'), findsOneWidget); // cashback
    expect(find.text('2 available · 1 used'), findsOneWidget); // vouchers
    expect(find.text('1 active · 0 completed'), findsOneWidget);
    expect(find.text('Friends referred'), findsOneWidget);
    expect(find.text('Coupons'), findsNothing); // none issued, row hidden
    expect(find.text('+91 9876549441'), findsOneWidget);
    expect(find.text('Anu'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
