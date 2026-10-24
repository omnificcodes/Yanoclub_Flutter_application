import 'package:flutter_test/flutter_test.dart';
import 'package:yanoclub_flutter/shared/models/loyalty.dart';
import 'package:yanoclub_flutter/shared/models/session.dart';
import 'package:yanoclub_flutter/shared/models/shop.dart';

void main() {
  group('AppSession', () {
    test('merchant session is server-decided', () {
      final s = AppSession.fromJson({
        'user': {'id': 339, 'name': 'Lakshmy', 'phone': '8304095414', 'country_code': '91'},
        'role': 'merchant',
        'is_merchant': true,
        'is_customer': false,
        'customer': null,
        'merchant': {'business_id': 51, 'business_key': 'AIXCKEYQ', 'business_name': 'LAXMYY Boutique', 'currency': '₹', 'value_per_point': 3, 'staff_role': 'owner', 'permissions': ['record_sale', 'manage_rewards']},
      });
      expect(s.isMerchant, isTrue);
      expect(s.merchant!.businessKey, 'AIXCKEYQ');
      expect(s.merchant!.isOwner, isTrue);
      expect(s.merchant!.can('manage_rewards'), isTrue);
      expect(s.merchant!.can('delete_everything'), isFalse);
      expect(s.displayPhone, '+91 8304095414');
    });

    test('customer session has no merchant context', () {
      final s = AppSession.fromJson({
        'user': {'id': 502, 'name': 'Anagha'},
        'role': 'customer',
        'is_merchant': false,
        'is_customer': true,
        'customer': {'id': 402, 'total_points': 100},
        'merchant': null,
      });
      expect(s.isMerchant, isFalse);
      expect(s.customerId, 402);
      expect(s.totalPoints, 100);
      expect(s.merchant, isNull);
    });
  });

  group('Shop', () {
    test('parses discovery card and picks headline rule', () {
      final shop = Shop.fromJson({
        'id': 1, 'name': 'Near Cafe', 'currency': '₹', 'distance_km': 0.42, 'latitude': 8.5, 'longitude': 76.9,
        'earn_rules': [
          {'name': 'Register Bonus', 'reward_type': 'fixed', 'reward_value': 100, 'min_purchase_amount': 0},
          {'name': 'Above This Amount', 'reward_type': 'fixed', 'reward_value': 50, 'min_purchase_amount': 1000},
          {'name': 'Any Amount', 'reward_type': 'percentage', 'reward_value': 10, 'min_purchase_amount': 0, 'points_validity': 90},
        ],
        'stamp_cards': 1, 'offers': 2,
      });
      expect(shop.hasLocation, isTrue);
      expect(shop.distanceKm, 0.42);
      expect(shop.headlineRule!.name, 'Any Amount');
      expect(shop.headlineRule!.describe('₹'), '10% back in points on every bill');
      expect(shop.earnRules[1].describe('₹'), '50 points on bills over ₹1,000');
      expect(shop.earnRules[0].describe('₹'), '100 welcome points when you join');
    });

    test('missing coordinates do not crash', () {
      final shop = Shop.fromJson({'id': 2, 'name': 'Bakery', 'currency': '₹'});
      expect(shop.hasLocation, isFalse);
      expect(shop.distanceKm, isNull);
      expect(shop.headlineRule, isNull);
    });

    test('merchant cards default to yanoclub/verified; directory cards parse source, contact and register link', () {
      final merchant = Shop.fromJson({'id': 1, 'name': 'Near Cafe', 'currency': '₹'});
      expect(merchant.source, 'yanoclub');
      expect(merchant.isVerified, isTrue);
      expect(merchant.isDirectory, isFalse);

      final listing = Shop.fromJson({
        'id': 9, 'source': 'osm', 'is_verified': false, 'name': 'Chaya Kada', 'slug': null, 'currency': '₹',
        'phone': '+91 471 2345678', 'website': 'https://chaya.example', 'opening_hours': 'Mo-Su 07:00-21:00',
        'register_url': 'https://yanoclub.com/account-register?listing=9', 'latitude': 8.525, 'longitude': 76.937,
      });
      expect(listing.isDirectory, isTrue);
      expect(listing.isVerified, isFalse);
      expect(listing.slug, isNull);
      expect(listing.phone, '+91 471 2345678');
      expect(listing.openingHours, 'Mo-Su 07:00-21:00');
      expect(listing.registerUrl, contains('listing=9'));
      expect(listing.headlineRule, isNull);
      expect(listing.copyWith(distanceKm: 0.5).isDirectory, isTrue, reason: 'copyWith keeps the source');
    });
  });

  group('CustomerStampCard', () {
    test('mobile shape', () {
      final c = CustomerStampCard.fromJson({'id': 1, 'stamp_card_id': 9, 'name': 'Coffee', 'total_stamps': 8, 'filled_stamps': 3, 'remaining': 5, 'status': 'pending', 'milestones': [], 'business': {'id': 1, 'name': 'Cafe'}});
      expect(c.remaining, 5);
      expect(c.isComplete, isFalse);
      expect(c.progress, closeTo(0.375, 0.001));
      expect(c.businessName, 'Cafe');
    });
    test('CustomerStampCardResource shape (nested stamp_card)', () {
      final c = CustomerStampCard.fromJson({'id': null, 'filled_stamps': 8, 'status': 'active', 'stamp_card': {'id': 9, 'name': 'Coffee', 'total_stamps': 8, 'final_reward': 'Free latte', 'milestones': [{'id': 1, 'count': 4, 'reward': 'Cookie'}]}});
      expect(c.stampCardId, 9);
      expect(c.isComplete, isTrue);
      expect(c.remaining, 0);
      expect(c.milestones.single['reward'], 'Cookie');
    });
    test('claimed card is not complete', () {
      final c = CustomerStampCard.fromJson({'stamp_card_id': 9, 'name': 'x', 'total_stamps': 4, 'filled_stamps': 4, 'status': 'claimed'});
      expect(c.isClaimed, isTrue);
      expect(c.isComplete, isFalse);
    });
  });

  group('VoucherAssignment', () {
    final base = {'id': 1, 'unique_id': 'VA-AAAA0001', 'status': 'pending', 'is_expired': false, 'voucher': {'id': 1, 'title': 'Scratch & win', 'type': 'scratch', 'reward_type': 'percent', 'reward_value': 10, 'code': null}};
    test('pending scratch card hides the code until revealed', () {
      final v = VoucherAssignment.fromJson(base);
      expect(v.isScratch, isTrue);
      expect(v.isPending, isTrue);
      expect(v.code, isNull);
      expect(v.headline('₹'), '10% OFF');
    });
    test('expired pending is not pending', () {
      final v = VoucherAssignment.fromJson({...base, 'is_expired': true, 'status': 'expired'});
      expect(v.isPending, isFalse);
    });
    test('fixed value headline uses currency', () {
      final v = VoucherAssignment.fromJson({...base, 'voucher': {...(base['voucher'] as Map), 'reward_type': 'fixed', 'reward_value': 150}});
      expect(v.headline('₹'), '₹150 OFF');
    });
  });
}
