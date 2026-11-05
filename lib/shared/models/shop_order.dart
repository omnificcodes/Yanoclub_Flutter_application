import '../../core/utils/format.dart';

/// Online orders and bookings placed on a shop's public page
/// (backend: `ShopOrder::toMerchantArray`, docs/MOBILE_API.md).

class ShopOrderItem {
  const ShopOrderItem({required this.name, required this.qty, required this.units, required this.unitPrice, required this.lineTotal, this.type});
  final String name;
  final String? type;
  final int qty;

  /// Nights for a stay, people for a class or ticket; 1 otherwise.
  final int units;
  final double unitPrice;
  final double lineTotal;

  factory ShopOrderItem.fromJson(Map<String, dynamic> j) => ShopOrderItem(
        name: toStr(j['name']) ?? 'Item',
        type: toStr(j['type']),
        qty: toInt(j['qty'], 1),
        units: toInt(j['units'], 1),
        unitPrice: toDouble(j['unit_price']) ?? 0,
        lineTotal: toDouble(j['line_total']) ?? 0,
      );
}

/// One question the shop asked at checkout, with the customer's answer.
class ShopOrderAnswer {
  const ShopOrderAnswer(this.label, this.value);
  final String label;
  final String value;
}

class ShopOrder {
  const ShopOrder({
    required this.id,
    required this.orderNo,
    required this.kind,
    required this.typeLabel,
    required this.status,
    required this.statusLabel,
    required this.isNew,
    required this.paymentMethod,
    required this.paymentStatus,
    required this.currency,
    required this.subtotal,
    required this.deliveryFee,
    required this.total,
    required this.amountPaid,
    required this.balanceDue,
    required this.customerName,
    this.customerId,
    this.customerPhone,
    this.customerPhoneDigits,
    this.customerEmail,
    this.items = const [],
    required this.itemsText,
    this.whenText,
    this.guests,
    this.fulfilment,
    this.address,
    this.note,
    this.answers = const [],
    this.cancelledBy,
    this.cancelReason,
    this.actions = const [],
    this.createdAt,
    this.createdText,
  });

  final int id;
  final String orderNo;

  /// purchase | booking | enquiry
  final String kind;
  final String typeLabel;

  /// awaiting_payment | pending | confirmed | ready | completed | cancelled
  final String status;
  final String statusLabel;
  final bool isNew;

  /// online | at_shop | none
  final String paymentMethod;

  /// unpaid | partial | paid | refund_due | refunded
  final String paymentStatus;
  final String currency;
  final double subtotal;
  final double deliveryFee;
  final double total;
  final double amountPaid;
  final double balanceDue;
  final int? customerId;
  final String customerName;
  final String? customerPhone;

  /// Digits with country code, ready for tel: and wa.me links.
  final String? customerPhoneDigits;
  final String? customerEmail;
  final List<ShopOrderItem> items;
  final String itemsText;

  /// "Mon 10 Nov, 10:30 AM" for bookings; null for plain purchases.
  final String? whenText;
  final int? guests;

  /// pickup | delivery (purchases only)
  final String? fulfilment;
  final String? address;
  final String? note;
  final List<ShopOrderAnswer> answers;
  final String? cancelledBy;
  final String? cancelReason;

  /// What the shop can do right now: confirm, ready, complete, cancel, refunded.
  final List<String> actions;
  final DateTime? createdAt;
  final String? createdText;

  bool get isBooking => kind == 'booking';
  bool get isPending => status == 'pending';
  bool get refundDue => paymentStatus == 'refund_due';
  bool can(String action) => actions.contains(action);

  /// "Paid online", "Pay at shop", "₹250 paid · ₹250 due"…
  String paymentText() {
    switch (paymentStatus) {
      case 'paid':
        return paymentMethod == 'online' ? 'Paid online' : 'Paid';
      case 'partial':
        return '${Fmt.money(amountPaid, currency: currency)} paid · ${Fmt.money(balanceDue, currency: currency)} due';
      case 'refund_due':
        return 'Refund ${Fmt.money(amountPaid, currency: currency)} to customer';
      case 'refunded':
        return 'Refunded';
    }
    if (paymentMethod == 'none' || total <= 0) return 'No payment';
    return paymentMethod == 'online' ? 'Online payment not finished' : 'Pay at shop';
  }

  factory ShopOrder.fromJson(Map<String, dynamic> j) {
    final c = mapOf(j['customer']);
    final answers = <ShopOrderAnswer>[];
    for (final a in listOfMaps(j['answers'])) {
      final label = toStr(a['q'] ?? a['label']);
      final value = toStr(a['a'] ?? a['value']);
      if (label != null && value != null && value.isNotEmpty) answers.add(ShopOrderAnswer(label, value));
    }
    return ShopOrder(
      id: toInt(j['id']),
      orderNo: toStr(j['order_no']) ?? '',
      kind: toStr(j['kind']) ?? 'purchase',
      typeLabel: toStr(j['type_label']) ?? 'Order',
      status: toStr(j['status']) ?? 'pending',
      statusLabel: toStr(j['status_label']) ?? 'New',
      isNew: toBool(j['is_new']),
      paymentMethod: toStr(j['payment_method']) ?? 'at_shop',
      paymentStatus: toStr(j['payment_status']) ?? 'unpaid',
      currency: toStr(j['currency']) ?? '₹',
      subtotal: toDouble(j['subtotal']) ?? 0,
      deliveryFee: toDouble(j['delivery_fee']) ?? 0,
      total: toDouble(j['total']) ?? 0,
      amountPaid: toDouble(j['amount_paid']) ?? 0,
      balanceDue: toDouble(j['balance_due']) ?? 0,
      customerId: c['id'] == null ? null : toInt(c['id']),
      customerName: toStr(c['name']) ?? 'Customer',
      customerPhone: toStr(c['phone']),
      customerPhoneDigits: toStr(c['phone_digits']),
      customerEmail: toStr(c['email']),
      items: listOfMaps(j['items']).map(ShopOrderItem.fromJson).toList(),
      itemsText: toStr(j['items_text']) ?? '',
      whenText: toStr(j['when_text']),
      guests: j['guests'] == null ? null : toInt(j['guests']),
      fulfilment: toStr(j['fulfilment']),
      address: toStr(j['address']),
      note: toStr(j['note']),
      answers: answers,
      cancelledBy: toStr(j['cancelled_by']),
      cancelReason: toStr(j['cancel_reason']),
      actions: j['actions'] is List ? (j['actions'] as List).map((e) => e.toString()).toList() : const [],
      createdAt: Fmt.parseDate(j['created_at']),
      createdText: toStr(j['created_text']),
    );
  }
}

/// Whether the shop takes online orders, for the Orders screen's header and empty state.
class OrderingInfo {
  const OrderingInfo({required this.enabled, required this.tabLabel, this.pageUrl, required this.canManage});
  final bool enabled;
  final String tabLabel;
  final String? pageUrl;

  /// Only the owner changes order settings; staff handle the orders.
  final bool canManage;

  static const unknown = OrderingInfo(enabled: true, tabLabel: 'Shop', canManage: false);

  factory OrderingInfo.fromJson(Map<String, dynamic> j) => OrderingInfo(
        enabled: toBool(j['enabled']),
        tabLabel: toStr(j['tab_label']) ?? 'Shop',
        pageUrl: toStr(j['page_url']),
        canManage: toBool(j['can_manage']),
      );
}

/// The tabs of the Orders list, in display order.
enum OrderTab {
  fresh('new', 'New'),
  upcoming('upcoming', 'Upcoming'),
  completed('completed', 'Completed'),
  cancelled('cancelled', 'Cancelled');

  const OrderTab(this.key, this.label);
  final String key;
  final String label;
}

class OrdersPage {
  const OrdersPage({required this.items, required this.page, required this.lastPage, required this.total, required this.counts, required this.currency, required this.ordering});
  final List<ShopOrder> items;
  final int page;
  final int lastPage;
  final int total;
  final Map<String, int> counts;
  final String currency;
  final OrderingInfo ordering;

  bool get hasMore => page < lastPage;
  int count(OrderTab tab) => counts[tab.key] ?? 0;

  factory OrdersPage.fromJson(Map<String, dynamic> r) {
    final meta = mapOf(r['meta']);
    return OrdersPage(
      items: listOfMaps(r['data']).map(ShopOrder.fromJson).toList(),
      page: toInt(meta['current_page'], 1),
      lastPage: toInt(meta['last_page'], 1),
      total: toInt(meta['total']),
      counts: mapOf(meta['counts']).map((k, v) => MapEntry(k, toInt(v))),
      currency: toStr(meta['currency']) ?? '₹',
      ordering: meta['ordering'] is Map ? OrderingInfo.fromJson(mapOf(meta['ordering'])) : OrderingInfo.unknown,
    );
  }
}

/// The light "anything new?" answer polled while the merchant app is open.
class OrderPulse {
  const OrderPulse({required this.pending, required this.open, required this.latestId, this.latestOrderId, this.latestOrderNo, this.latestTitle, this.latestText});
  final int pending;
  final int open;

  /// Highest order id the shop has: it only ever grows, so a larger value means a new order.
  final int latestId;
  final int? latestOrderId;
  final String? latestOrderNo;
  final String? latestTitle;
  final String? latestText;

  static const empty = OrderPulse(pending: 0, open: 0, latestId: 0);

  factory OrderPulse.fromJson(Map<String, dynamic> j) {
    final l = mapOf(j['latest']);
    return OrderPulse(
      pending: toInt(j['pending']),
      open: toInt(j['open']),
      latestId: toInt(j['latest_id']),
      latestOrderId: l['id'] == null ? null : toInt(l['id']),
      latestOrderNo: toStr(l['order_no']),
      latestTitle: toStr(l['title']),
      latestText: toStr(l['text']),
    );
  }
}

/// How the shop takes online orders (Orders > Settings on the web dashboard).
class OrderSettings {
  const OrderSettings({
    required this.enabled,
    this.tabLabel,
    required this.autoTabLabel,
    this.suggestions = const [],
    required this.payOnline,
    required this.payAtShop,
    required this.onlineAvailable,
    required this.advancePercent,
    required this.pickupEnabled,
    required this.deliveryEnabled,
    required this.deliveryFee,
    required this.minOrderAmount,
    required this.autoConfirm,
    this.checkoutNote,
    required this.currency,
    required this.itemsTotal,
    required this.itemsOrderable,
    this.pageUrl,
    required this.canManage,
  });

  final bool enabled;

  /// The shop's own title for the products/services tab; null = automatic.
  final String? tabLabel;
  final String autoTabLabel;
  final List<String> suggestions;
  final bool payOnline;
  final bool payAtShop;

  /// A payment account exists and the shop prices in rupees.
  final bool onlineAvailable;
  final int advancePercent;
  final bool pickupEnabled;
  final bool deliveryEnabled;
  final double deliveryFee;
  final double minOrderAmount;
  final bool autoConfirm;
  final String? checkoutNote;
  final String currency;
  final int itemsTotal;
  final int itemsOrderable;
  final String? pageUrl;
  final bool canManage;

  factory OrderSettings.fromJson(Map<String, dynamic> j) => OrderSettings(
        enabled: toBool(j['enabled']),
        tabLabel: toStr(j['tab_label']),
        autoTabLabel: toStr(j['auto_tab_label']) ?? 'Shop',
        suggestions: j['suggestions'] is List ? (j['suggestions'] as List).map((e) => e.toString()).toList() : const [],
        payOnline: toBool(j['pay_online']),
        payAtShop: toBool(j['pay_at_shop']),
        onlineAvailable: toBool(j['online_available']),
        advancePercent: toInt(j['advance_percent'], 100),
        pickupEnabled: toBool(j['pickup_enabled']),
        deliveryEnabled: toBool(j['delivery_enabled']),
        deliveryFee: toDouble(j['delivery_fee']) ?? 0,
        minOrderAmount: toDouble(j['min_order_amount']) ?? 0,
        autoConfirm: toBool(j['auto_confirm']),
        checkoutNote: toStr(j['checkout_note']),
        currency: toStr(j['currency']) ?? '₹',
        itemsTotal: toInt(j['items_total']),
        itemsOrderable: toInt(j['items_orderable']),
        pageUrl: toStr(j['page_url']),
        canManage: toBool(j['can_manage']),
      );
}

/// A customer's own order, across every shop (GET /mobile/customer/orders).
class CustomerOrder {
  const CustomerOrder({
    required this.orderNo,
    required this.kind,
    required this.status,
    required this.statusLabel,
    required this.isOpen,
    required this.itemsText,
    this.whenText,
    required this.currency,
    required this.total,
    required this.balanceDue,
    required this.paymentStatus,
    required this.businessId,
    required this.businessName,
    this.businessLogo,
    this.trackingUrl,
    this.createdAt,
  });

  final String orderNo;
  final String kind;
  final String status;
  final String statusLabel;
  final bool isOpen;
  final String itemsText;
  final String? whenText;
  final String currency;
  final double total;
  final double balanceDue;
  final String paymentStatus;
  final int businessId;
  final String businessName;
  final String? businessLogo;

  /// The order's web status page (live status, cancel, contact the shop).
  final String? trackingUrl;
  final DateTime? createdAt;

  factory CustomerOrder.fromJson(Map<String, dynamic> j) {
    final b = mapOf(j['business']);
    return CustomerOrder(
      orderNo: toStr(j['order_no']) ?? '',
      kind: toStr(j['kind']) ?? 'purchase',
      status: toStr(j['status']) ?? 'pending',
      statusLabel: toStr(j['status_label']) ?? '',
      isOpen: toBool(j['is_open']),
      itemsText: toStr(j['items_text']) ?? '',
      whenText: toStr(j['when_text']),
      currency: toStr(j['currency']) ?? '₹',
      total: toDouble(j['total']) ?? 0,
      balanceDue: toDouble(j['balance_due']) ?? 0,
      paymentStatus: toStr(j['payment_status']) ?? 'unpaid',
      businessId: toInt(b['id']),
      businessName: toStr(b['name']) ?? 'Shop',
      businessLogo: toStr(b['logo']),
      trackingUrl: toStr(j['tracking_url']),
      createdAt: Fmt.parseDate(j['created_at']),
    );
  }
}
