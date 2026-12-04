import '../../core/utils/format.dart';

/// The three kinds of message credit a shop holds.
enum CreditKind { sms, email, whatsapp }

extension CreditKindX on CreditKind {
  /// The key the API uses.
  String get key => name;

  String get label => switch (this) {
        CreditKind.sms => 'SMS',
        CreditKind.email => 'Email',
        CreditKind.whatsapp => 'WhatsApp',
      };
}

/// What one credit of a kind costs, and the smallest pack that can be bought.
class CreditPrice {
  const CreditPrice({required this.price, required this.min});
  final double price;
  final int min;

  /// The price as it is, without rounding a small one away: 0.5 → "0.50", 0.004 → "0.004".
  String get shown {
    final two = price.toStringAsFixed(2);
    if ((double.parse(two) - price).abs() < 0.00001) return two;
    return price.toStringAsFixed(4).replaceFirst(RegExp(r'0+$'), '');
  }

  factory CreditPrice.fromJson(Map<String, dynamic> j) => CreditPrice(price: toDouble(j['price']) ?? 0, min: toInt(j['min'], 1));
}

/// A purchase that was paid for.
class CreditPurchaseRecord {
  const CreditPurchaseRecord({required this.id, required this.sms, required this.email, required this.whatsapp, required this.amount, required this.currency, this.at});
  final int id;
  final int sms;
  final int email;
  final int whatsapp;
  final double amount;
  final String currency;
  final DateTime? at;

  factory CreditPurchaseRecord.fromJson(Map<String, dynamic> j) => CreditPurchaseRecord(
        id: toInt(j['id']),
        sms: toInt(j['sms']),
        email: toInt(j['email']),
        whatsapp: toInt(j['whatsapp']),
        amount: toDouble(j['amount']) ?? 0,
        currency: toStr(j['currency']) ?? 'INR',
        at: DateTime.tryParse(toStr(j['at']) ?? ''),
      );

  /// "200 SMS · 100 WhatsApp"
  String get summary => [
        if (sms > 0) '${Fmt.group(sms)} SMS',
        if (email > 0) '${Fmt.group(email)} email',
        if (whatsapp > 0) '${Fmt.group(whatsapp)} WhatsApp',
      ].join(' · ');
}

/// The shop's message credits. Mirrors `GET /api/mobile/merchant/credits`.
class MessageCredits {
  const MessageCredits({
    required this.balances,
    required this.usedThisMonth,
    required this.currency,
    required this.prices,
    required this.maxQty,
    this.minAmount = 1,
    required this.canBuy,
    this.buyNote,
    this.purchases = const [],
  });

  final Map<CreditKind, int> balances;
  final Map<CreditKind, int> usedThisMonth;

  /// The currency code prices are in ("INR").
  final String currency;

  /// Empty when nothing can be bought right now.
  final Map<CreditKind, CreditPrice> prices;
  final int maxQty;

  /// The smallest payment the gateway takes: a choice that costs less cannot be paid for.
  final double minAmount;

  /// False for staff, and while buying is not available.
  final bool canBuy;
  final String? buyNote;
  final List<CreditPurchaseRecord> purchases;

  int balance(CreditKind k) => balances[k] ?? 0;
  int used(CreditKind k) => usedThisMonth[k] ?? 0;

  /// The symbol to show amounts with: ₹ for rupees, otherwise the code.
  String get currencySymbol => currency.toUpperCase() == 'INR' ? '₹' : currency;

  /// What these quantities cost. The server works out the amount that is charged; this is the same sum, shown before paying.
  double total(Map<CreditKind, int> qty) {
    var sum = 0.0;
    for (final k in CreditKind.values) {
      sum += (qty[k] ?? 0) * (prices[k]?.price ?? 0);
    }
    return double.parse(sum.toStringAsFixed(2));
  }

  /// Why these quantities cannot be bought, or null when they can.
  String? problem(Map<CreditKind, int> qty) {
    var any = false;
    for (final k in CreditKind.values) {
      final n = qty[k] ?? 0;
      if (n <= 0) continue;
      any = true;
      final min = prices[k]?.min ?? 1;
      if (n < min) return 'The smallest ${k == CreditKind.email ? 'email' : k.label} pack is ${Fmt.group(min)} credits.';
      if (n > maxQty) return 'At most ${Fmt.group(maxQty)} ${k == CreditKind.email ? 'email' : k.label} credits at a time.';
    }
    if (!any) return 'Choose how many credits to buy.';
    if (total(qty) < minAmount) return 'The smallest payment is ${Fmt.money(minAmount, currency: currencySymbol)}. Add more credits.';
    return null;
  }

  factory MessageCredits.fromJson(Map<String, dynamic> j) {
    Map<CreditKind, int> counts(dynamic v) {
      final m = mapOf(v);
      return {for (final k in CreditKind.values) k: toInt(m[k.key])};
    }

    final priceMap = mapOf(j['prices']);
    return MessageCredits(
      balances: counts(j['balances']),
      usedThisMonth: counts(j['used_this_month']),
      currency: toStr(j['currency']) ?? 'INR',
      prices: {
        for (final k in CreditKind.values)
          if (priceMap[k.key] is Map) k: CreditPrice.fromJson(mapOf(priceMap[k.key])),
      },
      maxQty: toInt(j['max_qty'], 100000),
      minAmount: toDouble(j['min_amount']) ?? 1,
      canBuy: toBool(j['can_buy']),
      buyNote: toStr(j['buy_note']),
      purchases: listOfMaps(j['purchases']).map(CreditPurchaseRecord.fromJson).toList(),
    );
  }
}

/// A purchase that was started: where to pay for it. Mirrors `POST /api/mobile/merchant/credits/checkout`.
class CreditCheckout {
  const CreditCheckout({required this.url, required this.amount, required this.currency});
  final String url;
  final double amount;
  final String currency;

  factory CreditCheckout.fromJson(Map<String, dynamic> j) =>
      CreditCheckout(url: toStr(j['url']) ?? '', amount: toDouble(j['amount']) ?? 0, currency: toStr(j['currency']) ?? 'INR');
}
