import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../shared/repositories/merchant_repository.dart';
import '../auth/session_controller.dart';

/// A bill parked at the counter: the customer stepped away, the cashier serves
/// the next one and comes back to this later.
///
/// Nothing is sent to the server while a bill is on hold: no sale, no points.
/// It lives on this phone only (per shop) and survives closing the app.
class HeldSale {
  const HeldSale({
    required this.id,
    required this.heldAt,
    required this.itemsMode,
    this.amountText = '',
    this.lines = const [],
    this.extras = const [],
    this.customer,
    this.saleFields = const {},
    this.discount = 0,
    this.payment,
    this.staffId,
    this.idempotencyKey,
  });

  final String id;
  final DateTime heldAt;

  /// Built from catalogue items (true) or a typed amount (false).
  final bool itemsMode;
  final String amountText;
  final List<BillLine> lines;

  /// Extra charges added on the confirm step (a title and an amount each).
  final List<BillLine> extras;
  final PosCustomer? customer;
  final Map<String, String> saleFields;
  final double discount;
  final String? payment;
  final int? staffId;

  /// Kept when a submit was already attempted, so resuming can never record the sale twice.
  final String? idempotencyKey;

  /// Bill before tax and discount (tax depends on the shop's current rate, so it is not stored).
  double get subtotal => (itemsMode ? lines.fold(0.0, (s, l) => s + l.total) : (double.tryParse(amountText) ?? 0)) + extras.fold(0.0, (s, l) => s + l.total);
  int get itemCount => lines.fold(0, (n, l) => n + l.qty);

  /// What tells two held bills apart at a glance: the customer, else the vehicle, else the items.
  String get title {
    if (customer != null) return customer!.name;
    final detail = saleFields.values.where((v) => v.trim().isNotEmpty).firstOrNull;
    return detail ?? 'No customer yet';
  }

  String get subtitle {
    final parts = <String>[
      if (customer != null) ...saleFields.values.where((v) => v.trim().isNotEmpty),
      if (itemsMode && lines.isNotEmpty) lines.map((l) => l.qty > 1 ? '${l.qty}× ${l.name}' : l.name).join(', '),
    ];
    return parts.join(' · ');
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'held_at': heldAt.toIso8601String(),
        'items_mode': itemsMode,
        'amount_text': amountText,
        'lines': lines.map((l) => l.toJson()).toList(),
        if (extras.isNotEmpty) 'extras': extras.map((l) => l.toJson()).toList(),
        if (customer != null) 'customer': customer!.toJson(),
        'sale_fields': saleFields,
        'discount': discount,
        if (payment != null) 'payment': payment,
        if (staffId != null) 'staff_id': staffId,
        if (idempotencyKey != null) 'idempotency_key': idempotencyKey,
      };

  factory HeldSale.fromJson(Map<String, dynamic> j) => HeldSale(
        id: toStr(j['id']) ?? '',
        heldAt: DateTime.tryParse(toStr(j['held_at']) ?? '') ?? DateTime.now(),
        itemsMode: toBool(j['items_mode']),
        amountText: toStr(j['amount_text']) ?? '',
        lines: listOfMaps(j['lines']).map(BillLine.fromJson).where((l) => l.name.isNotEmpty).toList(),
        extras: listOfMaps(j['extras']).map(BillLine.fromJson).where((l) => l.name.isNotEmpty).toList(),
        customer: j['customer'] is Map ? PosCustomer.fromJson(mapOf(j['customer'])) : null,
        saleFields: {for (final e in mapOf(j['sale_fields']).entries) e.key: e.value?.toString() ?? ''},
        discount: toDouble(j['discount']) ?? 0,
        payment: toStr(j['payment']),
        staffId: j['staff_id'] == null ? null : toInt(j['staff_id']),
        idempotencyKey: toStr(j['idempotency_key']),
      );
}

/// Bills on hold for the signed-in shop, newest first. Saved on the phone after every change.
class HeldSales extends Notifier<List<HeldSale>> {
  static const maxHeld = 30;

  String? _key;
  String get _prefsKey => 'held_sales_$_key';

  @override
  List<HeldSale> build() {
    _key = ref.watch(sessionProvider).value?.merchant?.businessKey;
    if (_key != null && _key!.isNotEmpty) _restore(_key!);
    return const [];
  }

  Future<void> _restore(String forKey) async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString('held_sales_$forKey');
      if (raw == null || forKey != _key) return;
      final saved = (jsonDecode(raw) as List).whereType<Map>().map((m) => HeldSale.fromJson(mapOf(m))).where((h) => h.id.isNotEmpty).toList();
      // Anything held while the restore was running stays on top.
      state = [...state, ...saved.where((s) => state.every((h) => h.id != s.id))];
    } catch (_) {
      // Unreadable storage: start with none rather than block the counter.
    }
  }

  Future<void> _save() async {
    if (_key == null || _key!.isEmpty) return;
    try {
      await (await SharedPreferences.getInstance()).setString(_prefsKey, jsonEncode(state.map((h) => h.toJson()).toList()));
    } catch (_) {}
  }

  /// False when the list is full.
  bool hold(HeldSale sale) {
    if (state.length >= maxHeld) return false;
    state = [sale, ...state.where((h) => h.id != sale.id)];
    _save();
    return true;
  }

  void remove(String id) {
    state = state.where((h) => h.id != id).toList();
    _save();
  }
}

final heldSalesProvider = NotifierProvider<HeldSales, List<HeldSale>>(HeldSales.new);

/// The list of bills on hold. Pops with the bill to resume; removing one asks first.
class HeldSalesSheet extends ConsumerWidget {
  const HeldSalesSheet({super.key, required this.currency, required this.totalOf});
  final String currency;

  /// What the customer would pay for a held bill today (tax and discount applied).
  final double Function(HeldSale) totalOf;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final held = ref.watch(heldSalesProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.only(top: Space.sm, bottom: 2),
        child: Text('Bills on hold', style: t.headlineSmall),
      ),
      Text('Tap a bill to continue it. Held bills stay on this phone and earn nothing until you confirm the sale.', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
      const SizedBox(height: Space.md),
      if (held.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.xl),
          child: Text('No bills on hold.', textAlign: TextAlign.center, style: t.bodyMedium?.copyWith(color: AppColors.slate500)),
        ),
      for (final h in held)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.sm),
          child: Material(
            color: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.md), side: const BorderSide(color: AppColors.hairline)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: ValueKey('held-${h.id}'),
              onTap: () => closeAppSheet(context, h),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Space.md, Space.md, 4, Space.md),
                child: Row(children: [
                  h.customer != null ? Avatar(name: h.customer!.name, size: 40, radius: 12) : const IconBox(LucideIcons.receipt, size: 40, radius: 12, color: AppColors.slate500),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(h.title, style: t.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                      if (h.subtitle.isNotEmpty) Text(h.subtitle, style: t.bodySmall?.copyWith(color: AppColors.slate600), maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text('Held ${Fmt.relative(h.heldAt)}', style: t.bodySmall?.copyWith(color: AppColors.slate400)),
                    ]),
                  ),
                  const SizedBox(width: Space.sm),
                  Text(Fmt.money(totalOf(h), currency: currency), style: t.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                  IconButton(
                    tooltip: 'Remove this bill',
                    icon: const Icon(LucideIcons.trash2, size: 18, color: AppColors.slate400),
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (d) => AlertDialog(
                          title: const Text('Remove this bill?'),
                          content: Text('${h.title} · ${Fmt.money(totalOf(h), currency: currency)}. It was never recorded as a sale.'),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Keep')),
                            TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Remove')),
                          ],
                        ),
                      );
                      if (ok == true) ref.read(heldSalesProvider.notifier).remove(h.id);
                    },
                  ),
                ]),
              ),
            ),
          ),
        ),
    ]);
  }
}
