import '../../core/utils/format.dart';

class EarnRule {
  const EarnRule({required this.name, required this.rewardType, required this.rewardValue, required this.minPurchase, this.pointsValidity});
  final String name;
  final String rewardType; // percentage | fixed
  final double rewardValue;
  final double minPurchase;
  final int? pointsValidity;

  bool get isPercentage => rewardType == 'percentage';
  bool get isRegisterBonus => name == 'Register Bonus';

  /// "10%" or "50 pts": the headline number for a stat tile.
  String describeShort() => isPercentage ? '${rewardValue % 1 == 0 ? rewardValue.toInt() : rewardValue}%' : '${Fmt.points(rewardValue)} pts';

  /// "10% back in points on every bill", "50 points on bills over ₹1,000"
  String describe(String currency) {
    final value = isPercentage ? '${rewardValue % 1 == 0 ? rewardValue.toInt() : rewardValue}% back in points' : '${Fmt.points(rewardValue)} points';
    if (isRegisterBonus) return '${Fmt.points(rewardValue)} welcome points when you join';
    if (minPurchase > 0) return '$value on bills over ${Fmt.money(minPurchase, currency: currency)}';
    return '$value on every bill';
  }

  factory EarnRule.fromJson(Map<String, dynamic> j) => EarnRule(
    name: toStr(j['name']) ?? '',
    rewardType: toStr(j['reward_type']) ?? 'fixed',
    rewardValue: toDouble(j['reward_value']) ?? 0,
    minPurchase: toDouble(j['min_purchase_amount']) ?? 0,
    pointsValidity: j['points_validity'] == null ? null : toInt(j['points_validity']),
  );
}

class Shop {
  const Shop({
    required this.id,
    required this.name,
    this.slug,
    this.category,
    this.categoryLabel,
    this.subtitle,
    this.logo,
    this.cover,
    this.address,
    this.latitude,
    this.longitude,
    this.distanceKm,
    required this.currency,
    this.earnRules = const [],
    this.stampCards = 0,
    this.offers = 0,
    this.source = 'yanoclub',
    this.isVerified = true,
    this.phone,
    this.website,
    this.openingHours,
    this.registerUrl,
  });

  final int id;
  final String name;

  /// 'yanoclub' = registered merchant; 'osm' = OpenStreetMap directory listing that is not on
  /// YanoClub yet (no rewards, no logo, opens the directory page instead of the shop page).
  final String source;
  final bool isVerified;
  final String? phone;
  final String? website;
  final String? openingHours;
  final String? registerUrl;

  bool get isDirectory => source == 'osm';

  final String? slug;
  final String? category;
  final String? categoryLabel;
  final String? subtitle;
  final String? logo;
  final String? cover;
  final String? address;
  final double? latitude;
  final double? longitude;
  final double? distanceKm;
  final String currency;
  final List<EarnRule> earnRules;
  final int stampCards;
  final int offers;

  bool get hasLocation => latitude != null && longitude != null;

  /// The single most compelling earn rule to show on a card.
  EarnRule? get headlineRule {
    final purchase = earnRules.where((r) => !r.isRegisterBonus).toList();
    if (purchase.isEmpty) return earnRules.isEmpty ? null : earnRules.first;
    purchase.sort((a, b) => a.minPurchase.compareTo(b.minPurchase));
    return purchase.first;
  }

  factory Shop.fromJson(Map<String, dynamic> j) => Shop(
    id: toInt(j['id']),
    name: toStr(j['name']) ?? 'Shop',
    slug: toStr(j['slug']),
    category: toStr(j['category']),
    categoryLabel: toStr(j['category_label']),
    subtitle: toStr(j['subtitle']),
    logo: toStr(j['logo']),
    cover: toStr(j['cover']),
    address: toStr(j['address']),
    latitude: toDouble(j['latitude']),
    longitude: toDouble(j['longitude']),
    distanceKm: toDouble(j['distance_km']),
    currency: toStr(j['currency']) ?? '₹',
    earnRules: listOfMaps(j['earn_rules']).map(EarnRule.fromJson).toList(),
    stampCards: toInt(j['stamp_cards']),
    offers: toInt(j['offers']),
    source: toStr(j['source']) ?? 'yanoclub',
    isVerified: j['is_verified'] is bool ? j['is_verified'] as bool : (toStr(j['source']) ?? 'yanoclub') == 'yanoclub',
    phone: toStr(j['phone']),
    website: toStr(j['website']),
    openingHours: toStr(j['opening_hours']),
    registerUrl: toStr(j['register_url']),
  );

  Shop copyWith({double? distanceKm}) => Shop(
    id: id,
    name: name,
    slug: slug,
    category: category,
    categoryLabel: categoryLabel,
    subtitle: subtitle,
    logo: logo,
    cover: cover,
    address: address,
    latitude: latitude,
    longitude: longitude,
    distanceKm: distanceKm ?? this.distanceKm,
    currency: currency,
    earnRules: earnRules,
    stampCards: stampCards,
    offers: offers,
    source: source,
    isVerified: isVerified,
    phone: phone,
    website: website,
    openingHours: openingHours,
    registerUrl: registerUrl,
  );
}

class StampCardTemplate {
  const StampCardTemplate({required this.id, required this.name, required this.totalStamps, this.finalReward, this.milestones = const []});
  final int id;
  final String name;
  final int totalStamps;
  final String? finalReward;
  final List<Milestone> milestones;

  factory StampCardTemplate.fromJson(Map<String, dynamic> j) => StampCardTemplate(
    id: toInt(j['id']),
    name: toStr(j['name']) ?? 'Stamp card',
    totalStamps: toInt(j['total_stamps']),
    finalReward: toStr(j['final_reward']),
    milestones: listOfMaps(j['milestones']).map(Milestone.fromJson).toList(),
  );
}

class Milestone {
  const Milestone({required this.id, required this.count, required this.reward});
  final int id;
  final int count;
  final String reward;
  factory Milestone.fromJson(Map<String, dynamic> j) => Milestone(id: toInt(j['id']), count: toInt(j['count']), reward: toStr(j['reward']) ?? toStr(j['reward_text']) ?? '');
}

class CatalogReward {
  const CatalogReward({required this.id, required this.name, this.type, this.description, required this.requiredPoints, required this.requiredVisits, this.image, this.price = 0, this.orderButton});
  final int id;
  final String name;
  final String? type;
  final String? description;
  final int requiredPoints;
  final int requiredVisits;
  final String? image;

  /// Selling price (Nov 2026). 0 for reward-only items and older servers.
  final double price;

  /// "Book now", "Add to basket"… when the item can be ordered online; null otherwise.
  final String? orderButton;
  bool get visitBased => requiredVisits > 0;
  bool get orderable => orderButton != null && orderButton!.isNotEmpty;

  /// Something customers redeem with points or visits (not just a priced item).
  bool get redeemable => requiredPoints > 0 || requiredVisits > 0;

  factory CatalogReward.fromJson(Map<String, dynamic> j) => CatalogReward(
    id: toInt(j['id']),
    name: toStr(j['name']) ?? '',
    type: toStr(j['type']),
    description: toStr(j['description']),
    requiredPoints: toInt(j['required_points']),
    requiredVisits: toInt(j['required_visits']),
    image: toStr(j['image']),
    price: toDouble(j['price']) ?? 0,
    orderButton: toStr(j['order_button']),
  );
}

class ShopDetail {
  const ShopDetail({
    required this.shop,
    this.bio,
    this.contactPhone,
    this.website,
    this.instagram,
    this.facebook,
    this.googleMapLink,
    this.googleReviewLink,
    required this.pointValue,
    required this.valuePerPoint,
    required this.minimumRedeemPoints,
    required this.googleReviewPoint,
    this.stampCards = const [],
    this.offers = const [],
    this.cashbacks = const [],
    this.coupons = const [],
    this.giftCards = const [],
    this.catalog = const [],
    this.referral,
    this.tagline,
    this.whatsapp,
    this.establishedYear,
    this.amenities = const [],
    this.gallery = const [],
    this.openingHours,
    this.openNow,
    this.shopTabLabel,
    this.orderingEnabled = false,
    this.orderButton,
    this.orderUrl,
  });

  final Shop shop;
  final String? bio;
  final String? contactPhone;
  final String? website;
  final String? instagram;
  final String? facebook;
  final String? googleMapLink;
  final String? googleReviewLink;
  final double pointValue;
  final double valuePerPoint;
  final int minimumRedeemPoints;
  final double googleReviewPoint;
  final List<StampCardTemplate> stampCards;
  final List<Offer> offers;
  final List<Map<String, dynamic>> cashbacks;
  final List<Map<String, dynamic>> coupons;
  final List<Map<String, dynamic>> giftCards;
  final List<CatalogReward> catalog;
  final Map<String, dynamic>? referral;

  // Shop page details (Nov 2026). Null/empty when the merchant never filled them in.
  final String? tagline;
  final String? whatsapp;
  final int? establishedYear;
  final List<String> amenities;
  final List<String> gallery;
  final List<OpeningDay>? openingHours;
  final bool? openNow;

  // Online orders (Nov 2026). Off on older servers and for shops that have not enabled it.
  /// What the shop calls its products/services ("Menu", "Rooms", "Classes"…).
  final String? shopTabLabel;
  final bool orderingEnabled;

  /// "Order online", "Book online"…
  final String? orderButton;

  /// The shop's public order page.
  final String? orderUrl;

  bool get canOrder => orderingEnabled && orderUrl != null && orderUrl!.isNotEmpty;
  List<CatalogReward> get orderableItems => catalog.where((c) => c.orderable).toList();

  /// Today's row, matching the server's India-time day.
  OpeningDay? get hoursToday {
    final days = openingHours;
    if (days == null) return null;
    final key = const ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'][DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30)).weekday - 1];
    for (final d in days) {
      if (d.day == key) return d;
    }
    return null;
  }

  factory ShopDetail.fromJson(Map<String, dynamic> j) => ShopDetail(
    shop: Shop.fromJson(j),
    bio: toStr(j['bio']),
    contactPhone: toStr(j['contact_phone']),
    website: toStr(j['website']),
    instagram: toStr(j['instagram']),
    facebook: toStr(j['facebook']),
    googleMapLink: toStr(j['google_map_link']),
    googleReviewLink: toStr(j['google_review_link']),
    pointValue: toDouble(j['point_value']) ?? 1,
    valuePerPoint: toDouble(j['value_per_point']) ?? 0,
    minimumRedeemPoints: toInt(j['minimum_redeem_points']),
    googleReviewPoint: toDouble(j['google_review_point']) ?? 0,
    stampCards: listOfMaps(j['stamp_card_list']).map(StampCardTemplate.fromJson).toList(),
    offers: listOfMaps(j['offer_list']).map(Offer.fromJson).toList(),
    cashbacks: listOfMaps(j['cashbacks']),
    coupons: listOfMaps(j['coupons']),
    giftCards: listOfMaps(j['gift_cards']),
    catalog: listOfMaps(j['rewards_catalog']).map(CatalogReward.fromJson).toList(),
    referral: j['referral'] is Map ? mapOf(j['referral']) : null,
    tagline: toStr(j['tagline']),
    whatsapp: toStr(j['whatsapp']),
    establishedYear: j['established_year'] == null ? null : toInt(j['established_year']),
    amenities: j['amenities'] is List ? (j['amenities'] as List).map((e) => e.toString()).toList() : const [],
    gallery: j['gallery'] is List ? (j['gallery'] as List).map((e) => e.toString()).where((e) => e.isNotEmpty).toList() : const [],
    openingHours: j['opening_hours'] is List ? listOfMaps(j['opening_hours']).map(OpeningDay.fromJson).toList() : null,
    openNow: j['open_now'] is bool ? j['open_now'] as bool : null,
    shopTabLabel: toStr(j['shop_tab_label']),
    orderingEnabled: toBool(mapOf(j['ordering'])['enabled']),
    orderButton: toStr(mapOf(j['ordering'])['button']),
    orderUrl: toStr(mapOf(j['ordering'])['url']),
  );
}

/// One row of a shop's weekly opening hours.
class OpeningDay {
  const OpeningDay({required this.day, required this.label, required this.closed, this.open, this.close});
  final String day; // mon..sun
  final String label;
  final bool closed;
  final String? open; // HH:mm
  final String? close;

  /// "9 AM – 9:30 PM" or "Closed".
  String get text => closed || open == null || close == null ? 'Closed' : '${fmtTime(open!)} – ${fmtTime(close!)}';

  /// "09:30" -> "9:30 AM".
  static String fmtTime(String hhmm) {
    final parts = hhmm.split(':');
    final h = int.tryParse(parts[0]) ?? 0;
    final m = parts.length > 1 ? parts[1] : '00';
    final suffix = h >= 12 ? 'PM' : 'AM';
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return m == '00' ? '$h12 $suffix' : '$h12:$m $suffix';
  }

  factory OpeningDay.fromJson(Map<String, dynamic> j) =>
      OpeningDay(day: toStr(j['day']) ?? '', label: toStr(j['label']) ?? '', closed: j['closed'] == true, open: toStr(j['open']), close: toStr(j['close']));
}

class Offer {
  const Offer({
    required this.id,
    required this.title,
    this.description,
    this.image,
    this.categoryId,
    this.createdAt,
    this.businessId,
    this.businessName,
    this.businessLogo,
    this.currency,
    this.businessCategoryLabel,
  });
  final int id;
  final String title;
  final String? description;
  final String? image;
  final int? categoryId;
  final DateTime? createdAt;
  final int? businessId;
  final String? businessName;
  final String? businessLogo;
  final String? currency;
  final String? businessCategoryLabel;

  factory Offer.fromJson(Map<String, dynamic> j) {
    final b = j['business'] is Map ? mapOf(j['business']) : null;
    return Offer(
      id: toInt(j['id']),
      title: toStr(j['title']) ?? 'Offer',
      description: toStr(j['description']),
      image: toStr(j['image']),
      categoryId: j['category_id'] == null ? null : toInt(j['category_id']),
      createdAt: Fmt.parseDate(j['created_at']),
      businessId: b == null ? null : toInt(b['id']),
      businessName: b == null ? null : toStr(b['name']),
      businessLogo: b == null ? null : toStr(b['logo']),
      currency: b == null ? null : toStr(b['currency']),
      businessCategoryLabel: b == null ? null : toStr(b['category_label']),
    );
  }
}

class ShopCategory {
  const ShopCategory({required this.slug, required this.label, required this.shops});
  final String slug;
  final String label;
  final int shops;
  factory ShopCategory.fromJson(Map<String, dynamic> j) => ShopCategory(slug: toStr(j['slug']) ?? '', label: toStr(j['label']) ?? '', shops: toInt(j['shops']));
}

class OfferCategory {
  const OfferCategory({required this.id, required this.name, this.image, this.offers});
  final int id;
  final String name;
  final String? image;

  /// Visible offers in this category. Null when the server predates the count.
  final int? offers;

  /// Worth showing as a filter: has offers, or the server did not say.
  bool get hasOffers => offers == null || offers! > 0;

  factory OfferCategory.fromJson(Map<String, dynamic> j) =>
      OfferCategory(id: toInt(j['id']), name: toStr(j['name']) ?? '', image: toStr(j['image']), offers: j.containsKey('offers') ? toInt(j['offers']) : null);
}

class Paged<T> {
  const Paged({required this.items, required this.page, required this.lastPage, required this.total});
  final List<T> items;
  final int page;
  final int lastPage;
  final int total;
  bool get hasMore => page < lastPage;
}

/// Admin-managed promo image on the customer home screen. Display only.
class AdBanner {
  const AdBanner({required this.id, required this.image, this.title, this.link});
  final int id;
  final String image;
  final String? title;
  final String? link;

  factory AdBanner.fromJson(Map<String, dynamic> j) => AdBanner(id: toInt(j['id']), image: toStr(j['image']) ?? '', title: toStr(j['title']), link: toStr(j['link']));
}
