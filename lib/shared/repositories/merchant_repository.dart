import 'package:dio/dio.dart';

import '../../core/network/api_client.dart';
import '../../core/utils/format.dart';
import '../models/activity.dart';
import '../models/credits.dart';
import '../models/loyalty.dart';
import '../models/payment.dart';
import '../models/shop.dart';
import '../models/shop_order.dart';

export '../models/activity.dart';
export '../models/payment.dart';

/// A customer as the counter sees them (per-business balance).
class PosCustomer {
  const PosCustomer({required this.id, required this.name, this.phone, this.countryCode, this.email, required this.points, required this.claimedPoints, required this.wallet, required this.totalSpent, this.visits, this.newlyLinked = false});

  /// A walk-in with no account: the bill is recorded for takings, nothing else (no points,
  /// stamps, cashback, vouchers or messages). Never sent to the server as a customer.
  static const guest = PosCustomer(id: 0, name: 'Guest', points: 0, claimedPoints: 0, wallet: 0, totalSpent: 0);
  bool get isGuest => id == 0;
  final int id;
  final String name;
  final String? phone;
  final String? countryCode;
  final String? email;
  final int points;
  final int claimedPoints;
  final double wallet;
  final double totalSpent;
  /// Null when the payload did not carry a visit count (customer list).
  final int? visits;
  final bool newlyLinked;

  String get visitsText => visits == null ? 'visits unknown' : Fmt.plural(visits!, 'visit');

  /// The shape [PosCustomer.fromJson] reads, for a bill held on this phone.
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'total_rewards': points,
        'claimed_rewards': claimedPoints,
        'total_wallet': wallet,
        'total_spent': totalSpent,
        if (visits != null) 'total_visits': visits,
        'user': {'phone': phone, 'country_code': countryCode, 'email': email},
      };

  factory PosCustomer.fromJson(Map<String, dynamic> j) {
    final u = mapOf(j['user']);
    return PosCustomer(
      id: toInt(j['id']),
      name: toStr(j['name']) ?? toStr(u['name']) ?? 'Customer',
      phone: toStr(u['phone']),
      countryCode: toStr(u['country_code'])?.replaceAll('+', ''),
      email: toStr(u['email']),
      points: toInt(j['total_rewards']),
      claimedPoints: toInt(j['claimed_rewards']),
      wallet: toDouble(j['total_wallet']) ?? 0,
      totalSpent: toDouble(j['total_spent']) ?? 0,
      visits: j['total_visits'] == null ? null : toInt(j['total_visits']),
      newlyLinked: toBool(j['newly_linked']),
    );
  }
}

class RewardPreview {
  const RewardPreview({required this.amount, required this.points, required this.currency, required this.valuePerPoint, required this.pointsValue, this.rules = const []});
  final double amount;
  final int points;
  final String currency;
  final double valuePerPoint;
  final double pointsValue;
  final List<Map<String, dynamic>> rules;

  factory RewardPreview.fromJson(Map<String, dynamic> j) => RewardPreview(
        amount: toDouble(j['amount']) ?? 0,
        points: toInt(j['points']),
        currency: toStr(j['currency']) ?? '₹',
        valuePerPoint: toDouble(j['value_per_point']) ?? 0,
        pointsValue: toDouble(j['points_value']) ?? 0,
        rules: listOfMaps(j['rules']),
      );
}

class SaleResult {
  const SaleResult({required this.purchaseId, required this.pointsEarned, required this.duplicate, required this.message, this.amount, this.stampCards = const [], this.serverStamps = false});
  final int purchaseId;
  final int pointsEarned;
  final bool duplicate;
  final String message;
  final double? amount;

  /// Issued stamp cards the server stamped automatically for this sale (one stamp per card per sale).
  final List<AutoStamp> stampCards;

  /// The server handles stamps for sales (sent `stamp_cards`). False only on an older server,
  /// where the app still marks the picked card itself.
  final bool serverStamps;
}

/// One automatic stamp reported by POST /store-purchase (`stamp_cards[]`).
class AutoStamp {
  const AutoStamp({required this.stampCardId, required this.name, required this.filled, required this.total, required this.added, required this.completed, this.unlocked = const [], this.finalReward});
  final int stampCardId;
  final String name;
  final int filled;
  final int total;
  final bool added;
  final bool completed;
  final List<String> unlocked;
  final String? finalReward;

  factory AutoStamp.fromJson(Map<String, dynamic> j) => AutoStamp(
        stampCardId: toInt(j['stamp_card_id']),
        name: toStr(j['name']) ?? 'Stamp card',
        filled: toInt(j['filled_stamps']),
        total: toInt(j['total_stamps']),
        added: toBool(j['added']),
        completed: toBool(j['completed']),
        unlocked: listOfMaps(j['milestones_unlocked']).map((m) => toStr(m['reward_text']) ?? '').where((s) => s.isNotEmpty).toList(),
        finalReward: toStr(j['final_reward']),
      );

  String get message {
    final head = completed ? 'Card complete! Reward is ready.' : 'Stamp $filled of $total added';
    final parts = [head, if (unlocked.isNotEmpty) '${unlocked.join(', ')} unlocked'];
    return added ? parts.join(' · ') : 'Stamp $filled of $total already added for this sale';
  }
}

/// One sellable item from the business catalogue.
class CatalogItem {
  const CatalogItem({required this.id, required this.name, required this.type, required this.price, this.categoryId, this.image});
  final int id;
  final String name;
  final String type;
  final double price;
  final int? categoryId;
  final String? image;

  factory CatalogItem.fromJson(Map<String, dynamic> j) => CatalogItem(
        id: toInt(j['id']),
        name: toStr(j['name']) ?? '',
        type: toStr(j['type']) ?? 'product',
        price: toDouble(j['price']) ?? 0,
        categoryId: j['category_id'] == null ? null : toInt(j['category_id']),
        image: toStr(j['image']),
      );
}

class CatalogCategory {
  const CatalogCategory({this.id, required this.name, required this.items});
  final int? id;
  final String name;
  final List<CatalogItem> items;
}

/// One named tax component, e.g. CGST 2.5%.
class TaxLine {
  const TaxLine({required this.name, required this.percent});
  final String name;
  final double percent;
  String get percentLabel => '${percent % 1 == 0 ? percent.toInt() : percent}%';
  Map<String, dynamic> toJson() => {'name': name, 'percent': percent};
  factory TaxLine.fromJson(Map<String, dynamic> j) => TaxLine(name: toStr(j['name']) ?? 'Tax', percent: toDouble(j['percent']) ?? 0);
}

/// An industry-specific detail captured with a sale (vehicle number for car
/// wash, …). Defined on the server in config/sale_fields.php and sent with the
/// catalogue, so new fields appear in the app without an app update.
class SaleField {
  const SaleField({required this.key, required this.label, this.type = 'text', this.required = false, this.max, this.placeholder, this.uppercase = false, this.options = const [], this.scan});
  final String key;

  /// How the camera can fill this field: 'plate' = read a vehicle registration plate. Null = typed only.
  final String? scan;
  final String label;
  final String type; // text | number | select
  final bool required;
  final int? max;
  final String? placeholder;
  final bool uppercase;
  final List<({String value, String label})> options;

  factory SaleField.fromJson(Map<String, dynamic> j) => SaleField(
        key: toStr(j['key']) ?? '',
        label: toStr(j['label']) ?? '',
        type: toStr(j['type']) ?? 'text',
        required: toBool(j['required']),
        max: j['max'] == null ? null : toInt(j['max']),
        placeholder: toStr(j['placeholder']),
        uppercase: toBool(j['uppercase']),
        options: listOfMaps(j['options']).map((o) => (value: toStr(o['value']) ?? '', label: toStr(o['label']) ?? '')).toList(),
        scan: toStr(j['scan']),
      );
}

/// One thing a customer brought before, described by several sale fields together:
/// a vehicle with its number and its name. Keys are [SaleField.key]s.
typedef SaleFieldSet = Map<String, String>;

List<SaleFieldSet> parseSaleFieldSets(dynamic v) => listOfMaps(v)
    .map((m) => <String, String>{
          for (final e in mapOf(m['values']).entries)
            if (e.value != null && e.value.toString().trim().isNotEmpty) e.key: e.value.toString(),
        })
    .where((s) => s.isNotEmpty)
    .toList();

/// "KL 07 AB 1234 · Swift": a set on one line.
String saleFieldSetLabel(SaleFieldSet set) => set.values.join(' · ');

/// What the shop remembers of a customer's earlier sale field values.
class SaleFieldMemory {
  const SaleFieldMemory({this.values = const {}, this.sets = const []});

  /// Earlier values per field, newest first.
  final Map<String, List<String>> values;

  /// Fields that belong together, newest first (empty on older servers).
  final List<SaleFieldSet> sets;

  static const none = SaleFieldMemory();

  factory SaleFieldMemory.fromJson(Map<String, dynamic> r) {
    final d = r['data'];
    return SaleFieldMemory(
      values: d is! Map
          ? const {}
          : {
              for (final e in d.entries)
                if (e.value is List) e.key.toString(): [for (final v in e.value as List) if (v != null && v.toString().trim().isNotEmpty) v.toString()],
            },
      sets: parseSaleFieldSets(r['sets']),
    );
  }
}

/// A customer found by search, with their vehicles (the one that matched first).
class CustomerMatch {
  const CustomerMatch({required this.customer, this.sets = const []});
  final PosCustomer customer;
  final List<SaleFieldSet> sets;

  factory CustomerMatch.fromJson(Map<String, dynamic> j) => CustomerMatch(customer: PosCustomer.fromJson(j), sets: parseSaleFieldSets(j['sets']));
}

/// A stored sale field value with its label, for lists and receipts.
typedef SaleFieldValue = ({String key, String label, String value});

List<SaleFieldValue> parseSaleFieldValues(dynamic v) => listOfMaps(v)
    .map((m) => (key: toStr(m['key']) ?? '', label: toStr(m['label']) ?? '', value: toStr(m['value']) ?? ''))
    .where((f) => f.value.isNotEmpty)
    .toList();

class Catalog {
  const Catalog({required this.currency, this.taxPercent, required this.taxEnabled, required this.categories, this.taxLines = const [], this.saleFields = const [], this.paymentMethods = const [], this.defaultPayment, this.discountEnabled = false});
  final String currency;

  /// The server can store a discount given at the counter. False on older servers: the sale screen then offers none.
  final bool discountEnabled;
  final double? taxPercent;
  final bool taxEnabled;
  final List<CatalogCategory> categories;

  /// Extra details to capture on a sale for this shop's industry (may be empty).
  final List<SaleField> saleFields;

  /// How a sale can be paid (Cash, UPI, Card, Payment pending). Empty on servers that do not
  /// track it yet: the sale screen then shows no choice and sends nothing.
  final List<PaymentOption> paymentMethods;
  final String? defaultPayment;

  /// The method preselected on a new sale, or null when the server has no choices.
  String? get initialPayment => paymentMethods.isEmpty ? null : (paymentMethods.any((o) => o.key == defaultPayment) ? defaultPayment : paymentMethods.first.key);

  /// Named split of [taxPercent] (CGST/SGST…); empty means a single "Tax" line.
  final List<TaxLine> taxLines;
  bool get isEmpty => categories.every((c) => c.items.isEmpty);
  int get itemCount => categories.fold(0, (n, c) => n + c.items.length);

  /// Lines to print on a bill: the named split when present, else one line.
  List<TaxLine> get effectiveTaxLines => !taxEnabled || taxPercent == null
      ? const []
      : (taxLines.isNotEmpty ? taxLines : [TaxLine(name: 'Tax', percent: taxPercent!)]);

  factory Catalog.fromJson(Map<String, dynamic> d) => Catalog(
        currency: toStr(d['currency']) ?? '₹',
        taxPercent: toDouble(d['tax_percent']),
        taxEnabled: toBool(d['tax_enabled']),
        taxLines: listOfMaps(d['tax_lines']).map(TaxLine.fromJson).toList(),
        saleFields: listOfMaps(d['sale_fields']).map(SaleField.fromJson).where((f) => f.key.isNotEmpty).toList(),
        paymentMethods: PaymentOption.listFrom(d['payment_methods']),
        defaultPayment: toStr(d['default_payment_method']),
        discountEnabled: toBool(d['discount_enabled']),
        categories: listOfMaps(d['categories'])
            .map((c) => CatalogCategory(id: c['id'] == null ? null : toInt(c['id']), name: toStr(c['name']) ?? 'Items', items: listOfMaps(c['items']).map(CatalogItem.fromJson).toList()))
            .toList(),
      );
}

/// What a cashier can hand out with a sale.
class RewardsMenu {
  const RewardsMenu({required this.currency, this.stampCards = const [], this.cashbacks = const [], this.vouchers = const []});
  final String currency;
  final List<Map<String, dynamic>> stampCards;
  final List<Map<String, dynamic>> cashbacks;
  final List<Map<String, dynamic>> vouchers;
  bool get isEmpty => stampCards.isEmpty && cashbacks.isEmpty && vouchers.isEmpty;

  factory RewardsMenu.fromJson(Map<String, dynamic> d) => RewardsMenu(
        currency: toStr(d['currency']) ?? '₹',
        stampCards: listOfMaps(d['stamp_cards']),
        cashbacks: listOfMaps(d['cashbacks']),
        vouchers: listOfMaps(d['vouchers']),
      );
}

/// A line on the bill being built at the counter.
class BillLine {
  const BillLine({required this.name, required this.price, required this.qty, this.itemId});
  final int? itemId;
  final String name;
  final double price;
  final int qty;
  double get total => price * qty;
  BillLine copyWith({int? qty}) => BillLine(itemId: itemId, name: name, price: price, qty: qty ?? this.qty);
  Map<String, dynamic> toJson() => {'id': itemId, 'name': name, 'price': price, 'qty': qty};
  factory BillLine.fromJson(Map<String, dynamic> j) => BillLine(itemId: j['id'] == null ? null : toInt(j['id']), name: toStr(j['name']) ?? '', price: toDouble(j['price']) ?? 0, qty: toInt(j['qty'], 1));
}

class OrderDetails {
  const OrderDetails({required this.items, required this.subtotal, required this.taxAmount, required this.total, this.note});
  final List<BillLine> items;
  final double subtotal;
  final double taxAmount;
  final double total;
  final String? note;
  int get itemCount => items.fold(0, (n, l) => n + l.qty);

  factory OrderDetails.fromJson(Map<String, dynamic> j) => OrderDetails(
        items: listOfMaps(j['items']).map((i) => BillLine(itemId: i['id'] == null ? null : toInt(i['id']), name: toStr(i['name']) ?? '', price: toDouble(i['price']) ?? 0, qty: toInt(i['qty'], 1))).toList(),
        subtotal: toDouble(j['subtotal']) ?? 0,
        taxAmount: toDouble(j['tax_amount']) ?? 0,
        total: toDouble(j['total']) ?? 0,
        note: toStr(j['note']),
      );
}

class MerchantTransaction {
  const MerchantTransaction({this.payment, this.paymentSettledAt, required this.id, required this.amount, this.pointsEarned, required this.processed, this.invoiceNo, this.source, this.staffName, this.customerId, this.customerName, this.customerPhone, this.customerDial, this.createdAt, this.order, this.saleFields = const [], this.discount, this.guest = false});

  /// A walk-in bill: no customer, no points. Its id is a POS order id, so payment changes go with `kind: guest`.
  final bool guest;

  /// The customer's number with country code, digits only, for Call / WhatsApp. [customerPhone] stays masked.
  final String? customerDial;
  final OrderDetails? order;

  /// Discount given at the counter; [amount] is what the customer paid. Null when none.
  final double? discount;
  bool get hasDiscount => (discount ?? 0) > 0;

  /// Industry details captured with the sale (e.g. vehicle number).
  final List<SaleFieldValue> saleFields;

  /// How it was paid; null when nothing was recorded (older sales, older servers).
  final PaymentOption? payment;

  /// When a sale that was pending got paid.
  final DateTime? paymentSettledAt;
  bool get paymentPending => payment?.pending ?? false;
  final int id;
  final double amount;
  final int? pointsEarned;
  final bool processed;
  final String? invoiceNo;
  final String? source;
  final String? staffName;
  final int? customerId;
  final String? customerName;
  final String? customerPhone;
  final DateTime? createdAt;

  factory MerchantTransaction.fromJson(Map<String, dynamic> j) {
    final c = j['customer'] is Map ? mapOf(j['customer']) : null;
    return MerchantTransaction(
      id: toInt(j['id']),
      amount: toDouble(j['purchased_amount']) ?? 0,
      discount: toDouble(j['discount_amount']),
      pointsEarned: j['points_earned'] == null ? null : toInt(j['points_earned']),
      processed: toBool(j['rewards_processed']),
      invoiceNo: toStr(j['invoice_no']),
      source: toStr(j['source']),
      staffName: toStr(mapOf(j['staff'])['name']),
      customerId: c == null ? null : toInt(c['id']),
      customerName: c == null ? null : toStr(c['name']),
      customerPhone: c == null ? null : toStr(c['phone']),
      customerDial: c == null ? null : toStr(c['dial']),
      createdAt: Fmt.parseDate(j['created_at']),
      order: j['order'] is Map ? OrderDetails.fromJson(mapOf(j['order'])) : null,
      saleFields: parseSaleFieldValues(j['sale_fields']),
      payment: PaymentOption.fromJson(j['payment']),
      paymentSettledAt: Fmt.parseDate(j['payment_settled_at']),
      guest: toBool(j['guest']) || toStr(j['kind']) == 'guest',
    );
  }
}

class TodayStats {
  const TodayStats({required this.count, required this.sales, required this.points});
  final int count;
  final double sales;
  final int points;
  static const zero = TodayStats(count: 0, sales: 0, points: 0);

  /// Null when the backend did not send the block (older servers).
  static TodayStats? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final j = mapOf(raw);
    return TodayStats(count: toInt(j['count']), sales: toDouble(j['sales']) ?? 0, points: toInt(j['points']));
  }
}

class TransactionsPage {
  const TransactionsPage({
    required this.items,
    required this.page,
    required this.lastPage,
    required this.total,
    required this.today,
    required this.currency,
    this.allTime,
    this.day,
    this.paymentMethods = const [],
    this.paymentsToday = const [],
    this.paymentsAllTime = const [],
    this.paymentsDay,
    this.pending = PendingPayments.none,
  });
  final List<MerchantTransaction> items;
  final int page;
  final int lastPage;
  final int total;
  final TodayStats today;
  final String currency;
  /// Every sale this shop has recorded (null on servers without `meta.all_time`).
  final TodayStats? allTime;
  /// Totals for the `date` filter (null without one, or on older servers).
  final TodayStats? day;

  /// The choices for marking a sale paid. Empty when the server does not track payments.
  final List<PaymentOption> paymentMethods;

  /// Sales and amount per payment method: today, all time, and for the `date` filter.
  final List<PaymentTotal> paymentsToday;
  final List<PaymentTotal> paymentsAllTime;
  final List<PaymentTotal>? paymentsDay;

  /// Money still to collect across all of the shop's sales.
  final PendingPayments pending;
  bool get tracksPayments => paymentMethods.isNotEmpty;
  bool get hasMore => page < lastPage;
}

/// Counts and totals for one customer at this shop (merchant customer page).
class CustomerSummary {
  const CustomerSummary(this.raw);
  final Map<String, dynamic> raw;

  Map<String, dynamic> _m(String k) => mapOf(raw[k]);
  Map<String, dynamic> get customer => _m('customer');
  Map<String, dynamic> get sales => _m('sales');
  Map<String, dynamic> get points => _m('points');
  Map<String, dynamic> get cashback => _m('cashback');
  Map<String, dynamic> get vouchers => _m('vouchers');
  Map<String, dynamic> get coupons => _m('coupons');
  Map<String, dynamic> get giftCards => _m('gift_cards');
  Map<String, dynamic> get catalog => _m('catalog');
  Map<String, dynamic> get stampCards => _m('stamp_cards');
  double get wallet => toDouble(raw['wallet']) ?? 0;
  int get referrals => toInt(raw['referrals']);
  int get reviews => toInt(raw['reviews']);
  String get currency => toStr(raw['currency']) ?? '₹';

  /// The customer as the counter knows them, for screens reached by a link
  /// (notification, customer page) rather than from the customer list.
  PosCustomer get asPosCustomer => PosCustomer(
        id: toInt(customer['id']),
        name: toStr(customer['name']) ?? 'Customer',
        phone: toStr(customer['phone']),
        countryCode: toStr(customer['country_code'])?.replaceAll('+', ''),
        email: toStr(customer['email']),
        points: toInt(points['total_earned']),
        claimedPoints: toInt(points['redeemed']),
        wallet: wallet,
        totalSpent: salesTotal,
        visits: salesCount,
      );

  int get salesCount => toInt(sales['count']);
  double get salesTotal => toDouble(sales['total']) ?? 0;
  double get averageBill => toDouble(sales['average']) ?? 0;
  double get biggestBill => toDouble(sales['biggest']) ?? 0;
  DateTime? get firstVisit => Fmt.parseDate(sales['first_at']);
  DateTime? get lastVisit => Fmt.parseDate(sales['last_at']);
  DateTime? get joinedAt => Fmt.parseDate(customer['joined_at']);

  /// What this customer still owes the shop (sales marked "payment pending").
  PendingPayments get pendingPayments => PendingPayments.fromJson(sales['pending_payments']);

  factory CustomerSummary.fromJson(Map<String, dynamic> j) => CustomerSummary(j);
}

class Claimables {
  const Claimables({required this.availablePoints, required this.expiredPoints, required this.currency, required this.valuePerPoint, this.cashbacks = const [], this.vouchers = const [], this.catalog = const []});
  final int availablePoints;
  final int expiredPoints;
  final String currency;
  final double valuePerPoint;
  final List<Map<String, dynamic>> cashbacks;
  final List<Map<String, dynamic>> vouchers;
  final List<Map<String, dynamic>> catalog;

  factory Claimables.fromJson(Map<String, dynamic> d) => Claimables(
        availablePoints: toInt(d['available_points']),
        expiredPoints: toInt(d['expired_points']),
        currency: toStr(d['currency']) ?? '₹',
        valuePerPoint: toDouble(d['value_per_point']) ?? 0,
        cashbacks: listOfMaps(d['cashbacks']),
        vouchers: listOfMaps(d['vouchers']),
        catalog: listOfMaps(d['products_services']),
      );
}

class MerchantRepository {
  MerchantRepository(this._api, this.key);
  final ApiClient _api;

  /// The business key proven by verify.business on every call.
  final String key;

  // ── Customers ────────────────────────────────────────────────────────────

  Future<PosCustomer?> findByPhone(String phone, {CancelToken? cancelToken}) async {
    final r = await _api.get('/get-customers', query: {'key': key, 'phone': phone}, cancelToken: cancelToken);
    final c = r['customer'];
    return c is Map ? PosCustomer.fromJson(mapOf(c)) : null;
  }

  Future<PosCustomer> resolveQr(String qr) async {
    final r = await _api.post('/mobile/merchant/customer-by-qr', data: {'key': key, 'qr': qr});
    return PosCustomer.fromJson(mapOf(r['customer']));
  }

  Future<PosCustomer> registerCustomer({required String name, required String phone, required String countryCode, String? email}) async {
    final r = await _api.post('/store-customers', data: {
      'key': key,
      'name': name,
      'phone': phone,
      'country_code': countryCode,
      if (email != null && email.isNotEmpty) 'email': email,
    });
    return PosCustomer.fromJson(mapOf(r['data']));
  }

  Future<Paged<PosCustomer>> customers({int page = 1}) async {
    final r = await _api.get('/get-customers', query: {'key': key, 'page': page});
    final d = mapOf(r['data']);
    final items = listOfMaps(d['data']).map((c) {
      final pivot = mapOf(c['pivot']);
      return PosCustomer.fromJson({
        'id': c['id'],
        'name': c['name'],
        'total_rewards': pivot['total_rewards'],
        'claimed_rewards': pivot['claimed_rewards'],
        'total_wallet': pivot['total_wallet'],
        'total_spent': pivot['total_spent'],
        'user': c['user'],
      });
    }).toList();
    return Paged(items: items, page: toInt(d['current_page'], 1), lastPage: toInt(d['last_page'], 1), total: toInt(d['total']));
  }

  Future<CustomerSummary> customerSummary(int customerId) async =>
      CustomerSummary.fromJson(mapOf((await _api.get('/mobile/merchant/customers/$customerId/summary', query: {'key': key}))['data']));

  /// Sale field values this customer gave before, newest first, keyed by [SaleField.key]
  /// (the vehicle numbers of a customer with several cars). Empty on older servers.
  Future<Map<String, List<String>>> customerSaleFieldValues(int customerId) async => (await customerSaleFieldMemory(customerId)).values;

  /// Everything the shop remembers about what this customer brought before: single values per
  /// field, and the fields that belong together (a vehicle's number and name) as [SaleFieldMemory.sets].
  Future<SaleFieldMemory> customerSaleFieldMemory(int customerId) async =>
      SaleFieldMemory.fromJson(await _api.get('/mobile/merchant/customers/$customerId/sale-fields', query: {'key': key}));

  /// Customers of this shop matching a name, a mobile number or a vehicle (number or name).
  Future<List<CustomerMatch>> searchCustomers(String q, {CancelToken? cancelToken}) async {
    final r = await _api.get('/mobile/merchant/customers/search', query: {'key': key, 'q': q.trim()}, cancelToken: cancelToken);
    return listOfMaps(r['data']).map(CustomerMatch.fromJson).toList();
  }

  Future<Map<String, dynamic>> recentActivity(int customerId) async =>
      mapOf((await _api.get('/customer/recent-activity', query: {'key': key, 'customer_id': customerId}))['data']);

  // ── Sale ─────────────────────────────────────────────────────────────────

  Future<RewardPreview> preview(double amount) async =>
      RewardPreview.fromJson(mapOf((await _api.get('/mobile/merchant/reward-preview', query: {'key': key, 'amount': amount}))['data']));

  /// Records the sale through the existing reward engine. `idempotencyKey`
  /// must be generated once per sale attempt (before the first submit) and
  /// reused on retries so a timeout can never double-credit.
  Future<SaleResult> recordSale({
    required int customerId,
    required double amount,
    required String idempotencyKey,
    int? staffId,
    List<BillLine> items = const [],
    double? subtotal,
    double? taxAmount,
    double? taxPercent,
    String? taxBreakdown,
    // Stamp card picked on the purchase screen. When [stampSelection] is true the server stamps
    // only this card (none when null) instead of every issued card.
    bool stampSelection = false,
    int? stampCardId,
    // Industry sale fields keyed by SaleField.key (e.g. {'vehicle_number': 'KL 07 AB 1234'}).
    Map<String, String> extraFields = const {},
    // How it was paid (cash | upi | card | pending). Null on servers that do not offer the choice.
    String? paymentMethod,
    // Discount given at the counter. [amount] is what the customer pays, after it.
    double? discountAmount,
  }) async {
    final extras = {for (final e in extraFields.entries) if (e.value.trim().isNotEmpty) e.key: e.value.trim()};
    final r = await _api.post('/store-purchase', data: {
      if (paymentMethod != null && paymentMethod.isNotEmpty) 'payment_method': paymentMethod,
      if (discountAmount != null && discountAmount > 0) 'discount_amount': discountAmount,
      if (extras.isNotEmpty) 'extra_fields': extras,
      if (stampSelection) 'stamp_selection': true,
      if (stampSelection && stampCardId != null) 'stamp_card_id': stampCardId,
      'key': key,
      'customer_id': customerId,
      'purchased_amount': amount,
      'idempotency_key': idempotencyKey,
      if (staffId != null) 'staff_id': staffId,
      if (items.isNotEmpty) ...{
        'items': items.map((l) => l.toJson()).toList(),
        'subtotal': subtotal ?? amount,
        'tax_amount': taxAmount ?? 0,
        if (taxPercent != null) 'tax_percent': taxPercent,
        if (taxBreakdown != null && taxBreakdown.isNotEmpty) 'tax_breakdown': taxBreakdown,
      },
    });
    final d = mapOf(r['data']);
    final duplicate = toBool(r['duplicate']);
    return SaleResult(
      purchaseId: toInt(r['purchase_id'] ?? d['id']),
      pointsEarned: toInt(r['points_earned'] ?? d['points_earned']),
      duplicate: duplicate,
      message: toStr(r['message']) ?? 'Sale recorded.',
      amount: toDouble(d['purchased_amount']),
      stampCards: listOfMaps(r['stamp_cards']).map(AutoStamp.fromJson).toList(),
      serverStamps: r.containsKey('stamp_cards'),
    );
  }

  /// [payment] narrows the list to one method (`pending`, `cash`, `upi`, `card`…).
  Future<TransactionsPage> transactions({int page = 1, String? q, String? date, String? payment}) async {
    final r = await _api.get('/mobile/merchant/transactions', query: {'key': key, 'page': page, if (q != null && q.isNotEmpty) 'q': q, if (date != null) 'date': date, if (payment != null && payment.isNotEmpty) 'payment': payment});
    final meta = mapOf(r['meta']);
    final payments = mapOf(meta['payments']);
    return TransactionsPage(
      items: listOfMaps(r['data']).map(MerchantTransaction.fromJson).toList(),
      page: toInt(meta['current_page'], 1),
      lastPage: toInt(meta['last_page'], 1),
      total: toInt(meta['total']),
      today: TodayStats.fromJson(meta['today']) ?? TodayStats.zero,
      allTime: TodayStats.fromJson(meta['all_time']),
      day: TodayStats.fromJson(meta['day']),
      currency: toStr(meta['currency']) ?? '₹',
      paymentMethods: PaymentOption.listFrom(meta['payment_methods']),
      paymentsToday: PaymentTotal.listFrom(payments['today']),
      paymentsAllTime: PaymentTotal.listFrom(payments['all_time']),
      paymentsDay: payments['day'] is List ? PaymentTotal.listFrom(payments['day']) : null,
      pending: PendingPayments.fromJson(meta['pending']),
    );
  }

  /// Mark a pending sale as paid, or correct how a sale was paid. Returns the updated sale and the server's message.
  Future<({MerchantTransaction sale, String message})> setSalePayment(int saleId, String paymentMethod, {bool guest = false}) async {
    final r = await _api.post('/mobile/merchant/transactions/$saleId/payment', data: {'key': key, 'payment_method': paymentMethod, if (guest) 'kind': 'guest'});
    return (sale: MerchantTransaction.fromJson(mapOf(r['data'])), message: toStr(r['message']) ?? 'Payment updated.');
  }

  /// Correct a recorded sale. [changes] holds only what differs: `purchased_amount`,
  /// `discount_amount`, `extra_fields` (map), `payment_method`. Points are not recalculated.
  Future<({MerchantTransaction sale, String message})> updateSale(int saleId, Map<String, dynamic> changes) async {
    final r = await _api.post('/mobile/merchant/transactions/$saleId', data: {'key': key, ...changes});
    return (sale: MerchantTransaction.fromJson(mapOf(r['data'])), message: toStr(r['message']) ?? 'Sale updated.');
  }

  /// A walk-in (guest) bill: counted in takings, no customer, no points or messages.
  /// Mirrors [recordSale]'s bill fields; the server answers with the bill as a sales-list row.
  Future<({MerchantTransaction sale, bool duplicate, String message})> recordGuestSale({
    required double amount,
    required String idempotencyKey,
    List<BillLine> items = const [],
    double? subtotal,
    double? taxAmount,
    String? taxBreakdown,
    Map<String, String> extraFields = const {},
    String? paymentMethod,
    double? discountAmount,
  }) async {
    final extras = {for (final e in extraFields.entries) if (e.value.trim().isNotEmpty) e.key: e.value.trim()};
    final r = await _api.post('/mobile/merchant/guest-sales', data: {
      'key': key,
      'purchased_amount': amount,
      'idempotency_key': idempotencyKey,
      if (items.isNotEmpty) 'items': items.map((l) => l.toJson()).toList(),
      if (subtotal != null) 'subtotal': subtotal,
      if (taxAmount != null) 'tax_amount': taxAmount,
      if (taxBreakdown != null) 'tax_breakdown': taxBreakdown,
      if (extras.isNotEmpty) 'extra_fields': extras,
      if (paymentMethod != null && paymentMethod.isNotEmpty) 'payment_method': paymentMethod,
      if (discountAmount != null && discountAmount > 0) 'discount_amount': discountAmount,
    });
    return (sale: MerchantTransaction.fromJson(mapOf(r['data'])), duplicate: toBool(r['duplicate']), message: toStr(r['message']) ?? 'Guest bill recorded.');
  }

  /// The shop's activity trail (owner only; staff get a 403 from the server).
  Future<ActivityPage> activity({int page = 1, String? q, String? group, int? actorId, String? from, String? to}) async {
    final r = await _api.get('/mobile/merchant/activity', query: {
      'key': key,
      'page': page,
      if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
      if (group != null && group.isNotEmpty) 'group': group,
      if (actorId != null) 'actor_id': actorId,
      if (from != null) 'from': from,
      if (to != null) 'to': to,
    });
    return ActivityPage.fromJson(r);
  }

  /// SMS, email and WhatsApp credits: the balance, prices and past purchases.
  Future<MessageCredits> credits() async => MessageCredits.fromJson(mapOf((await _api.get('/mobile/merchant/credits', query: {'key': key}))['data']));

  /// Start a purchase (owner only). The amount is worked out by the server; pay on the page it returns.
  Future<CreditCheckout> creditCheckout({int sms = 0, int email = 0, int whatsapp = 0}) async => CreditCheckout.fromJson(
      mapOf((await _api.post('/mobile/merchant/credits/checkout', data: {'key': key, 'sms': sms, 'email': email, 'whatsapp': whatsapp}))['data']));

  Future<List<Map<String, dynamic>>> staff() async => listOfMaps((await _api.get('/get-staff', query: {'key': key}))['data']);

  // ── Redemption ───────────────────────────────────────────────────────────

  Future<Claimables> claimables(int customerId) async =>
      Claimables.fromJson(mapOf((await _api.get('/customer/claimables', query: {'key': key, 'customer_id': customerId}))['data']));

  Future<Map<String, dynamic>> claimPoints({required int customerId, required int points}) async =>
      mapOf((await _api.post('/claim-points', data: {'key': key, 'customer_id': customerId, 'points': points}))['data']);

  Future<Map<String, dynamic>> claimCashback({required int customerId, required int customerCashbackId, double? billAmount}) async =>
      mapOf((await _api.post('/cashback/claim', data: {'key': key, 'customer_id': customerId, 'customer_cashback_id': customerCashbackId, if (billAmount != null) 'bill_amount': billAmount}))['data']);

  Future<String> claimVoucher({required int customerId, required int assignmentId, required String uniqueId}) async =>
      toStr((await _api.post('/voucher/claim', data: {'key': key, 'customer_id': customerId, 'voucher_assignment_id': assignmentId, 'unique_id': uniqueId}))['message']) ?? 'Voucher claimed.';

  Future<String> claimCatalog({required int customerId, required int productServiceId}) async =>
      toStr((await _api.post('/product-service/request', data: {'key': key, 'customer_id': customerId, 'product_service_id': productServiceId}))['message']) ?? 'Reward claimed.';

  // ── Stamp cards ──────────────────────────────────────────────────────────

  Future<List<CustomerStampCard>> customerStampCards(int customerId) async =>
      listOfMaps((await _api.get('/customer/stamp-cards', query: {'key': key, 'customer_id': customerId}))['data']).map(CustomerStampCard.fromJson).toList();

  Future<Map<String, dynamic>> markStamp({required int customerId, required int stampCardId, required int count}) =>
      _api.post('/stamp/mark', data: {'key': key, 'customer_id': customerId, 'stamp_card_id': stampCardId, 'count': count});

  Future<Map<String, dynamic>> claimStampCard({required int customerId, required int stampCardId}) =>
      _api.post('/stamp/claim', data: {'key': key, 'customer_id': customerId, 'stamp_card_id': stampCardId});

  Future<Map<String, dynamic>> claimMilestone({required int customerId, required int stampCardId, required int milestoneId}) =>
      _api.post('/stamp/milestone-claim', data: {'key': key, 'customer_id': customerId, 'stamp_card_id': stampCardId, 'milestone_id': milestoneId});

  // ── Owner: campaigns, settings ───────────────────────────────────────────

  Future<Map<String, dynamic>> dashboard() async => mapOf((await _api.get('/owner/dashboard'))['data']);

  Future<List<Map<String, dynamic>>> stampCardTemplates() async => listOfMaps((await _api.get('/owner/stamp-cards'))['data']);

  Future<Map<String, dynamic>> createStampCard({required String name, required int totalStamps, required String finalReward, bool scanEnabled = true, List<Map<String, dynamic>> milestones = const []}) async =>
      mapOf((await _api.post('/owner/stamp-cards', data: {'name': name, 'total_stamps': totalStamps, 'final_reward': finalReward, 'scan_enabled': scanEnabled, if (milestones.isNotEmpty) 'milestones': milestones}))['data']);

  Future<void> deleteStampCard(int id) => _api.delete('/owner/stamp-cards/$id');

  Future<List<Map<String, dynamic>>> vouchers() async {
    final d = mapOf((await _api.get('/owner/vouchers'))['data']);
    return listOfMaps(d['vouchers'] ?? d['data']);
  }

  Future<Map<String, dynamic>> createVoucher({
    required String type,
    String? title,
    String? description,
    required String rewardType,
    double? rewardValue,
    double? minPurchase,
    String? expiryDate,
    int? usageLimit,
    List<String> terms = const [],
  }) async =>
      mapOf((await _api.post('/owner/vouchers', data: {
        'type': type,
        if (title != null && title.isNotEmpty) 'title': title,
        if (description != null && description.isNotEmpty) 'description': description,
        'reward_type': rewardType,
        if (rewardValue != null) 'reward_value': rewardValue,
        if (minPurchase != null) 'min_purchase_amount': minPurchase,
        if (expiryDate != null) 'expiry_date': expiryDate,
        if (usageLimit != null) 'usage_limit': usageLimit,
        if (terms.isNotEmpty) 'terms': terms,
      }))['data']);

  Future<void> toggleVoucher(int id) => _api.patch('/owner/vouchers/$id/toggle-status');

  Future<Map<String, dynamic>> assignVoucher({required int voucherId, required int customerId}) async =>
      await _api.post('/owner/vouchers/$voucherId/assign', data: {'customer_ids': [customerId]});

  Future<Map<String, dynamic>> settings() async => mapOf((await _api.get('/owner/business-settings'))['data']);

  Future<void> setPublicListing(bool isPublic) => _api.put('/owner/business-settings/public-listing', data: {'is_public': isPublic});

  /// Business tax rate in percent; null turns tax off (same field the web Settings page edits).
  Future<void> setTax(double? percent) => _api.put('/owner/business-settings/tax', data: {'tax': percent});

  /// Named components (CGST / SGST…); the server stores their sum as the rate.
  Future<void> setTaxLines(List<TaxLine> lines) => _api.put('/owner/business-settings/tax', data: {'tax_lines': lines.map((l) => l.toJson()).toList()});

  // ── Owner: industry, earning rules, cashback templates, products ─────────

  Future<void> setIndustry(String slug) => _api.post('/owner/business/category', data: {'category': slug});

  // ── Owner: System settings (web "System settings" tab) ──────────────────
  Future<void> setCurrency(String currency) => _api.put('/owner/business-settings/currency', data: {'currency': currency});
  Future<List<Map<String, dynamic>>> currencies() async => listOfMaps((await _api.get('/owner/business-settings/currencies'))['data']);
  Future<void> updateRedeemRules({required int minimumPoints, int? maxPointsPerBill, double? maxPercentOfBill}) => _api.put('/owner/business-settings/redeem-rules', data: {
        'minimum_redeem_points': minimumPoints,
        'maximum_redeem_points_per_bill': maxPointsPerBill,
        'redeem_percentage_limit': maxPercentOfBill,
      });
  Future<void> setGoogleReviewPoints(int points) => _api.put('/owner/business-settings/google-review-points', data: {'google_review_point': points});
  Future<void> setDailyReport(bool enabled) => _api.put('/owner/business-settings/daily-report', data: {'enabled': enabled});

  /// [type] is `sms`, `email` or `whatsapp`.
  Future<void> setNotification(String type, bool enabled) => _api.patch('/owner/business-settings/notifications', data: {'type': type, 'enabled': enabled});
  Future<void> updateCustomerSegments(Map<String, num?> values) => _api.put('/owner/business-settings/customer-segments', data: values);

  // ── Owner: Profile settings (web "Profile Settings" tab) ─────────────────
  Future<Map<String, dynamic>> profileDetails() async => mapOf((await _api.get('/owner/business-settings/profile-details'))['data']);

  /// Partial update: only the keys in [fields] are changed on the server.
  Future<Map<String, dynamic>> updateProfileDetails(Map<String, dynamic> fields) async =>
      mapOf((await _api.put('/owner/business-settings/profile-details', data: fields))['data']);

  Future<Map<String, dynamic>> uploadProfileImages({
    ({String filename, List<int> bytes})? logo,
    ({String filename, List<int> bytes})? cover,
    List<({String filename, List<int> bytes})> gallery = const [],
  }) async {
    final form = FormData();
    if (logo != null) form.files.add(MapEntry('profile_image', MultipartFile.fromBytes(logo.bytes, filename: logo.filename)));
    if (cover != null) form.files.add(MapEntry('cover_image', MultipartFile.fromBytes(cover.bytes, filename: cover.filename)));
    for (final g in gallery) {
      form.files.add(MapEntry('gallery[]', MultipartFile.fromBytes(g.bytes, filename: g.filename)));
    }
    return mapOf((await _api.post('/owner/business-settings/profile-details/images', data: form))['data']);
  }

  Future<List<Map<String, dynamic>>> rewardRules() async => listOfMaps(mapOf((await _api.get('/owner/reward-rules'))['data'])['rules']);

  Future<Map<String, dynamic>> createRewardRule({required String name, required String rewardType, required double rewardValue, required double minPurchase, int? pointsValidity}) async =>
      mapOf((await _api.post('/owner/reward-rules', data: {'name': name, 'reward_type': rewardType, 'reward_value': rewardValue, 'min_purchase_amount': minPurchase, if (pointsValidity != null) 'points_validity': pointsValidity, 'active': true}))['data']);

  Future<void> toggleRewardRule(int id) => _api.patch('/owner/reward-rules/$id/toggle-status');
  Future<void> deleteRewardRule(int id) => _api.delete('/owner/reward-rules/$id');

  Future<void> updateRewardSettings({required int pointValue, required double valuePerPoint}) =>
      _api.put('/owner/business-settings/reward', data: {'point_value': pointValue, 'value_per_point': valuePerPoint});

  Future<List<Map<String, dynamic>>> cashbackTemplates() async => listOfMaps(mapOf((await _api.get('/owner/cashbacks'))['data'])['cashbacks']);

  Future<Map<String, dynamic>> createCashback({required String name, required double value, required int validityDays, double? minimumPurchase, int? waitingDays}) async =>
      mapOf((await _api.post('/owner/cashbacks', data: {'name': name, 'value': value, 'validity': validityDays, if (minimumPurchase != null) 'minimum_purchase_amount': minimumPurchase, if (waitingDays != null) 'waiting_days': waitingDays}))['data']);

  Future<void> deleteCashback(int id) => _api.delete('/owner/cashbacks/$id');

  Future<List<Map<String, dynamic>>> products() async => listOfMaps((await _api.get('/owner/products-services/manage'))['data']);
  Future<List<Map<String, dynamic>>> productCategories() async => (await productCategoryMenu()).categories;

  /// The shop's own categories plus industry-based suggestions (names only;
  /// a suggestion becomes a real category when the owner picks it).
  Future<ProductCategoryMenu> productCategoryMenu() async {
    final r = await _api.get('/owner/products-services/categories');
    return ProductCategoryMenu(categories: listOfMaps(r['data']), suggested: [for (final s in (r['suggested'] as List? ?? const [])) s.toString()]);
  }
  Future<Map<String, dynamic>> createProductCategory(String name) async => mapOf((await _api.post('/owner/products-services/categories', data: {'name': name}))['data']);

  /// Multipart: the web form requires at least one image.
  Future<Map<String, dynamic>> createProduct({
    required String name,
    required String type,
    String? description,
    int? categoryId,
    int price = 0,
    int requiredPoints = 0,
    int requiredVisits = 0,
    required List<({String filename, List<int> bytes})> images,
  }) async {
    final form = FormData.fromMap({
      'name': name,
      'type': type,
      if (description != null && description.isNotEmpty) 'description': description,
      if (categoryId != null) 'category_id': categoryId,
      'required_price': price,
      'required_points': requiredPoints,
      'required_visits': requiredVisits,
    });
    // `images[]`, not `images`: PHP only reads repeated fields as a list when the name ends in [].
    for (final f in images) {
      form.files.add(MapEntry('images[]', MultipartFile.fromBytes(f.bytes, filename: f.filename)));
    }
    return mapOf((await _api.post('/owner/products-services', data: form))['data']);
  }

  Future<void> toggleProduct(int id) => _api.patch('/owner/products-services/$id/toggle-status');
  Future<void> deleteProduct(int id) => _api.delete('/owner/products-services/$id');

  // ── Counter catalogue & rewards ──────────────────────────────────────────

  Future<Catalog> catalog() async => Catalog.fromJson(mapOf((await _api.get('/mobile/merchant/catalog', query: {'key': key}))['data']));

  Future<RewardsMenu> rewardsMenu() async => RewardsMenu.fromJson(mapOf((await _api.get('/mobile/merchant/rewards', query: {'key': key}))['data']));

  Future<String> assignVoucherAtCounter({required int voucherId, required int customerId}) async =>
      toStr((await _api.post('/mobile/merchant/vouchers/assign', data: {'key': key, 'voucher_id': voucherId, 'customer_id': customerId}))['message']) ?? 'Voucher sent.';

  Future<String> assignCashback({required int customerId, required int cashbackId}) async =>
      toStr((await _api.post('/assign-cashback', data: {'key': key, 'customer_id': customerId, 'cashback_id': cashbackId}))['message']) ?? 'Cashback assigned.';

  // ── Online orders and bookings ───────────────────────────────────────────

  /// One tab of the Orders list, or a search across all of them when [q] is set.
  Future<OrdersPage> orders({OrderTab tab = OrderTab.fresh, int page = 1, String? q}) async => OrdersPage.fromJson(
        await _api.get('/mobile/merchant/orders', query: {'key': key, 'tab': tab.key, 'page': page, if (q != null && q.trim().isNotEmpty) 'q': q.trim()}),
      );

  /// Cheap "anything new?" check, polled while the app is open.
  Future<OrderPulse> orderPulse() async => OrderPulse.fromJson(mapOf((await _api.get('/mobile/merchant/orders/pulse', query: {'key': key}))['data']));

  Future<ShopOrder> order(int id) async => ShopOrder.fromJson(mapOf((await _api.get('/mobile/merchant/orders/$id', query: {'key': key}))['data']));

  /// [action]: confirm | ready | complete | cancel | refunded. Returns the updated order and the server's message.
  Future<({ShopOrder order, String message})> orderAction(int id, String action, {String? reason}) async {
    final r = await _api.post('/mobile/merchant/orders/$id/status', data: {'key': key, 'action': action, if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim()});
    return (order: ShopOrder.fromJson(mapOf(r['data'])), message: toStr(r['message']) ?? 'Done.');
  }

  Future<OrderSettings> orderSettings() async => OrderSettings.fromJson(mapOf((await _api.get('/mobile/merchant/orders/settings', query: {'key': key}))['data']));

  /// Partial update: only the fields in [changes] are touched. Owner only.
  Future<OrderSettings> saveOrderSettings(Map<String, dynamic> changes) async =>
      OrderSettings.fromJson(mapOf((await _api.post('/mobile/merchant/orders/settings', data: {'key': key, ...changes}))['data']));
}

class ProductCategoryMenu {
  const ProductCategoryMenu({required this.categories, required this.suggested});
  final List<Map<String, dynamic>> categories;
  final List<String> suggested;
}
