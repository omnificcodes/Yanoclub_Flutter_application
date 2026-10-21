import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:yanoclub_flutter/features/merchant/industry.dart';
import 'package:yanoclub_flutter/shared/models/session.dart';

void main() {
  group('IndustryTheme', () {
    test('cafes get a coffee cup stamp and menu wording', () {
      final t = IndustryTheme.of('restaurant_cafe');
      expect(t.stampIcon, LucideIcons.coffee);
      expect(t.itemsLabel, 'Menu');
      expect(t.presets, isNotEmpty);
      expect(t.presets.first.total, greaterThan(1));
    });

    test('unknown or missing category falls back to a neutral theme', () {
      expect(IndustryTheme.of(null).slug, 'other');
      expect(IndustryTheme.of('no_such_industry').slug, 'other');
    });

    test('every backend category slug has a theme with unique slug', () {
      const backend = ['restaurant_cafe', 'bakery', 'retail_shopping', 'grocery_supermarket', 'salon_spa', 'fitness_gym', 'healthcare_clinic', 'fashion_apparel', 'electronics', 'automotive', 'car_wash', 'education', 'real_estate', 'hotel_hospitality', 'other'];
      final slugs = IndustryTheme.all.map((t) => t.slug).toList();
      expect(slugs.toSet().length, slugs.length);
      for (final s in backend) {
        expect(IndustryTheme.of(s).slug, s, reason: 'missing theme for $s');
      }
    });

    test('merchant context carries the category from the session payload', () {
      final s = AppSession.fromJson({
        'user': {'id': 1, 'name': 'Owner', 'phone': '9000000001', 'country_code': '91'},
        'role': 'merchant',
        'is_merchant': true,
        'is_customer': false,
        'customer': null,
        'merchant': {'business_id': 5, 'business_key': 'KEY12345', 'business_name': 'Bean Street', 'currency': '₹', 'value_per_point': 0.1, 'staff_role': 'owner', 'permissions': [], 'category': 'bakery', 'category_label': 'Bakery'},
      });
      expect(s.merchant!.category, 'bakery');
      expect(s.merchant!.categoryLabel, 'Bakery');
      expect(IndustryTheme.of(s.merchant!.category).stampIcon, LucideIcons.cake);
    });
  });
}
