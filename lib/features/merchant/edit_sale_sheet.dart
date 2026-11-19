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

/// Correct a recorded sale: the items on the bill (add a service, change a
/// quantity, remove a line), the amount of a plain sale, the industry details
/// (vehicle number), discount and how it was paid. Only what changed is sent.
/// Points already given to the customer are left as they are, exactly like the
/// web "Edit purchase" form; the change goes to the activity log.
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
  late final List<BillLine> _lines = List.of(widget.tx.order?.items ?? const []);
  late String? _payment = widget.tx.payment?.key;
  bool _busy = false;
  bool _showFieldErrors = false;

  static String _plain(double v) => v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(2);
  static double _round(double v) => double.parse(v.toStringAsFixed(2));

  @override
  void dispose() {
    _amount.dispose();
    _discount.dispose();
    super.dispose();
  }

  // ── The bill ──────────────────────────────────────────────────────────────

  /// Items present: the amount is theirs, not typed.
  bool get _itemised => _lines.isNotEmpty;
  bool get _hadItems => (widget.tx.order?.items.isNotEmpty ?? false);

  bool get _linesChanged {
    final before = widget.tx.order?.items ?? const <BillLine>[];
    if (before.length != _lines.length) return true;
    for (var i = 0; i < before.length; i++) {
      if (before[i].itemId != _lines[i].itemId || before[i].name != _lines[i].name || before[i].price != _lines[i].price || before[i].qty != _lines[i].qty) return true;
    }
    return false;
  }

  double get _subtotal => _round(_lines.fold(0.0, (s, l) => s + l.total));
  List<TaxLine> get _taxLines => _itemised ? widget.catalog.effectiveTaxLines : const [];
  List<(TaxLine, double)> get _taxBreakdown => [for (final l in _taxLines) (l, _round(_subtotal * l.percent / 100))];
  double get _taxAmount => _round(_taxBreakdown.fold(0.0, (s, e) => s + e.$2));
  double get _discountValue => _discount.text.trim().isEmpty ? 0.0 : (double.tryParse(_discount.text.trim()) ?? -1);

  /// What the customer pays once the items, tax and discount are applied.
  double get _itemisedTotal {
    final gross = _round(_subtotal + _taxAmount);
    return _round(gross - _discountValue.clamp(0, gross));
  }

  double? get _amountValue => double.tryParse(_amount.text.trim());

  void _setQty(int i, int qty) {
    Haptics.select();
    setState(() {
      if (qty <= 0) {
        _lines.removeAt(i);
      } else {
        _lines[i] = _lines[i].copyWith(qty: qty);
      }
    });
  }

  void _add(BillLine line) {
    Haptics.select();
    setState(() {
      final i = _lines.indexWhere((l) => line.itemId != null ? l.itemId == line.itemId : (l.name == line.name && l.price == line.price));
      if (i >= 0) {
        _lines[i] = _lines[i].copyWith(qty: _lines[i].qty + line.qty);
      } else {
        _lines.add(line);
      }
    });
  }

  Future<void> _pickItem() async {
    final line = await showAddItemSheet(context, catalog: widget.catalog, currency: widget.currency);
    if (line != null && mounted) _add(line);
  }

  // ── Saving ────────────────────────────────────────────────────────────────

  /// Only what differs from the recorded sale.
  Map<String, dynamic> get _changes {
    final out = <String, dynamic>{};
    final tx = widget.tx;
    if (_linesChanged) {
      // An emptied bill is still "a change" (so the button shows), but never a valid one.
      out['items'] = _lines.map((l) => l.toJson()).toList();
      if (_lines.isNotEmpty) {
        out['subtotal'] = _subtotal;
        out['tax_amount'] = _taxAmount;
        if (_taxBreakdown.isNotEmpty) out['tax_breakdown'] = _taxBreakdown.map((e) => '${e.$1.name} ${e.$1.percentLabel} ${Fmt.money(e.$2, currency: widget.currency)}').join(' · ');
      }
    } else if (!_itemised && _amountValue != null && (_amountValue! - tx.amount).abs() >= 0.005) {
      out['purchased_amount'] = _amountValue;
    }
    if (widget.catalog.discountEnabled) {
      final d = _discountValue;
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

  bool get _valid {
    if (_discountValue < 0) return false;
    if (_itemised) return _itemisedTotal > 0;
    if (_hadItems && _lines.isEmpty) return false; // a bill cannot be emptied; remove the sale on the web instead
    return _amountValue != null && _amountValue! > 0;
  }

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

  // ── UI ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final tx = widget.tx;
    final changed = _changes.isNotEmpty;
    final currency = widget.currency;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.only(top: Space.sm, bottom: 2), child: Text('Edit sale', style: t.headlineSmall)),
      Text('${tx.customerName ?? 'Customer'} · ${Fmt.dateTime(tx.createdAt)}', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
      const SizedBox(height: Space.lg),

      // Items: the lines of the bill, with a way to add one more.
      Row(children: [
        Text('Items', style: t.titleSmall),
        const SizedBox(width: 8),
        if (_lines.isNotEmpty) Pill(Fmt.plural(_lines.fold(0, (n, l) => n + l.qty), 'item'), small: true, color: AppColors.infoSoft, textColor: AppColors.blueDeep),
        const Spacer(),
        TextButton.icon(
          key: const ValueKey('edit-sale-add-item'),
          onPressed: widget.catalog.isEmpty && _lines.isEmpty ? _pickItem : _pickItem,
          icon: const Icon(LucideIcons.plus, size: 16),
          label: Text(_lines.isEmpty ? 'Add items' : 'Add item'),
          style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10), visualDensity: VisualDensity.compact),
        ),
      ]),
      if (_lines.isNotEmpty) ...[
        const SizedBox(height: Space.xs),
        SurfaceCard(
          padding: EdgeInsets.zero,
          shadow: false,
          child: Column(children: [
            for (var i = 0; i < _lines.length; i++) ...[
              if (i > 0) const Divider(height: 1, color: AppColors.hairline, indent: Space.md, endIndent: Space.md),
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.md, 10, Space.sm, 10),
                child: Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_lines[i].name, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text('${Fmt.money(_lines[i].price, currency: currency)} each', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
                  ])),
                  _Stepper(key: ValueKey('edit-sale-line-$i'), qty: _lines[i].qty, onChanged: (q) => _setQty(i, q)),
                  const SizedBox(width: Space.sm),
                  SizedBox(width: 64, child: Text(Fmt.money(_lines[i].total, currency: currency), textAlign: TextAlign.right, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w800))),
                ]),
              ),
            ],
            const Divider(height: 1, color: AppColors.hairline),
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.md, 8, Space.md, 10),
              child: Column(children: [
                if (_taxBreakdown.isNotEmpty) ...[
                  _kv(t, 'Subtotal', Fmt.money(_subtotal, currency: currency)),
                  for (final e in _taxBreakdown) _kv(t, '${e.$1.name} (${e.$1.percentLabel})', Fmt.money(e.$2, currency: currency)),
                ],
                if (_discountValue > 0) _kv(t, 'Discount', '− ${Fmt.money(_discountValue, currency: currency)}'),
                Row(children: [
                  Text('Customer pays', style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                  const Spacer(),
                  Text(Fmt.money(_itemisedTotal, currency: currency), key: const ValueKey('edit-sale-total'), style: t.titleMedium),
                ]),
              ]),
            ),
          ]),
        ),
      ] else if (_hadItems) ...[
        const SizedBox(height: Space.xs),
        Text('A bill needs at least one item. Add one back, or delete the sale from the web dashboard.', style: t.bodySmall?.copyWith(color: AppColors.danger, fontWeight: FontWeight.w600)),
      ],
      const SizedBox(height: Space.md),

      if (!_itemised)
        TextField(
          key: const ValueKey('edit-sale-amount'),
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}$'))],
          decoration: InputDecoration(labelText: 'Amount ($currency)', prefixIcon: const Icon(LucideIcons.indianRupee, size: 18), helperText: 'What the customer paid. Add items instead to bill by service.', helperMaxLines: 2),
          onChanged: (_) => setState(() {}),
        ),
      if (widget.catalog.discountEnabled) ...[
        if (!_itemised) const SizedBox(height: Space.md),
        TextField(
          key: const ValueKey('edit-sale-discount'),
          controller: _discount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}$'))],
          decoration: InputDecoration(labelText: 'Discount given ($currency)', hintText: '0', prefixIcon: const Icon(LucideIcons.badgePercent, size: 18)),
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

  Widget _kv(TextTheme t, String k, String v) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(children: [Text(k, style: t.bodySmall?.copyWith(color: AppColors.slate500)), const Spacer(), Text(v, style: t.bodySmall?.copyWith(fontWeight: FontWeight.w700))]),
      );
}

class _Stepper extends StatelessWidget {
  const _Stepper({super.key, required this.qty, required this.onChanged});
  final int qty;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget btn(IconData icon, String label, VoidCallback onTap) => Semantics(
          button: true,
          label: label,
          child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(Radii.pill), child: SizedBox(width: 30, height: 30, child: Icon(icon, size: 15, color: AppColors.slate800))),
        );
    return Container(
      decoration: BoxDecoration(color: AppColors.slate100, borderRadius: BorderRadius.circular(Radii.pill)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        btn(qty == 1 ? LucideIcons.trash2 : LucideIcons.minus, qty == 1 ? 'Remove' : 'One less', () => onChanged(qty - 1)),
        SizedBox(width: 26, child: Text('$qty', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5))),
        btn(LucideIcons.plus, 'One more', () => onChanged(qty + 1)),
      ]),
    );
  }
}

// ── Adding an item ────────────────────────────────────────────────────────────

/// Pick a product or service from the catalogue (searchable), or type a custom
/// line. Resolves to the line to add, or null.
Future<BillLine?> showAddItemSheet(BuildContext context, {required Catalog catalog, required String currency}) {
  return showAppSheet<BillLine>(context, child: _AddItemSheet(catalog: catalog, currency: currency));
}

class _AddItemSheet extends StatefulWidget {
  const _AddItemSheet({required this.catalog, required this.currency});
  final Catalog catalog;
  final String currency;

  @override
  State<_AddItemSheet> createState() => _AddItemSheetState();
}

class _AddItemSheetState extends State<_AddItemSheet> {
  final _search = TextEditingController();
  final _name = TextEditingController();
  final _price = TextEditingController();
  bool _custom = false;

  @override
  void dispose() {
    _search.dispose();
    _name.dispose();
    _price.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final q = _search.text.trim().toLowerCase();
    final cats = widget.catalog.categories.where((c) => c.items.isNotEmpty).toList();
    final hits = <(String, CatalogItem)>[
      for (final c in cats)
        for (final i in c.items)
          if (q.isEmpty || i.name.toLowerCase().contains(q)) (c.name, i),
    ];
    final price = double.tryParse(_price.text.trim());
    final customOk = _name.text.trim().isNotEmpty && price != null && price >= 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.only(top: Space.sm, bottom: Space.md), child: Text(_custom ? 'Custom line' : 'Add to the bill', style: t.headlineSmall)),
      if (_custom) ...[
        TextField(key: const ValueKey('add-item-name'), controller: _name, autofocus: true, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Item'), onChanged: (_) => setState(() {})),
        const SizedBox(height: Space.md),
        TextField(
          key: const ValueKey('add-item-price'),
          controller: _price,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}$'))],
          decoration: InputDecoration(labelText: 'Price (${widget.currency})'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: Space.lg),
        GradientButton(
          key: const ValueKey('add-item-custom-save'),
          label: 'Add to bill',
          icon: LucideIcons.plus,
          onPressed: customOk ? () => Navigator.pop(context, BillLine(name: _name.text.trim(), price: price, qty: 1)) : null,
        ),
        TextButton(onPressed: () => setState(() => _custom = false), child: const Text('Back to the list')),
      ] else ...[
        TextField(
          key: const ValueKey('add-item-search'),
          controller: _search,
          autofocus: widget.catalog.itemCount > 8,
          decoration: InputDecoration(hintText: 'Search ${widget.catalog.itemCount} items', prefixIcon: const Icon(LucideIcons.search, size: 18), isDense: true, suffixIcon: q.isEmpty ? null : IconButton(icon: const Icon(LucideIcons.x, size: 16), onPressed: () { _search.clear(); setState(() {}); })),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: Space.sm),
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.45),
          child: hits.isEmpty
              ? Padding(padding: const EdgeInsets.all(Space.xl), child: Text(widget.catalog.isEmpty ? 'No products or services yet. Add a custom line below.' : 'No item matches "${_search.text}".', textAlign: TextAlign.center, style: t.bodyMedium?.copyWith(color: AppColors.slate500)))
              : ListView.separated(
                  shrinkWrap: true,
                  itemCount: hits.length,
                  separatorBuilder: (_, __) => const Divider(height: 1, color: AppColors.hairline),
                  itemBuilder: (_, i) {
                    final (cat, item) = hits[i];
                    return ListTile(
                      key: ValueKey('add-item-${item.id}'),
                      contentPadding: EdgeInsets.zero,
                      leading: item.image != null ? NetImage(url: item.image, width: 40, height: 40, radius: 12) : IconBox(item.type == 'service' ? LucideIcons.sparkles : LucideIcons.shoppingBag, size: 40, radius: 12, color: item.type == 'service' ? AppColors.purple : AppColors.blueDeep),
                      title: Text(item.name, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                      subtitle: Text(cats.length > 1 ? cat : (item.type == 'service' ? 'Service' : 'Product'), style: t.bodySmall?.copyWith(color: AppColors.slate500)),
                      trailing: Text(item.price > 0 ? Fmt.money(item.price, currency: widget.currency) : 'Price at counter', style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w800, color: item.price > 0 ? AppColors.slate900 : AppColors.warning)),
                      onTap: () {
                        if (item.price > 0) {
                          Navigator.pop(context, BillLine(itemId: item.id, name: item.name, price: item.price, qty: 1));
                        } else {
                          // Priced at the counter: ask for the price, keep the link to the item.
                          setState(() { _custom = true; _name.text = item.name; });
                        }
                      },
                    );
                  },
                ),
        ),
        const SizedBox(height: Space.sm),
        OutlinedButton.icon(
          key: const ValueKey('add-item-custom'),
          onPressed: () => setState(() => _custom = true),
          icon: const Icon(LucideIcons.pencilLine, size: 16),
          label: const Text('Custom line'),
        ),
      ],
      const SizedBox(height: Space.md),
    ]);
  }
}
