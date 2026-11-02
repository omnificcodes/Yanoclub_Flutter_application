import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yanoclub_flutter/core/theme/app_theme.dart';
import 'package:yanoclub_flutter/features/discovery/discovery_widgets.dart';
import 'package:yanoclub_flutter/features/discovery/home_widgets.dart';
import 'package:yanoclub_flutter/shared/models/shop.dart';

Widget _wrap(Widget child) => MediaQuery(
  data: const MediaQueryData(size: Size(390, 844), disableAnimations: true),
  child: MaterialApp(
    theme: AppTheme.light(),
    home: Scaffold(body: SingleChildScrollView(child: child)),
  ),
);

void main() {
  testWidgets('partners grid shows four cards in two rows and a View all button', (tester) async {
    final shops = [
      for (var i = 1; i <= 4; i++) Shop.fromJson({'id': i, 'name': 'Shop $i', 'category': 'salon_spa', 'currency': '₹'}),
    ];
    var tapped = false;
    await tester.pumpWidget(_wrap(PartnersGrid(shops: shops, onViewAll: () => tapped = true)));
    await tester.pump(const Duration(seconds: 1));
    for (var i = 1; i <= 4; i++) {
      expect(find.text('Shop $i'), findsOneWidget);
    }
    final y1 = tester.getTopLeft(find.text('Shop 1')).dy;
    expect(tester.getTopLeft(find.text('Shop 2')).dy, y1); // same row
    expect(tester.getTopLeft(find.text('Shop 3')).dy, greaterThan(y1)); // second row
    await tester.tap(find.text('View all partners'));
    expect(tapped, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('home category strip lists every category and scrolls horizontally', (tester) async {
    final cats = [
      const ShopCategory(slug: 'restaurant_cafe', label: 'Restaurants & Cafes', shops: 1),
      const ShopCategory(slug: 'bakery', label: 'Bakery', shops: 0),
      const ShopCategory(slug: 'electronics', label: 'Electronics', shops: 0),
    ];
    await tester.pumpWidget(_wrap(CategoryTiles(categories: cats, showAll: true, onSelected: (_) {})));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Bakery'), findsOneWidget);
    expect(find.text('Electronics'), findsOneWidget);
    expect(tester.widget<ListView>(find.byType(ListView)).scrollDirection, Axis.horizontal);

    // Default (elsewhere) still hides empty categories.
    await tester.pumpWidget(_wrap(CategoryTiles(categories: cats, onSelected: (_) {})));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Bakery'), findsNothing);
  });
}
