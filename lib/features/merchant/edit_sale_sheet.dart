import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../shared/repositories/merchant_repository.dart';
import '../auth/session_controller.dart';
import 'payment_methods.dart';
import 'sale_fields_form.dart';

/// Correct a recorded sale: amount (not on itemised bills), the industry
/// details (vehicle number), discount and how it was paid. Only what was changed
/// is sent. Points already given to the customer are left as they are, exactly
/// like the web "Edit purchase" form; the change goes to the activity log.
///
/// Resolves to the updated sale, or null when nothing was saved.
Future<MerchantTransaction?> showEditSaleSheet(
  BuildContext context,
  WidgetRef ref, {
  required MerchantTransaction tx,
  required String currency,
  required Catalog catalog,
  List<PaymentOption> paymentMethods = const [],
}) {
  return showAppSheet<MerchantTransaction>(
    context,
    child: _EditSaleSheet(tx: tx, currency: currency, catalog: catalog, paymentMethods: paymentMethods, repo: ref.read(merchantRepositoryProvider)!),
  );
}

class _EditSaleSheet extends StatefulWidget {
  const _EditSaleSheet({required this.tx, required this.currency, required this.catalog, required this.paymentMethods, required this.repo});
  final MerchantTransaction tx;
  final String currency;
  final Catalog catalog;
  final List<PaymentOption> paymentMethods;
  final MerchantRepository repo;

  @override
  State<_EditSaleSheet> createState() => _EditSaleSheetState();
}

class _EditSaleSheetState extends State<_EditSaleSheet> {
  late final _amount = TextEditingController(text: _plain(widget.tx.amount));
  late final _discount = TextEditingController(text: widget.tx.hasDiscount ? _plain(widget.tx.discount!) : '');
  late final Map<String, String> _fields = {for (final f in widget.tx.saleFields) f.key: f.value};
  late String? _payment = widget.tx.payment?.key;
  bool _busy = false;
  bool _showFieldErrors = false;

  /// An itemised bill's amount is the sum of its items; it is shown but not typed over.
  bool get _itemised => widget.tx.order != null && widget.tx.order!.items.isNotEmpty;

  static String _plain(double v) => v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(2);

  @override
  void dispose() {
    _amount.dispose();
    _discount.dispose();
    super.dispose();
  }

  double? get _amountValue => double.tryParse(_amount.text.trim());

  /// Only what differs from the recorded sale.
  Map<String, dynamic> get _changes {
    final out = <String, dynamic>{};
    final tx = widget.tx;
    if (!_itemised && _amountValue != null && (_amountValue! - tx.amount).abs() >= 0.005) out['purchased_amount'] = _amountValue;
    if (widget.catalog.discountEnabled) {
      final d = _discount.text.trim().isEmpty ? 0.0 : (double.tryParse(_discount.text.trim()) ?? -1);
      if (d >= 0 && (d - (tx.discount ?? 0)).abs() >= 0.005) out['discount_amount'] = d;
    }
    if (widget.catalog.saleFields.isNotEmpty) {
      final before = {for (final f in tx.saleFields) f.key: f.value.trim()};
      final after = {for (final f in widget.catalog.saleFields) f.key: (_fields[f.key] ?? '').trim()};
      if (after.entries.any((e) => (before[e.key] ?? '') != e.value)) out['extra_fields'] = after;
    }
    if (widget.paymentMethods.isNotEmpty && _payment != null && _payment != tx.payment?.key) out['payment_method'] = _payment;
    return out;
  }

  bool get _valid => (_itemised || (_amountValue != null && _amountValue! > 0)) && (_discount.text.trim().isEmpty || (double.tryParse(_discount.text.trim()) ?? -1) >= 0);

  Future<void> _save() async {
    if (SaleFieldsForm.missing(widget.catalog.saleFields, _fields).isNotEmpty) {
      setState(() => _showFieldErrors = true);
      return;
    }
    final changes = _changes;
    if (changes.isEmpty) {
      Navigator.pop(context);
      return;
    }
    setState(() => _busy = true);
    try {
      final r = await widget.repo.updateSale(widget.tx.id, changes);
      if (!mounted) return;
      Haptics.success();
      Navigator.pop(context, r.sale);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showToast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final tx = widget.tx;
    final changed = _changes.isNotEmpty;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.only(top: Space.sm, bottom: 2), child: Text('Edit sale', style: t.headlineSmall)),
      Text('${tx.customerName ?? 'Customer'} · ${Fmt.dateTime(tx.createdAt)}', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
      const SizedBox(height: Space.lg),
      TextField(
        key: const ValueKey('edit-sale-amount'),
        controller: _amount,
        enabled: !_itemised,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}$'))],
        decoration: InputDecoration(
          labelText: 'Amount (${widget.currency})',
          prefixIcon: const Icon(LucideIcons.indianRupee, size: 18),
          helperText: _itemised ? 'Itemised bill: the amount comes from its ${Fmt.plural(tx.order!.itemCount, 'item')}.' : 'What the customer paid.',
          helperMaxLines: 2,
        ),
        onChanged: (_) => setState(() {}),
      ),
      if (widget.catalog.discountEnabled) ...[
        const SizedBox(height: Space.md),
        TextField(
          key: const ValueKey('edit-sale-discount'),
          controller: _discount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}$'))],
          decoration: InputDecoration(labelText: 'Discount given (${widget.currency})', hintText: '0', prefixIcon: const Icon(LucideIcons.badgePercent, size: 18)),
          onChanged: (_) => setState(() {}),
        ),
      ],
      if (widget.catalog.saleFields.isNotEmpty) ...[
        const SizedBox(height: Space.md),
        SaleFieldsForm(fields: widget.catalog.saleFields, values: _fields, showErrors: _showFieldErrors, onChanged: (k, v) => setState(() => _fields[k] = v)),
      ],
      if (widget.paymentMethods.isNotEmpty) ...[
        const SizedBox(height: Space.md),
        SurfaceCard(
          padding: const EdgeInsets.all(Space.lg),
          shadow: false,
          child: PaymentMethodPicker(options: widget.paymentMethods, selected: _payment, onChanged: (k) => setState(() => _payment = k)),
        ),
      ],
      const SizedBox(height: Space.md),
      Row(children: [
        const Icon(LucideIcons.info, size: 15, color: AppColors.slate400),
        const SizedBox(width: 8),
        Expanded(child: Text('Points already given to the customer stay as they are. The change is kept in your activity log.', style: t.bodySmall?.copyWith(color: AppColors.slate500))),
      ]),
      const SizedBox(height: Space.lg),
      GradientButton(
        key: const ValueKey('edit-sale-save'),
        label: changed ? 'Save changes' : 'Nothing changed',
        icon: LucideIcons.check,
        loading: _busy,
        onPressed: changed && _valid && !_busy ? _save : null,
      ),
      const SizedBox(height: Space.md),
    ]);
  }
}
