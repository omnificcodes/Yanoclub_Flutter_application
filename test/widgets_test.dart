import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yanoclub_flutter/core/widgets/states.dart';
import 'package:yanoclub_flutter/core/network/api_exception.dart';
import 'package:yanoclub_flutter/features/discovery/discovery_widgets.dart';
import 'package:yanoclub_flutter/features/stamp_cards/stamp_card_widgets.dart';
import 'package:yanoclub_flutter/shared/models/shop.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child)));

void main() {
  testWidgets('ShopCard shows distance, earn rule and counts', (tester) async {
    final shop = Shop.fromJson({
      'id': 1, 'name': 'Near Cafe', 'category_label': 'Restaurants & Cafes', 'address': 'MG Road', 'distance_km': 1.24, 'currency': '₹',
      'earn_rules': [{'name': 'Any Amount', 'reward_type': 'percentage', 'reward_value': 10, 'min_purchase_amount': 0}],
      'stamp_cards': 1, 'offers': 2,
    });
    await tester.pumpWidget(_wrap(ShopCard(shop: shop)));
    expect(find.text('Near Cafe'), findsOneWidget);
    expect(find.text('1.2 km'), findsOneWidget);
    expect(find.text('10% back in points on every bill'), findsOneWidget);
    expect(find.text('1 stamp card'), findsOneWidget);
    expect(find.text('2 offers'), findsOneWidget);
  });

  testWidgets('ShopCard for an OpenStreetMap listing shows no badge and no rewards', (tester) async {
    final shop = Shop.fromJson({
      'id': 9, 'source': 'osm', 'is_verified': false, 'name': 'Chaya Kada', 'category_label': 'Restaurants & Cafes', 'address': 'Thiruvananthapuram',
      'distance_km': 0.11, 'currency': '₹', 'earn_rules': [], 'stamp_cards': 0, 'offers': 0,
    });
    await tester.pumpWidget(_wrap(ShopCard(shop: shop)));
    expect(find.text('Chaya Kada'), findsOneWidget);
    expect(find.textContaining('OpenStreetMap'), findsNothing);
    expect(find.textContaining('Not on YanoClub'), findsNothing);
    expect(find.text('On YanoClub'), findsNothing);
    expect(find.textContaining('back in points'), findsNothing);
  });

  testWidgets('ShopCard without coordinates shows no distance pill', (tester) async {
    final shop = Shop.fromJson({'id': 2, 'name': 'Bakery', 'currency': '₹'});
    await tester.pumpWidget(_wrap(ShopCard(shop: shop)));
    expect(find.text('Bakery'), findsOneWidget);
    expect(find.textContaining('km'), findsNothing);
  });

  testWidgets('StampCardTile renders server-confirmed progress only', (tester) async {
    await tester.pumpWidget(_wrap(const StampCardTile(name: 'Coffee Club', total: 8, filled: 3, finalReward: 'Free latte', milestones: [(count: 4, reward: 'Cookie')])));
    expect(find.text('3 / 8'), findsOneWidget);
    expect(find.textContaining('Complete the card: Free latte'), findsOneWidget);
    expect(find.text('At 4 stamps: Cookie'), findsOneWidget);
  });

  testWidgets('Completed stamp card announces the reward', (tester) async {
    await tester.pumpWidget(_wrap(const StampCardTile(name: 'Coffee Club', total: 4, filled: 4, finalReward: 'Free latte', status: 'active')));
    expect(find.text('Reward ready!'), findsOneWidget);
    expect(find.textContaining('Ready to redeem'), findsOneWidget);
  });

  testWidgets('ErrorState distinguishes offline from server errors', (tester) async {
    await tester.pumpWidget(_wrap(ErrorState(error: ApiException('x', isNetwork: true))));
    expect(find.text('You seem to be offline'), findsOneWidget);
    await tester.pumpWidget(_wrap(ErrorState(error: ApiException('Server exploded', statusCode: 500))));
    expect(find.text('Server exploded'), findsOneWidget);
  });
}
