import '../../core/utils/format.dart';

/// A business the customer belongs to, with their balance there.
class Membership {
  const Membership({
    required this.businessId,
    required this.name,
    this.logo,
    this.categoryLabel,
    required this.currency,
    required this.valuePerPoint,
    required this.points,
    required this.wallet,
    required this.totalSpent,
    required this.claimedPoints,
    this.joinedAt,
  });

  final int businessId;
  final String name;
  final String? logo;
  final String? categoryLabel;
  final String currency;
  final double valuePerPoint;
  final int points;
  final double wallet;
  final double totalSpent;
  final int claimedPoints;
  final DateTime? joinedAt;

  double get pointsValue => points * valuePerPoint;

  factory Membership.fromJson(Map<String, dynamic> j) => Membership(
        businessId: toInt(j['id']),
        name: toStr(j['name']) ?? 'Shop',
        logo: toStr(j['logo']),
        categoryLabel: toStr(j['category_label']),
        currency: toStr(j['currency']) ?? '₹',
        valuePerPoint: toDouble(j['value_per_point']) ?? 0,
        points: toInt(j['points']),
        wallet: toDouble(j['wallet']) ?? 0,
        totalSpent: toDouble(j['total_spent']) ?? 0,
        claimedPoints: toInt(j['claimed_points']),
        joinedAt: Fmt.parseDate(j['joined_at']),
      );
}

class ActivityItem {
  const ActivityItem({required this.id, required this.type, required this.title, this.amount, this.points, this.status, this.businessId, this.business, this.createdAt, this.validUntil});
  final String id;
  final String type; // purchase | earned | redeemed
  final String title;
  final double? amount;
  final int? points;
  final String? status;
  final int? businessId;
  final String? business;
  final DateTime? createdAt;
  final String? validUntil;

  factory ActivityItem.fromJson(Map<String, dynamic> j) => ActivityItem(
        id: toStr(j['id']) ?? '',
        type: toStr(j['type']) ?? 'purchase',
        title: toStr(j['title']) ?? '',
        amount: toDouble(j['amount']),
        points: j['points'] == null ? null : toInt(j['points']),
        status: toStr(j['status']),
        businessId: j['business_id'] == null ? null : toInt(j['business_id']),
        business: toStr(j['business']),
        createdAt: Fmt.parseDate(j['created_at']),
        validUntil: toStr(j['valid_until']),
      );
}

class CustomerStampCard {
  const CustomerStampCard({
    required this.id,
    required this.stampCardId,
    required this.name,
    required this.totalStamps,
    required this.filledStamps,
    required this.remaining,
    required this.status,
    this.finalReward,
    this.milestones = const [],
    this.milestonesClaimed = const [],
    this.businessId,
    this.businessName,
    this.businessLogo,
    this.cycleNumber = 1,
  });

  final int? id;
  final int stampCardId;
  final String name;
  final int totalStamps;
  final int filledStamps;
  final int remaining;
  final String status; // not_started | pending | active (complete) | claimed
  final String? finalReward;
  final List<Map<String, dynamic>> milestones;
  final List<Map<String, dynamic>> milestonesClaimed;
  final int? businessId;
  final String? businessName;
  final String? businessLogo;
  final int cycleNumber;

  bool get isComplete => status == 'active' || (totalStamps > 0 && filledStamps >= totalStamps && status != 'claimed');
  bool get isClaimed => status == 'claimed';
  double get progress => totalStamps == 0 ? 0 : (filledStamps / totalStamps).clamp(0, 1);

  factory CustomerStampCard.fromJson(Map<String, dynamic> j) {
    // Accepts both the mobile shape (flat) and CustomerStampCardResource (nested stamp_card).
    final card = j['stamp_card'] is Map ? mapOf(j['stamp_card']) : null;
    final b = j['business'] is Map ? mapOf(j['business']) : null;
    final total = toInt(j['total_stamps'] ?? card?['total_stamps']);
    final filled = toInt(j['filled_stamps']);
    return CustomerStampCard(
      id: j['id'] == null ? null : toInt(j['id']),
      stampCardId: toInt(j['stamp_card_id'] ?? card?['id']),
      name: toStr(j['name'] ?? card?['name']) ?? 'Stamp card',
      totalStamps: total,
      filledStamps: filled,
      remaining: j['remaining'] == null ? (total - filled).clamp(0, total) : toInt(j['remaining']),
      status: toStr(j['status']) ?? 'pending',
      finalReward: toStr(j['final_reward'] ?? card?['final_reward']),
      milestones: listOfMaps(j['milestones'] ?? card?['milestones']),
      milestonesClaimed: listOfMaps(j['milestones_claimed']),
      businessId: b == null ? null : toInt(b['id']),
      businessName: b == null ? null : toStr(b['name']),
      businessLogo: b == null ? null : toStr(b['logo']),
      cycleNumber: toInt(j['cycle_number'], 1),
    );
  }
}

class VoucherAssignment {
  const VoucherAssignment({
    required this.id,
    required this.uniqueId,
    required this.status,
    required this.isExpired,
    this.assignedAt,
    this.claimedAt,
    this.expiryDate,
    required this.voucherId,
    required this.title,
    required this.type,
    this.description,
    required this.rewardType,
    this.rewardValue,
    this.offerText1,
    this.offerText2,
    this.terms = const [],
    this.code,
    this.businessId,
    this.businessName,
    this.businessLogo,
  });

  final int id;
  final String uniqueId;
  final String status; // pending | claimed | expired
  final bool isExpired;
  final String? assignedAt;
  final String? claimedAt;
  final String? expiryDate;
  final int voucherId;
  final String title;
  final String type; // normal | scratch
  final String? description;
  final String rewardType; // percent | fixed | plain
  final double? rewardValue;
  final String? offerText1;
  final String? offerText2;
  final List<String> terms;
  final String? code;
  final int? businessId;
  final String? businessName;
  final String? businessLogo;

  bool get isScratch => type == 'scratch';
  bool get isPending => status == 'pending' && !isExpired;
  bool get isClaimed => status == 'claimed';

  String headline(String currency) {
    if (rewardType == 'percent' && rewardValue != null) return '${rewardValue! % 1 == 0 ? rewardValue!.toInt() : rewardValue}% OFF';
    if (rewardType == 'fixed' && rewardValue != null) return '${Fmt.money(rewardValue, currency: currency)} OFF';
    return offerText1 ?? title;
  }

  factory VoucherAssignment.fromJson(Map<String, dynamic> j) {
    final v = mapOf(j['voucher']);
    final b = j['business'] is Map ? mapOf(j['business']) : null;
    return VoucherAssignment(
      id: toInt(j['id']),
      uniqueId: toStr(j['unique_id']) ?? '',
      status: toStr(j['status']) ?? 'pending',
      isExpired: toBool(j['is_expired']),
      assignedAt: toStr(j['assigned_at']),
      claimedAt: toStr(j['claimed_at']),
      expiryDate: toStr(j['expiry_date']),
      voucherId: toInt(v['id']),
      title: toStr(v['title']) ?? 'Voucher',
      type: toStr(v['type']) ?? 'normal',
      description: toStr(v['description']),
      rewardType: toStr(v['reward_type']) ?? 'plain',
      rewardValue: toDouble(v['reward_value']),
      offerText1: toStr(v['offer_text_1']),
      offerText2: toStr(v['offer_text_2']),
      terms: (v['terms'] is List ? (v['terms'] as List) : const []).map((e) => e.toString()).toList(),
      code: toStr(v['code']),
      businessId: b == null ? null : toInt(b['id']),
      businessName: b == null ? null : toStr(b['name']),
      businessLogo: b == null ? null : toStr(b['logo']),
    );
  }
}

class CustomerHome {
  const CustomerHome({
    required this.totalPoints,
    required this.walletBalance,
    required this.businessCount,
    required this.activeVouchers,
    required this.scratchCards,
    this.stampCards = const [],
    this.businesses = const [],
    this.recentActivity = const [],
  });

  final int totalPoints;
  final double walletBalance;
  final int businessCount;
  final int activeVouchers;
  final int scratchCards;
  final List<CustomerStampCard> stampCards;
  final List<Membership> businesses;
  final List<ActivityItem> recentActivity;

  factory CustomerHome.fromJson(Map<String, dynamic> j) => CustomerHome(
        totalPoints: toInt(j['total_points']),
        walletBalance: toDouble(j['wallet_balance']) ?? 0,
        businessCount: toInt(j['business_count']),
        activeVouchers: toInt(j['active_vouchers']),
        scratchCards: toInt(j['scratch_cards']),
        stampCards: listOfMaps(j['stamp_cards']).map(CustomerStampCard.fromJson).toList(),
        businesses: listOfMaps(j['businesses']).map(Membership.fromJson).toList(),
        recentActivity: listOfMaps(j['recent_activity']).map(ActivityItem.fromJson).toList(),
      );
}
