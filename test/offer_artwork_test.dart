import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yanoclub_flutter/core/theme/app_theme.dart';
import 'package:yanoclub_flutter/features/discovery/discovery_screens.dart';
import 'package:yanoclub_flutter/features/discovery/discovery_widgets.dart';
import 'package:yanoclub_flutter/features/merchant/industry.dart';
import 'package:yanoclub_flutter/shared/models/shop.dart';

Widget _wrap(Widget child) => MaterialApp(theme: AppTheme.light(), home: Scaffold(body: SingleChildScrollView(child: child)));

void main() {
  test('IndustryTheme.byLabel resolves the public API label and falls back safely', () {
    expect(IndustryTheme.byLabel('Salon & Spa').slug, 'salon_spa');
    expect(IndustryTheme.byLabel('  bakery ').slug, 'bakery');
    expect(IndustryTheme.byLabel(null).slug, 'other');
    expect(IndustryTheme.byLabel('Unknown Thing').slug, 'other');
  });

  testWidgets('an offer without a photo renders industry artwork with the shop initials', (tester) async {
    final offer = Offer.fromJson({'id': 1, 'title': 'Free cookie', 'business': {'id': 5, 'name': 'Sweet Tooth', 'category_label': 'Bakery'}});
    await tester.pumpWidget(_wrap(OfferArtwork(offer: offer, height: 180)));
    await tester.pumpAndSettle();
    expect(find.text('ST'), findsOneWidget); // logo fallback initials
    expect(tester.takeException(), isNull);
  });

  testWidgets('guest How-it-works strip shows the three steps without overflow at 360px', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(const HowItWorksStrip()));
    await tester.pumpAndSettle();
    expect(find.text('Find a shop'), findsOneWidget);
    expect(find.text('Show your QR'), findsOneWidget);
    expect(find.text('Earn rewards'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
