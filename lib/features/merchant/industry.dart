import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';

/// One ready-made stamp card a shop can create in one tap.
class StampPreset {
  const StampPreset({required this.name, required this.total, required this.reward});
  final String name;
  final int total;
  final String reward;
}

/// Everything in the merchant app that changes with the business's industry:
/// the stamp glyph, accent colour, the noun used for a visit, and starter
/// campaigns. Data and rules never change; only the dressing does.
class IndustryTheme {
  const IndustryTheme({
    required this.slug,
    required this.label,
    required this.icon,
    required this.stampIcon,
    required this.accent,
    required this.accentSoft,
    required this.visitNoun,
    required this.visitNounPlural,
    required this.itemsLabel,
    required this.presets,
    required this.tagline,
  });

  final String slug;
  final String label;
  final IconData icon;
  final IconData stampIcon;
  final Color accent;
  final Color accentSoft;
  final String visitNoun;
  final String visitNounPlural;
  final String itemsLabel;
  final List<StampPreset> presets;
  final String tagline;

  LinearGradient get gradient => LinearGradient(colors: [accent, Color.lerp(accent, AppColors.mint, 0.45)!], begin: Alignment.topLeft, end: Alignment.bottomRight);

  static const _all = <String, IndustryTheme>{
    'restaurant_cafe': IndustryTheme(
      slug: 'restaurant_cafe', label: 'Restaurants & Cafes', icon: LucideIcons.utensils, stampIcon: LucideIcons.coffee,
      accent: Color(0xFFC2410C), accentSoft: Color(0xFFFFF1E6), visitNoun: 'cup', visitNounPlural: 'cups', itemsLabel: 'Menu',
      tagline: 'Turn regulars into loyal fans.',
      presets: [StampPreset(name: 'Coffee Club', total: 9, reward: 'Free coffee'), StampPreset(name: 'Lunch Loyalty', total: 6, reward: 'Free dessert'), StampPreset(name: 'Breakfast Card', total: 8, reward: 'Free breakfast')],
    ),
    'bakery': IndustryTheme(
      slug: 'bakery', label: 'Bakery', icon: LucideIcons.cake, stampIcon: LucideIcons.cake,
      accent: Color(0xFFBE185D), accentSoft: Color(0xFFFDF2F8), visitNoun: 'treat', visitNounPlural: 'treats', itemsLabel: 'Bakes',
      tagline: 'Sweet rewards for every visit.',
      presets: [StampPreset(name: 'Pastry Pass', total: 8, reward: 'Free pastry'), StampPreset(name: 'Cake Club', total: 5, reward: '20% off a celebration cake')],
    ),
    'retail_shopping': IndustryTheme(
      slug: 'retail_shopping', label: 'Retail & Shopping', icon: LucideIcons.shoppingBag, stampIcon: LucideIcons.shoppingBag,
      accent: Color(0xFF4338CA), accentSoft: Color(0xFFEEF2FF), visitNoun: 'purchase', visitNounPlural: 'purchases', itemsLabel: 'Products',
      tagline: 'Reward every purchase.',
      presets: [StampPreset(name: 'Shopper Card', total: 6, reward: '₹200 off next purchase')],
    ),
    'grocery_supermarket': IndustryTheme(
      slug: 'grocery_supermarket', label: 'Grocery', icon: LucideIcons.store, stampIcon: LucideIcons.shoppingBag,
      accent: Color(0xFF047857), accentSoft: Color(0xFFECFDF5), visitNoun: 'visit', visitNounPlural: 'visits', itemsLabel: 'Products',
      tagline: 'Everyday loyalty for everyday shopping.',
      presets: [StampPreset(name: 'Weekly Shopper', total: 8, reward: '5% off your next basket')],
    ),
    'salon_spa': IndustryTheme(
      slug: 'salon_spa', label: 'Salon & Spa', icon: LucideIcons.scissors, stampIcon: LucideIcons.scissors,
      accent: Color(0xFFBE185D), accentSoft: Color(0xFFFCE7F3), visitNoun: 'visit', visitNounPlural: 'visits', itemsLabel: 'Services',
      tagline: 'Keep clients coming back.',
      presets: [StampPreset(name: 'Haircut Card', total: 6, reward: 'Free haircut'), StampPreset(name: 'Spa Circle', total: 5, reward: 'Free head massage')],
    ),
    'fitness_gym': IndustryTheme(
      slug: 'fitness_gym', label: 'Fitness', icon: LucideIcons.dumbbell, stampIcon: LucideIcons.dumbbell,
      accent: Color(0xFF0369A1), accentSoft: Color(0xFFE0F2FE), visitNoun: 'session', visitNounPlural: 'sessions', itemsLabel: 'Plans & classes',
      tagline: 'Reward consistency.',
      presets: [StampPreset(name: 'Class Pass', total: 10, reward: 'Free class'), StampPreset(name: 'Streak Card', total: 12, reward: '1 week free')],
    ),
    'healthcare_clinic': IndustryTheme(
      slug: 'healthcare_clinic', label: 'Healthcare', icon: LucideIcons.heartPulse, stampIcon: LucideIcons.heartPulse,
      accent: Color(0xFF0E7490), accentSoft: Color(0xFFECFEFF), visitNoun: 'visit', visitNounPlural: 'visits', itemsLabel: 'Services',
      tagline: 'Care that remembers.',
      presets: [StampPreset(name: 'Wellness Card', total: 6, reward: 'Free consultation')],
    ),
    'fashion_apparel': IndustryTheme(
      slug: 'fashion_apparel', label: 'Fashion', icon: LucideIcons.shirt, stampIcon: LucideIcons.shirt,
      accent: Color(0xFF6D28D9), accentSoft: Color(0xFFF5F3FF), visitNoun: 'purchase', visitNounPlural: 'purchases', itemsLabel: 'Collection',
      tagline: 'Style that rewards.',
      presets: [StampPreset(name: 'Style Card', total: 5, reward: '15% off next outfit')],
    ),
    'electronics': IndustryTheme(
      slug: 'electronics', label: 'Electronics', icon: LucideIcons.cpu, stampIcon: LucideIcons.cpu,
      accent: Color(0xFF334155), accentSoft: Color(0xFFF1F5F9), visitNoun: 'purchase', visitNounPlural: 'purchases', itemsLabel: 'Products',
      tagline: 'Loyalty, upgraded.',
      presets: [StampPreset(name: 'Accessory Card', total: 5, reward: 'Free accessory')],
    ),
    'automotive': IndustryTheme(
      slug: 'automotive', label: 'Automotive', icon: LucideIcons.carFront, stampIcon: LucideIcons.carFront,
      accent: Color(0xFF334155), accentSoft: Color(0xFFF1F5F9), visitNoun: 'service', visitNounPlural: 'services', itemsLabel: 'Services',
      tagline: 'Keep them on the road, and coming back.',
      presets: [StampPreset(name: 'Service Card', total: 5, reward: 'Free oil change')],
    ),
    'car_wash': IndustryTheme(
      slug: 'car_wash', label: 'Car Wash', icon: LucideIcons.droplets, stampIcon: LucideIcons.droplets,
      accent: Color(0xFF0369A1), accentSoft: Color(0xFFE0F2FE), visitNoun: 'wash', visitNounPlural: 'washes', itemsLabel: 'Packages',
      tagline: 'Every wash counts.',
      presets: [StampPreset(name: 'Wash Club', total: 9, reward: 'Free wash')],
    ),
    'education': IndustryTheme(
      slug: 'education', label: 'Education', icon: LucideIcons.graduationCap, stampIcon: LucideIcons.bookOpen,
      accent: Color(0xFFA16207), accentSoft: Color(0xFFFEF9C3), visitNoun: 'class', visitNounPlural: 'classes', itemsLabel: 'Courses',
      tagline: 'Reward every lesson.',
      presets: [StampPreset(name: 'Attendance Card', total: 10, reward: 'Free class')],
    ),
    'real_estate': IndustryTheme(
      slug: 'real_estate', label: 'Real Estate', icon: LucideIcons.building2, stampIcon: LucideIcons.building2,
      accent: Color(0xFF334155), accentSoft: Color(0xFFF1F5F9), visitNoun: 'visit', visitNounPlural: 'visits', itemsLabel: 'Services',
      tagline: 'Referrals that pay off.',
      presets: [],
    ),
    'hotel_hospitality': IndustryTheme(
      slug: 'hotel_hospitality', label: 'Hotels', icon: LucideIcons.bed, stampIcon: LucideIcons.bed,
      accent: Color(0xFFC2410C), accentSoft: Color(0xFFFFF7ED), visitNoun: 'stay', visitNounPlural: 'stays', itemsLabel: 'Services',
      tagline: 'Welcome them back.',
      presets: [StampPreset(name: 'Stay Card', total: 5, reward: 'Free night')],
    ),
    'other': IndustryTheme(
      slug: 'other', label: 'Other', icon: LucideIcons.store, stampIcon: LucideIcons.star,
      accent: AppColors.blueDeep, accentSoft: Color(0xFFEFF6FF), visitNoun: 'visit', visitNounPlural: 'visits', itemsLabel: 'Products & services',
      tagline: 'Reward. Retain. Repeat.',
      presets: [StampPreset(name: 'Loyalty Card', total: 8, reward: 'Free reward')],
    ),
  };

  static List<IndustryTheme> get all => _all.values.toList();

  static IndustryTheme of(String? slug) => _all[slug] ?? _all['other']!;

  /// Lookup by the human label the public API returns on offers ("Salon & Spa").
  static IndustryTheme byLabel(String? label) {
    if (label == null) return _all['other']!;
    final l = label.trim().toLowerCase();
    for (final t in _all.values) {
      if (t.label.toLowerCase() == l) return t;
    }
    return _all['other']!;
  }
}
