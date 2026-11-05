import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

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
import 'merchant_providers.dart';
import 'sale_fields_form.dart';

class TransactionTile extends StatelessWidget {
  const TransactionTile({super.key, required this.tx, required this.currency});
  final MerchantTransaction tx;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.md),
      onTap: tx.customerId == null ? null : () => context.push('/merchant/customers/${tx.customerId}'),
      child: Row(children: [
        Avatar(name: tx.customerName, size: 40, radius: 12),
        const SizedBox(width: Space.md),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tx.customerName ?? 'Customer', style: t.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
          Text([if (tx.customerPhone != null) tx.customerPhone!, Fmt.dateTime(tx.createdAt), if (tx.staffName != null) tx.staffName!].join(' · '), style: t.bodySmall?.copyWith(color: AppColors.slate500), maxLines: 1, overflow: TextOverflow.ellipsis),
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
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(Fmt.money(tx.amount, currency: currency), style: t.titleSmall),
          // Older rows (before points_earned existed) have no figure to show.
          tx.pointsEarned != null
              ? Text('+${Fmt.points(tx.pointsEarned)} pts', style: t.bodySmall?.copyWith(color: AppColors.success, fontWeight: FontWeight.w700))
              : (tx.processed ? const SizedBox.shrink() : const Pill('Pending', color: AppColors.warningSoft, textColor: AppColors.warning, small: true)),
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

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final p = await ref.read(merchantRepositoryProvider)!.transactions(q: _search.text, date: _dateParam);
      if (!mounted) return;
      setState(() { _page = p; _items..clear()..addAll(p.items); _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e; _loading = false; });
    }
  }

  Future<void> _loadMore() async {
    final p = _page;
    if (_more || _loading || p == null || !p.hasMore) return;
    setState(() => _more = true);
    try {
      final n = await ref.read(merchantRepositoryProvider)!.transactions(page: p.page + 1, q: _search.text, date: _dateParam);
      if (!mounted) return;
      setState(() { _page = n; _items.addAll(n.items); });
    } catch (_) {} finally {
      if (mounted) setState(() => _more = false);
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
        if (_page != null && _search.text.isEmpty) _summary(_page!, currency),
        Expanded(
          child: RefreshIndicator(
            color: AppColors.blue,
            onRefresh: _load,
            child: _loading
                ? const SkeletonList(count: 6, height: 72)
                : _error != null
                    ? ListView(children: [ErrorState(error: _error!, onRetry: _load)])
                    : _items.isEmpty
                        ? ListView(children: const [EmptyState(icon: LucideIcons.receipt, title: 'No sales found', message: 'Try a different search or date.')])
                        : ListView.separated(
                            controller: _scroll,
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, 120),
                            itemCount: _items.length + (_more ? 1 : 0),
                            separatorBuilder: (_, __) => const SizedBox(height: Space.sm),
                            itemBuilder: (_, i) => i < _items.length ? TransactionTile(tx: _items[i], currency: currency) : const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator(strokeWidth: 2))),
                          ),
          ),
        ),
      ]),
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
