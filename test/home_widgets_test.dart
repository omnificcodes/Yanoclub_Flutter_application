import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yanoclub_flutter/core/theme/app_theme.dart';
import 'package:yanoclub_flutter/features/discovery/home_widgets.dart';
import 'package:yanoclub_flutter/shared/models/shop.dart';

Widget _wrap(Widget child, {bool reduceMotion = false}) => MediaQuery(
      data: MediaQueryData(size: const Size(390, 844), disableAnimations: reduceMotion),
      child: MaterialApp(theme: AppTheme.light(), home: Scaffold(body: SingleChildScrollView(child: child))),
    );

void main() {
  test('AdBanner parses the public payload and ignores rows without an image', () {
    final b = AdBanner.fromJson({'id': 3, 'title': 'Diwali', 'image': 'https://x/img.png', 'link': null});
    expect(b.id, 3);
    expect(b.title, 'Diwali');
    expect(b.link, isNull);
    expect(AdBanner.fromJson({'id': 4, 'image': null}).image, '');
  });

  testWidgets('banner strip: one page per banner, horizontal, dots track the index', (tester) async {
    final banners = [
      const AdBanner(id: 1, image: 'https://example.test/a.png', title: 'First'),
      const AdBanner(id: 2, image: 'https://example.test/b.png', title: 'Second', link: 'https://yanoclub.com'),
    ];
    await tester.pumpWidget(_wrap(AdBannerCarousel(banners: banners), reduceMotion: true));
    await tester.pump();
    final pv = tester.widget<PageView>(find.byType(PageView));
    expect(pv.scrollDirection, Axis.horizontal);
    expect(find.bySemanticsLabel('First'), findsOneWidget);
    // Swipe left to the second banner.
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 900);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Second'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('banner strip renders nothing when the admin has no banners', (tester) async {
    await tester.pumpWidget(_wrap(const AdBannerCarousel(banners: [])));
    expect(find.byType(PageView), findsNothing);
  });

  testWidgets('partner card shows name, category and the headline benefit', (tester) async {
    final shop = Shop.fromJson({
      'id': 7, 'name': 'Nimmu CAFE', 'category': 'restaurant_cafe', 'category_label': 'Restaurants & Cafes', 'currency': '₹',
      'distance_km': 0.42, 'earn_rules': [{'name': 'Any Amount', 'reward_type': 'percentage', 'reward_value': 2, 'min_purchase_amount': 0}],
      'stamp_cards': 1, 'offers': 0,
    });
    await tester.pumpWidget(_wrap(PartnersRow(shops: [shop])));
    await tester.pumpAndSettle();
    expect(find.text('Nimmu CAFE'), findsOneWidget);
    expect(find.text('Restaurants & Cafes'), findsOneWidget);
    expect(find.textContaining('2% back in points'), findsOneWidget);
    expect(find.text('420 m'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('partner card with no rules shows the partner badge, never a directory badge', (tester) async {
    final shop = Shop.fromJson({'id': 8, 'name': 'Mega shop', 'category': 'retail_shopping', 'currency': '₹', 'earn_rules': [], 'stamp_cards': 0, 'offers': 0});
    await tester.pumpWidget(_wrap(PartnersRow(shops: [shop])));
    await tester.pumpAndSettle();
    expect(find.text('YanoClub partner'), findsOneWidget);
    expect(find.textContaining('OpenStreetMap'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
