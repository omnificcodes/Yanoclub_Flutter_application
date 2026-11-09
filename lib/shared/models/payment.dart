import '../../core/utils/format.dart';

/// How a sale was paid: Cash, UPI, Card, Payment pending…
/// The list comes from the server (`config/payment_methods.php`), so a new method
/// needs no app release.
class PaymentOption {
  const PaymentOption({required this.key, required this.label, required this.short, this.pending = false, this.tone = 'slate'});
  final String key;

  /// Full name on the sale screen ("UPI / GPay").
  final String label;

  /// Name on chips and badges ("UPI").
  final String short;

  /// The money has not been received yet.
  final bool pending;

  /// Colour hint: green | blue | purple | amber | teal | slate.
  final String tone;

  static PaymentOption? fromJson(dynamic j) {
    if (j is! Map) return null;
    final key = toStr(j['key']);
    if (key == null || key.isEmpty) return null;
    final label = toStr(j['label']) ?? key;
    return PaymentOption(key: key, label: label, short: toStr(j['short']) ?? label, pending: toBool(j['pending']), tone: toStr(j['tone']) ?? 'slate');
  }

  static List<PaymentOption> listFrom(dynamic v) => [
        if (v is List)
          for (final e in v)
            if (fromJson(e) case final o?) o,
      ];
}

/// Sales and amount for one payment method over a period.
class PaymentTotal {
  const PaymentTotal({required this.option, required this.count, required this.amount});
  final PaymentOption option;
  final int count;
  final double amount;

  static List<PaymentTotal> listFrom(dynamic v) => [
        if (v is List)
          for (final e in v)
            if (PaymentOption.fromJson(e) case final o?) PaymentTotal(option: o, count: toInt(e['count']), amount: toDouble(e['amount']) ?? 0),
      ];
}

/// Money still to collect: sales marked "payment pending".
class PendingPayments {
  const PendingPayments({this.count = 0, this.amount = 0});
  final int count;
  final double amount;
  bool get any => count > 0;

  static const none = PendingPayments();

  factory PendingPayments.fromJson(dynamic j) => j is Map ? PendingPayments(count: toInt(j['count']), amount: toDouble(j['amount']) ?? 0) : none;
}
