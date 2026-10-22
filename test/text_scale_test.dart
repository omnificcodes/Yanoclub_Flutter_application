import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:yanoclub_flutter/core/theme/app_theme.dart';
import 'package:yanoclub_flutter/core/widgets/common.dart';
import 'package:yanoclub_flutter/features/shell/customer_shell.dart';
import 'package:yanoclub_flutter/features/stamp_cards/stamp_card_widgets.dart';

/// The app clamps text scaling to 1.3x at the root (see app.dart). These tests
/// render overflow-sensitive components at that maximum on a narrow phone and
/// fail on any RenderFlex overflow, so the clamp stays honest.
Widget _at(double scale, Widget child) => MediaQuery(
      data: MediaQueryData(size: const Size(360, 780), textScaler: TextScaler.linear(scale)),
      child: MaterialApp(theme: AppTheme.light(), home: Scaffold(body: Center(child: child))),
    );

void main() {
  testWidgets('nav bar fits five labels at 1.3x text scale', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_at(1.3, FloatingNavBar(index: 0, onTap: (_) {}, items: const [
      NavItem(LucideIcons.house, 'Home'),
      NavItem(LucideIcons.compass, 'Explore'),
      NavItem(LucideIcons.badgePercent, 'Offers'),
      NavItem(LucideIcons.gift, 'Rewards'),
      NavItem(LucideIcons.circleUser, 'Profile'),
    ])));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Rewards'), findsOneWidget);
  });

  testWidgets('stat tiles and a stamp card survive 1.3x text scale', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_at(1.3, const Padding(
      padding: EdgeInsets.all(16),
      child: Column(children: [
        Row(children: [
          Expanded(child: StatTile(label: 'Customers', value: '12,480', icon: LucideIcons.users)),
          SizedBox(width: 8),
          Expanded(child: StatTile(label: 'Revenue', value: '₹1,23,45,678', icon: LucideIcons.trendingUp)),
          SizedBox(width: 8),
          Expanded(child: StatTile(label: 'Points out', value: '9,99,999', icon: LucideIcons.coins)),
        ]),
        SizedBox(height: 16),
        StampCardTile(name: 'A rather long campaign name for coffee', total: 10, filled: 4, finalReward: 'Free large cappuccino with any pastry', milestones: [(count: 5, reward: 'Cookie')]),
      ]),
    )));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
