import '../../core/network/api_client.dart';
import '../../core/utils/format.dart';
import '../models/loyalty.dart';
import '../models/shop_order.dart';

class CustomerQr {
  const CustomerQr({required this.token, required this.expiresAt});
  final String token;
  final DateTime expiresAt;
  bool get isFresh => expiresAt.isAfter(DateTime.now().add(const Duration(minutes: 5)));
}

class RevealedVoucher {
  const RevealedVoucher({required this.assignmentId, required this.uniqueId, this.code, required this.title, this.rewardType, this.rewardValue, this.offerText1, this.offerText2, this.terms = const [], this.expiryDate, this.secureUrl, this.businessName});
  final int assignmentId;
  final String uniqueId;
  final String? code;
  final String title;
  final String? rewardType;
  final double? rewardValue;
  final String? offerText1;
  final String? offerText2;
  final List<String> terms;
  final String? expiryDate;
  final String? secureUrl;
  final String? businessName;

  factory RevealedVoucher.fromJson(Map<String, dynamic> j) => RevealedVoucher(
        assignmentId: toInt(j['assignment_id']),
        uniqueId: toStr(j['unique_id']) ?? '',
        code: toStr(j['code']),
        title: toStr(j['title']) ?? 'Voucher',
        rewardType: toStr(j['reward_type']),
        rewardValue: toDouble(j['reward_value']),
        offerText1: toStr(j['offer_text_1']),
        offerText2: toStr(j['offer_text_2']),
        terms: (j['terms'] is List ? j['terms'] as List : const []).map((e) => e.toString()).toList(),
        expiryDate: toStr(j['expiry_date']),
        secureUrl: toStr(j['secure_url']),
        businessName: toStr(mapOf(j['business'])['name']),
      );
}

/// Per-business page for a signed-in customer (GET /api/customer/business_detail/{id}).
class MembershipDetail {
  const MembershipDetail({required this.enrolled, required this.points, required this.wallet, required this.claimed, this.stampCards = const [], this.rewards = const [], this.claims = const [], this.activeCashbacks = const []});
  final bool enrolled;
  final int points;
  final double wallet;
  final int claimed;
  final List<CustomerStampCard> stampCards;
  final List<Map<String, dynamic>> rewards;
  final List<Map<String, dynamic>> claims;
  final List<Map<String, dynamic>> activeCashbacks;

  factory MembershipDetail.fromJson(Map<String, dynamic> d) {
    final ctb = d['customer_to_business'] is Map ? mapOf(d['customer_to_business']) : null;
    final cards = listOfMaps(d['stampcards']).map((c) {
      final progress = listOfMaps(c['customer_progress']);
      final p = progress.isEmpty ? <String, dynamic>{} : progress.first;
      return CustomerStampCard.fromJson({
        'id': p['id'],
        'stamp_card_id': c['id'],
        'name': c['name'],
        'total_stamps': c['total_stamps'],
        'filled_stamps': p['filled_stamps'] ?? 0,
        'status': p['status'] ?? 'not_started',
        'final_reward': c['final_reward'],
        'milestones': listOfMaps(c['milestones']).map((m) => {'id': m['id'], 'count': m['count'], 'reward': m['reward_text']}).toList(),
        'milestones_claimed': p['milestones_claimed'] ?? const [],
        'cycle_number': p['cycle_number'] ?? 1,
      });
    }).toList();
    return MembershipDetail(
      enrolled: toBool(d['enrolled']),
      points: ctb == null ? 0 : toInt(ctb['total_rewards']),
      wallet: ctb == null ? 0 : (toDouble(ctb['total_wallet']) ?? 0),
      claimed: ctb == null ? 0 : toInt(ctb['claimed_rewards']),
      stampCards: cards,
      rewards: listOfMaps(d['rewards']),
      claims: listOfMaps(d['claims']),
      activeCashbacks: listOfMaps(mapOf(d['all_rewards'])['cashbacks']),
    );
  }
}

class CustomerRepository {
  CustomerRepository(this._api);
  final ApiClient _api;

  Future<CustomerHome> home() async => CustomerHome.fromJson(mapOf((await _api.get('/mobile/customer/home'))['data']));

  Future<CustomerQr> qr() async {
    final d = mapOf((await _api.get('/mobile/customer/qr'))['data']);
    return CustomerQr(token: toStr(d['token']) ?? '', expiresAt: Fmt.parseDate(d['expires_at']) ?? DateTime.now());
  }

  Future<List<ActivityItem>> activity({int limit = 50, int? businessId}) async {
    final r = await _api.get('/mobile/customer/activity', query: {'limit': limit, if (businessId != null) 'business_id': businessId});
    return listOfMaps(r['data']).map(ActivityItem.fromJson).toList();
  }

  Future<List<CustomerStampCard>> stampCards() async =>
      listOfMaps((await _api.get('/mobile/customer/stamp-cards'))['data']).map(CustomerStampCard.fromJson).toList();

  Future<List<VoucherAssignment>> vouchers() async =>
      listOfMaps((await _api.get('/customer/vouchers'))['data']).map(VoucherAssignment.fromJson).toList();

  Future<RevealedVoucher> reveal(int assignmentId) async =>
      RevealedVoucher.fromJson(mapOf((await _api.post('/mobile/customer/vouchers/$assignmentId/reveal'))['data']));

  Future<MembershipDetail> membership(int businessId) async =>
      MembershipDetail.fromJson(mapOf((await _api.get('/customer/business_detail/$businessId'))['data']));

  Future<Map<String, dynamic>> profile() async => mapOf((await _api.get('/customer/profile'))['data']);

  // ── Online orders and bookings ───────────────────────────────────────────

  /// Orders and bookings this customer placed on shops' pages, newest first.
  Future<List<CustomerOrder>> orders() async =>
      listOfMaps((await _api.get('/mobile/customer/orders'))['data']).map(CustomerOrder.fromJson).toList();

  /// The shop's order page, signed in as this customer so the order earns points.
  Future<String?> orderLink(int businessId) async =>
      toStr(mapOf((await _api.post('/mobile/customer/order-link', data: {'business_id': businessId}))['data'])['url']);
}
