import '../../core/utils/format.dart';

/// Trusted session payload from GET /api/mobile/me. The role here is decided
/// by the server from the user's Spatie roles and business links; the app
/// never promotes itself to merchant from local state.
class AppSession {
  const AppSession({
    required this.userId,
    required this.name,
    this.email,
    this.phone,
    this.countryCode,
    this.avatar,
    required this.role,
    required this.isMerchant,
    required this.isCustomer,
    this.customerId,
    this.totalPoints = 0,
    this.merchant,
  });

  final int userId;
  final String name;
  final String? email;
  final String? phone;
  final String? countryCode;
  final String? avatar;
  final String role; // 'customer' | 'merchant'
  final bool isMerchant;
  final bool isCustomer;
  final int? customerId;
  final int totalPoints;
  final MerchantContext? merchant;

  String get displayPhone => phone == null ? '' : '+${countryCode ?? ''} $phone';

  factory AppSession.fromJson(Map<String, dynamic> j) {
    final user = mapOf(j['user']);
    final customer = j['customer'] is Map ? mapOf(j['customer']) : null;
    final merchant = j['merchant'] is Map ? MerchantContext.fromJson(mapOf(j['merchant'])) : null;
    return AppSession(
      userId: toInt(user['id']),
      name: toStr(user['name']) ?? 'YanoClub member',
      email: toStr(user['email']),
      phone: toStr(user['phone']),
      countryCode: toStr(user['country_code'])?.replaceAll('+', ''),
      avatar: toStr(user['avatar']),
      role: toStr(j['role']) ?? 'customer',
      isMerchant: toBool(j['is_merchant']),
      isCustomer: toBool(j['is_customer']),
      customerId: customer == null ? null : toInt(customer['id']),
      totalPoints: customer == null ? 0 : toInt(customer['total_points']),
      merchant: merchant,
    );
  }

  AppSession copyWith({String? name, String? email, String? avatar, int? totalPoints}) => AppSession(
        userId: userId,
        name: name ?? this.name,
        email: email ?? this.email,
        phone: phone,
        countryCode: countryCode,
        avatar: avatar ?? this.avatar,
        role: role,
        isMerchant: isMerchant,
        isCustomer: isCustomer,
        customerId: customerId,
        totalPoints: totalPoints ?? this.totalPoints,
        merchant: merchant,
      );
}

class MerchantContext {
  const MerchantContext({
    required this.businessId,
    required this.businessKey,
    required this.businessName,
    this.logo,
    required this.currency,
    required this.valuePerPoint,
    required this.staffRole,
    required this.permissions,
    this.category,
    this.categoryLabel,
  });

  /// Industry slug (restaurant_cafe, salon_spa…) driving in-app personalisation.
  final String? category;
  final String? categoryLabel;

  final int businessId;
  final String businessKey;
  final String businessName;
  final String? logo;
  final String currency;
  final double valuePerPoint;
  final String staffRole; // owner | staff
  final List<String> permissions;

  bool get isOwner => staffRole == 'owner';
  bool can(String permission) => permissions.contains(permission);

  factory MerchantContext.fromJson(Map<String, dynamic> j) => MerchantContext(
        businessId: toInt(j['business_id']),
        businessKey: toStr(j['business_key']) ?? '',
        businessName: toStr(j['business_name']) ?? 'My shop',
        logo: toStr(j['logo']),
        currency: toStr(j['currency']) ?? '₹',
        valuePerPoint: toDouble(j['value_per_point']) ?? 0,
        staffRole: toStr(j['staff_role']) ?? 'staff',
        permissions: (j['permissions'] as List? ?? const []).map((e) => e.toString()).toList(),
        category: toStr(j['category']),
        categoryLabel: toStr(j['category_label']),
      );
}
