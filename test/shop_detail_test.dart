import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yanoclub_flutter/core/theme/app_theme.dart';
import 'package:yanoclub_flutter/features/discovery/discovery_providers.dart';
import 'package:yanoclub_flutter/features/discovery/shop_detail_screen.dart';
import 'package:yanoclub_flutter/shared/models/shop.dart';

Map<String, dynamic> _fullShop() => {
  'id': 7,
  'name': 'Near Cafe',
  'category': 'restaurant_cafe',
  'category_label': 'Restaurants & Cafes',
  'address': 'MG Road, Kollam',
  'latitude': 8.88,
  'longitude': 76.59,
  'currency': '₹',
  'earn_rules': [
    {'name': 'Any Amount', 'reward_type': 'percentage', 'reward_value': 10, 'min_purchase_amount': 0},
  ],
  'tagline': 'Fresh bakes every morning',
  'whatsapp': '919876543210',
  'contact_phone': '0474123456',
  'established_year': 2012,
  'amenities': ['parking', 'wifi', 'mystery_slug'],
  'gallery': ['https://example.test/a.jpg', 'https://example.test/b.jpg'],
  'opening_hours': [
    for (final d in ['mon', 'tue', 'wed', 'thu', 'fri', 'sat']) {'day': d, 'label': d, 'closed': false, 'open': '09:00', 'close': '21:30'},
    {'day': 'sun', 'label': 'Sunday', 'closed': true, 'open': null, 'close': null},
  ],
  'open_now': true,
  'website': 'https://nearcafe.test',
  'instagram': 'https://instagram.com/nearcafe',
  'point_value': 1,
  'value_per_point': 0.5,
  'minimum_redeem_points': 100,
  'stamp_card_list': [],
  'offer_list': [],
  'rewards_catalog': [
    {'id': 1, 'name': 'Free cappuccino', 'required_points': 200, 'required_visits': 0},
  ],
};

void main() {
  group('ShopDetail model', () {
    test('parses shop page details and tolerates their absence', () {
      final d = ShopDetail.fromJson(_fullShop());
      expect(d.tagline, 'Fresh bakes every morning');
      expect(d.whatsapp, '919876543210');
      expect(d.establishedYear, 2012);
      expect(d.amenities, ['parking', 'wifi', 'mystery_slug']);
      expect(d.gallery.length, 2);
      expect(d.openingHours!.length, 7);
      expect(d.openingHours!.last.closed, isTrue);
      expect(d.openNow, isTrue);

      // Older server payload: none of the new keys.
      final old = ShopDetail.fromJson({'id': 1, 'name': 'Old', 'currency': '₹'});
      expect(old.tagline, isNull);
      expect(old.amenities, isEmpty);
      expect(old.gallery, isEmpty);
      expect(old.openingHours, isNull);
      expect(old.openNow, isNull);
    });

    test('OpeningDay formats 24h times for customers', () {
      expect(const OpeningDay(day: 'mon', label: 'Monday', closed: false, open: '09:00', close: '21:30').text, '9 AM – 9:30 PM');
      expect(const OpeningDay(day: 'mon', label: 'Monday', closed: false, open: '00:00', close: '12:00').text, '12 AM – 12 PM');
      expect(const OpeningDay(day: 'sun', label: 'Sunday', closed: true).text, 'Closed');
      expect(EarnRule.fromJson({'name': 'Any Amount', 'reward_type': 'percentage', 'reward_value': 10}).describeShort(), '10%');
      expect(EarnRule.fromJson({'name': 'Any Amount', 'reward_type': 'fixed', 'reward_value': 50}).describeShort(), '50 pts');
    });
  });

  testWidgets('shop page shows identity, actions, hours, amenities and catalogue', (tester) async {
    tester.view.physicalSize = const Size(420, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [shopDetailProvider(7).overrideWith((ref) async => ShopDetail.fromJson(_fullShop()))],
        child: MaterialApp(theme: AppTheme.light(), home: const ShopDetailScreen(id: 7)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    expect(find.text('Near Cafe'), findsWidgets);
    expect(find.text('Fresh bakes every morning'), findsOneWidget);
    expect(find.text('Since 2012'), findsOneWidget);
    expect(find.textContaining('Open · closes 9:30 PM'), findsOneWidget);
    expect(find.text('10%'), findsOneWidget);

    // Action row: every contact method the merchant gave, plus share.
    for (final label in ['Call', 'WhatsApp', 'Directions', 'Share', 'Website', 'Instagram']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }

    // Hours card expands to the weekly table.
    expect(find.text('Open now'), findsOneWidget);
    await tester.tap(find.text('Open now'));
    await tester.pumpAndSettle();
    expect(find.text('Sunday'), findsOneWidget);
    expect(find.text('Closed'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Amenities'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Parking'), findsOneWidget);
    expect(find.text('Free Wi-Fi'), findsOneWidget);
    expect(find.text('mystery slug'), findsOneWidget); // unknown slug still renders

    expect(find.text('Free cappuccino'), findsOneWidget);
    expect(find.text('200 pts'), findsOneWidget);
    expect(find.text('Rate on Google'), findsNothing); // no review link given
  });

  testWidgets('shop page without the new fields still renders', (tester) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          shopDetailProvider(1).overrideWith((ref) async => ShopDetail.fromJson({'id': 1, 'name': 'Old Shop', 'currency': '₹'})),
        ],
        child: MaterialApp(theme: AppTheme.light(), home: const ShopDetailScreen(id: 1)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    expect(find.text('Old Shop'), findsWidgets);
    expect(find.text('Opening hours'), findsNothing);
    expect(find.text('Photos'), findsNothing);
    expect(find.text('Share'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
