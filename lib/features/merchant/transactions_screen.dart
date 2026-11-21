import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/debouncer.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/states.dart';
import '../../shared/repositories/merchant_repository.dart';
import '../auth/session_controller.dart';
import '../discovery/discovery_widgets.dart';
import 'contact_actions.dart';
import 'edit_sale_sheet.dart';
import 'merchant_providers.dart';
import 'payment_methods.dart';
import 'sale_fields_form.dart';

class TransactionTile extends StatelessWidget {
  const TransactionTile({super.key, required this.tx, required this.currency, this.onPayment, this.onEdit});
  final MerchantTransaction tx;
  final String currency;

  /// Tap on the payment badge: mark a pending sale as paid, or correct the method.
  final VoidCallback? onPayment;

  /// The pencil: correct the amount, vehicle number, discount or payment.
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.md),
      onTap: tx.customerId == null ? null : () => context.push('/merchant/customers/${tx.customerId}'),
      // Top-aligned: a row with a vehicle chip and items is tall, and the name, amount and avatar should still line up.
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        tx.guest
            ? const IconBox(LucideIcons.userRound, size: 40, radius: 12, color: AppColors.slate600, background: AppColors.slate100)
            : Avatar(name: tx.customerName, size: 40, radius: 12),
        const SizedBox(width: Space.md),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Name, with Call and WhatsApp beside it to reach the customer straight from the sale.
          Row(children: [
            Expanded(child: Text(tx.guest ? 'Walk-in guest' : (tx.customerName ?? 'Customer'), style: t.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis)),
            ContactActions(dial: tx.customerDial, size: 28),
            if (onEdit != null)
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Semantics(
                  button: true,
                  label: 'Edit sale',
                  child: InkWell(
                    key: ValueKey('edit-sale-${tx.id}'),
                    onTap: onEdit,
                    borderRadius: BorderRadius.circular(Radii.pill),
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: const BoxDecoration(color: AppColors.slate100, shape: BoxShape.circle),
                      child: const Icon(LucideIcons.pencil, size: 13, color: AppColors.slate600),
                    ),
                  ),
                ),
              ),
          ]),
          const SizedBox(height: 2),
          Text([if (tx.customerPhone != null) tx.customerPhone!, Fmt.dateTime(tx.createdAt), if (tx.staffName != null) tx.staffName!].join(' · '), style: t.bodySmall?.copyWith(color: AppColors.slate500), maxLines: 1, overflow: TextOverflow.ellipsis),
          if (tx.hasDiscount)
            Padding(padding: const EdgeInsets.only(top: 3), child: Text('${Fmt.money(tx.discount, currency: currency)} discount given', style: t.bodySmall?.copyWith(color: AppColors.slate500, fontWeight: FontWeight.w600))),
          if (tx.saleFields.isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 4), child: SaleFieldChips(values: tx.saleFields, dense: true)),
          if (tx.order != null && tx.order!.items.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                '${Fmt.plural(tx.order!.itemCount, 'item')}: ${tx.order!.items.map((l) => l.qty > 1 ? '${l.qty}× ${l.name}' : l.name).join(', ')}${tx.order!.taxAmount > 0 ? ' · incl. ${Fmt.money(tx.order!.taxAmount, currency: currency)} tax' : ''}',
                style: t.bodySmall?.copyWith(color: AppColors.slate600, fontSize: 11.5),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ])),
        const SizedBox(width: Space.sm),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(Fmt.money(tx.amount, currency: currency), style: t.titleSmall),
          const SizedBox(height: 2),
          // Older rows (before points_earned existed) have no figure to show; a guest bill earns none.
          tx.guest
              ? const Pill('No points', color: AppColors.slate100, textColor: AppColors.slate600, small: true)
              : tx.pointsEarned != null
              ? Text('+${Fmt.points(tx.pointsEarned)} pts', style: t.bodySmall?.copyWith(color: AppColors.success, fontWeight: FontWeight.w700))
              : (tx.processed ? const SizedBox.shrink() : const Pill('Points pending', color: AppColors.slate100, textColor: AppColors.slate600, small: true)),
          // How it was paid. Sales from before payment tracking show nothing.
          if (tx.payment != null) Padding(padding: EdgeInsets.only(top: onPayment == null ? 6 : 0), child: PaymentPill(option: tx.payment!, onTap: onPayment)),
        ]),
      ]),
    );
  }
}

class MerchantTransactionsScreen extends ConsumerStatefulWidget {
  const MerchantTransactionsScreen({super.key});
  @override
  ConsumerState<MerchantTransactionsScreen> createState() => _MerchantTransactionsScreenState();
}

class _MerchantTransactionsScreenState extends ConsumerState<MerchantTransactionsScreen> {
  final _search = TextEditingController();

  /// "Customer name, phone, amount or vehicle number" when the industry has sale fields.
  static String _searchHint(List<SaleField> fields) =>
      fields.isEmpty ? 'Customer name, phone or amount' : 'Name, phone, amount or ${fields.map((f) => f.label.toLowerCase()).join(', ')}';
  final _debounce = Debouncer();
  final _scroll = ScrollController();
  TransactionsPage? _page;
  final List<MerchantTransaction> _items = [];
  bool _loading = true;
  bool _more = false;
  Object? _error;
  DateTime? _date;

  /// Payment method the list is narrowed to (`pending`, `cash`…); null shows every sale.
  String? _payment;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 400) _loadMore();
    });
  }

  @override
  void dispose() {
    _search.dispose();
    _debounce.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String? get _dateParam => _date == null ? null : '${_date!.year}-${_date!.month.toString().padLeft(2, '0')}-${_date!.day.toString().padLeft(2, '0')}';

  /// [silent] refreshes in place, e.g. after a payment was marked as received.
  Future<void> _load({bool silent = false}) async {
    final request = ++_request;
    if (!silent) setState(() { _loading = true; _error = null; });
    try {
      final p = await ref.read(merchantRepositoryProvider)!.transactions(q: _search.text, date: _dateParam, payment: _payment);
      if (!mounted || request != _request) return;
      setState(() { _page = p; _items..clear()..addAll(p.items); _loading = false; _error = null; });
    } catch (e) {
      if (!mounted || request != _request) return;
      if (!silent || _page == null) setState(() { _error = e; _loading = false; });
    }
  }

  Future<void> _loadMore() async {
    final p = _page;
    if (_more || _loading || p == null || !p.hasMore) return;
    final request = _request;
    setState(() => _more = true);
    try {
      final n = await ref.read(merchantRepositoryProvider)!.transactions(page: p.page + 1, q: _search.text, date: _dateParam, payment: _payment);
      if (!mounted || request != _request) return;
      setState(() { _page = n; _items.addAll(n.items); });
    } catch (_) {} finally {
      if (mounted) setState(() => _more = false);
    }
  }

  void _filterBy(String? payment) {
    if (payment == _payment) return;
    Haptics.select();
    setState(() => _payment = payment);
    _load();
  }

  /// Correct a recorded sale (amount, vehicle number, discount, payment).
  Future<void> _editSale(MerchantTransaction tx, String currency) async {
    final catalog = ref.read(merchantCatalogProvider).value ?? await ref.read(merchantRepositoryProvider)!.catalog().catchError((_) => const Catalog(currency: '₹', taxEnabled: false, categories: []));
    if (!mounted) return;
    final updated = await showEditSaleSheet(context, ref, tx: tx, currency: currency, catalog: catalog, paymentMethods: _page?.paymentMethods ?? const []);
    if (updated == null || !mounted) return;
    showToast(context, 'Sale updated.');
    ref.invalidate(merchantTransactionsProvider);
    if (tx.customerId != null) ref.invalidate(merchantCustomerSummaryProvider(tx.customerId!));
    final i = _items.indexWhere((x) => x.id == updated.id);
    if (i >= 0) setState(() => _items[i] = updated);
    await _load(silent: true);
  }

  /// Mark a pending sale as paid, or correct how a sale was paid.
  Future<void> _changePayment(MerchantTransaction tx, String currency) async {
    final p = _page;
    if (p == null || !p.tracksPayments) return;
    final picked = await showPaymentSheet(context, options: p.paymentMethods, current: tx.payment, customerName: tx.customerName ?? 'Customer', amount: tx.amount, currency: currency);
    if (picked == null || !mounted) return;
    try {
      final r = await ref.read(merchantRepositoryProvider)!.setSalePayment(tx.id, picked, guest: tx.guest);
      if (!mounted) return;
      Haptics.success();
      showToast(context, r.message);
      ref.invalidate(merchantTransactionsProvider); // the POS home's recent sales
      if (tx.customerId != null) ref.invalidate(merchantCustomerSummaryProvider(tx.customerId!));
      await _load(silent: true);
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currency = ref.watch(sessionProvider).value?.merchant?.currency ?? '₹';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sales'),
        actions: [
          IconButton(
            icon: Icon(_date == null ? LucideIcons.calendar : LucideIcons.calendarDays, color: _date == null ? null : AppColors.blueDeep),
            onPressed: () async {
              final d = await showDatePicker(context: context, firstDate: DateTime(2024), lastDate: DateTime.now(), initialDate: _date ?? DateTime.now());
              setState(() => _date = d);
              _load();
            },
          ),
          if (_date != null) IconButton(icon: const Icon(LucideIcons.x), onPressed: () { setState(() => _date = null); _load(); }),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.sm),
          child: SearchField(controller: _search, hint: _searchHint(ref.watch(merchantCatalogProvider).value?.saleFields ?? const []), onChanged: (_) { setState(() {}); _debounce(_load); }, onClear: () { _search.clear(); _load(); }),
        ),
        if (_page != null && _page!.tracksPayments) Padding(padding: const EdgeInsets.only(bottom: Space.sm), child: _paymentFilters(_page!, currency)),
        // The six totals describe every sale, so they give way to the list while a payment filter is on.
        if (_page != null && _search.text.isEmpty && _payment == null) _summary(_page!, currency),
        Expanded(
          child: RefreshIndicator(
            color: AppColors.blue,
            onRefresh: () => _load(silent: _page != null),
            child: _loading
                ? const SkeletonList(count: 6, height: 72)
                : _error != null
                    ? ListView(children: [ErrorState(error: _error!, onRetry: _load)])
                    : _items.isEmpty
                        ? ListView(children: [
                            _payment == 'pending'
                                ? const EmptyState(icon: LucideIcons.circleCheck, title: 'Nothing to collect', message: 'No sale is waiting for payment.')
                                : const EmptyState(icon: LucideIcons.receipt, title: 'No sales found', message: 'Try a different search, date or payment filter.'),
                          ])
                        : ListView.separated(
                            controller: _scroll,
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, 120),
                            itemCount: _items.length + (_more ? 1 : 0),
                            separatorBuilder: (_, __) => const SizedBox(height: Space.sm),
                            itemBuilder: (_, i) => i < _items.length
                                ? TransactionTile(tx: _items[i], currency: currency, onPayment: _page!.tracksPayments ? () => _changePayment(_items[i], currency) : null, onEdit: _items[i].guest ? null : () => _editSale(_items[i], currency))
                                : const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator(strokeWidth: 2))),
                          ),
          ),
        ),
      ]),
    );
  }

  /// "All · Pending ₹650 · Cash · UPI · Card": one tap narrows the list, with what each one adds up to.
  Widget _paymentFilters(TransactionsPage p, String currency) {
    // For a picked day the day's totals; otherwise everything the shop has recorded.
    final totals = (_date != null ? p.paymentsDay : null) ?? p.paymentsAllTime;
    final shown = totals.where((t) => t.count > 0 || p.paymentMethods.any((o) => o.key == t.option.key)).toList()
      ..sort((a, b) => (b.option.pending ? 1 : 0) - (a.option.pending ? 1 : 0)); // what is owed comes first
    return SizedBox(
      height: 38,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: Space.page),
        children: [
          _PaymentFilterChip(label: 'All', selected: _payment == null, onTap: () => _filterBy(null)),
          for (final t in shown)
            Padding(
              padding: const EdgeInsets.only(left: Space.sm),
              child: _PaymentFilterChip(
                label: t.option.short,
                detail: t.count == 0 ? null : (t.option.pending ? '${Fmt.money(t.amount, currency: currency)} · ${t.count}' : '${t.count}'),
                tone: t.option.tone,
                attention: t.option.pending && t.count > 0,
                selected: _payment == t.option.key,
                onTap: () => _filterBy(_payment == t.option.key ? null : t.option.key),
              ),
            ),
        ],
      ),
    );
  }

  /// Today's (or the picked day's) figures, with the shop's all-time totals below.
  Widget _summary(TransactionsPage p, String currency) {
    // Older servers send no `meta.day`; fall back to the loaded rows.
    final day = _date == null
        ? p.today
        : p.day ?? TodayStats(count: p.total, sales: _items.fold<double>(0.0, (s, x) => s + x.amount), points: _items.fold<int>(0, (s, x) => s + (x.pointsEarned ?? 0)));
    final all = p.allTime;

    Widget row(List<Widget> tiles) => Row(children: [
          for (var i = 0; i < tiles.length; i++) ...[if (i > 0) const SizedBox(width: Space.sm), Expanded(child: tiles[i])],
        ]);

    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.page, Space.xs, Space.page, Space.md),
      child: Column(children: [
        row([
          _SummaryStat(label: _date == null ? "Today's amount" : Fmt.date(_date), value: Fmt.money(day.sales, currency: currency), icon: LucideIcons.trendingUp, color: AppColors.success),
          _SummaryStat(label: _date == null ? "Today's sales" : 'Sales', value: '${day.count}', icon: LucideIcons.receipt, color: AppColors.blueDeep),
          _SummaryStat(label: _date == null ? "Today's points" : 'Points', value: Fmt.points(day.points), icon: LucideIcons.coins, color: AppColors.purple),
        ]),
        if (all != null) ...[
          const SizedBox(height: Space.sm),
          row([
            _SummaryStat(label: 'Total amount', value: Fmt.money(all.sales, currency: currency), icon: LucideIcons.wallet, color: AppColors.success),
            _SummaryStat(label: 'Total sales', value: '${all.count}', icon: LucideIcons.receiptText, color: AppColors.blueDeep),
            _SummaryStat(label: 'Total points', value: Fmt.points(all.points), icon: LucideIcons.award, color: AppColors.purple),
          ]),
        ],
      ]),
    );
  }
}

class _PaymentFilterChip extends StatelessWidget {
  const _PaymentFilterChip({required this.label, required this.selected, required this.onTap, this.detail, this.tone = 'slate', this.attention = false});
  final String label;

  /// Count, or amount and count for what is still owed.
  final String? detail;
  final String tone;
  final bool attention;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = paymentColors(tone);
    final bg = selected ? AppColors.slate900 : (attention ? c.bg : Colors.white);
    final fg = selected ? Colors.white : (attention ? c.fg : AppColors.slate700);
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: detail == null ? label : '$label, $detail',
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 13),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(Radii.pill),
            border: Border.all(color: selected ? AppColors.slate900 : (attention ? c.fg.withValues(alpha: 0.45) : AppColors.hairline)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(label, style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 12.5)),
            if (detail != null) ...[
              const SizedBox(width: 6),
              Text(detail!, style: TextStyle(color: selected ? Colors.white70 : (attention ? c.fg : AppColors.slate500), fontWeight: FontWeight.w700, fontSize: 11.5)),
            ],
          ]),
        ),
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat({required this.label, required this.value, required this.icon, required this.color});
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(Radii.md), border: Border.all(color: AppColors.hairline)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          // Scales down rather than overflowing on narrow phones.
          Flexible(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(label, maxLines: 1, style: t.labelSmall?.copyWith(color: AppColors.slate500, fontSize: 10.5)))),
        ]),
        const SizedBox(height: 3),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: t.titleMedium?.copyWith(fontSize: 15))),
      ]),
    );
  }
}
