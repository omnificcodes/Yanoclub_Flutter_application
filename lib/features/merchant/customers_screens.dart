import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../../shared/models/loyalty.dart';
import '../../shared/repositories/auth_repository.dart';
import '../../shared/repositories/merchant_repository.dart';
import '../auth/session_controller.dart';
import '../discovery/discovery_widgets.dart';
import '../stamp_cards/stamp_card_widgets.dart';
import 'industry.dart';
import 'contact_actions.dart';
import 'customer_insights.dart';
import 'merchant_providers.dart';

// ── Lookup sheet (phone search → register) ──────────────────────────────────

class CustomerLookupSheet extends ConsumerStatefulWidget {
  const CustomerLookupSheet({super.key, this.allowGuest = false});

  /// Offer "walk-in guest" (resolves to [PosCustomer.guest]): a bill with no customer, no points.
  final bool allowGuest;
  @override
  ConsumerState<CustomerLookupSheet> createState() => _CustomerLookupSheetState();
}

class _CustomerLookupSheetState extends ConsumerState<CustomerLookupSheet> {
  // One box: a mobile number, a vehicle number or a name. The server search covers all three;
  // a full mobile number is also looked up directly so a new customer can be registered on the spot.
  final _query = TextEditingController();
  final _name = TextEditingController();
  final _debounce = Debouncer(delay: const Duration(milliseconds: 350));
  Country _country = Country.fallback.first;
  List<CustomerMatch>? _matches;
  PosCustomer? _phoneHit;
  bool _searching = false;
  bool _searched = false;
  bool _registering = false;
  String? _error;

  @override
  void dispose() {
    _query.dispose();
    _name.dispose();
    _debounce.dispose();
    super.dispose();
  }

  String get _text => _query.text.trim();
  String get _digits => _query.text.replaceAll(RegExp(r'\D'), '');

  /// A full mobile number was typed (so "not found" can offer to register them).
  bool get _isPhone => _digits.length >= 7 && _digits.length >= _text.replaceAll(RegExp(r'[\s\-+()]'), '').length;

  Future<void> _search() async {
    final q = _text;
    if (q.length < 2) {
      setState(() { _matches = null; _phoneHit = null; _searched = false; _error = null; });
      return;
    }
    setState(() { _searching = true; _error = null; });
    final repo = ref.read(merchantRepositoryProvider)!;
    List<CustomerMatch>? matches;
    PosCustomer? hit;
    try {
      try {
        matches = await repo.searchCustomers(q);
      } on ApiException catch (e) {
        if (e.isNetwork) rethrow;
        matches = null; // an older server without the search: the number lookup below still works
      }
      if (_isPhone && (matches == null || matches.isEmpty)) hit = await repo.findByPhone(_digits);
      if (!mounted || q != _text) return;
      setState(() { _matches = matches; _phoneHit = hit; _searched = true; });
    } on ApiException catch (e) {
      if (mounted && q == _text) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  /// Everyone the typed text points at, best first, without repeats.
  List<PosCustomer> get _results {
    final out = <PosCustomer>[];
    final seen = <int>{};
    for (final m in _matches ?? const <CustomerMatch>[]) {
      if (seen.add(m.customer.id)) out.add(m.customer);
    }
    final hit = _phoneHit;
    if (hit != null && seen.add(hit.id)) out.add(hit);
    return out;
  }

  String? _vehicleOf(PosCustomer c) {
    final m = (_matches ?? const <CustomerMatch>[]).where((m) => m.customer.id == c.id && m.sets.isNotEmpty).firstOrNull;
    return m == null ? null : saleFieldSetLabel(m.sets.first);
  }

  Future<void> _register() async {
    setState(() { _registering = true; _error = null; });
    try {
      final c = await ref.read(merchantRepositoryProvider)!.registerCustomer(name: _name.text.trim(), phone: _digits, countryCode: _country.dialCode);
      Haptics.success();
      if (mounted) Navigator.pop(context, c);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _registering = false);
    }
  }

  Widget _row(PosCustomer c, {String? detail, Key? key}) {
    final t = Theme.of(context).textTheme;
    return ListTile(
      key: key,
      contentPadding: EdgeInsets.zero,
      leading: Avatar(name: c.name, size: 40, radius: 12),
      title: Text(c.name, style: t.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [if (detail != null) detail, Fmt.maskPhone(c.phone), '${Fmt.points(c.points)} pts', if (c.visits != null) c.visitsText].join(' · '),
        style: t.bodySmall?.copyWith(color: AppColors.slate500),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.slate400),
      onTap: () => Navigator.pop(context, c),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final recent = ref.watch(recentCustomersProvider);
    final results = _results;
    final showNew = _searched && _isPhone && results.isEmpty && !_searching;
    final nothing = _searched && !_isPhone && results.isEmpty && !_searching && _text.length >= 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(padding: const EdgeInsets.only(top: Space.sm, bottom: 2), child: Text('Find customer', style: t.headlineSmall)),
        Text('Type a mobile number, a vehicle number or a name.', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
        const SizedBox(height: Space.md),
        TextField(
          key: const ValueKey('lookup-query'),
          controller: _query,
          autofocus: true,
          textInputAction: TextInputAction.search,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(
            hintText: 'Mobile, vehicle number or name',
            prefixIcon: const Icon(LucideIcons.search, size: 20),
            suffixIcon: _searching
                ? const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)))
                : (_text.isEmpty ? null : IconButton(icon: const Icon(LucideIcons.x, size: 16), onPressed: () { _query.clear(); _search(); })),
          ),
          onChanged: (_) {
            setState(() {});
            _debounce(_search);
          },
          // Enter picks the only match straight away (a scanner or a keyboard-driven desk).
          onSubmitted: (_) {
            if (results.length == 1) Navigator.pop(context, results.first);
          },
        ),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: Space.md), child: InlineError(error: ApiException(_error!))),
        const SizedBox(height: Space.sm),
        if (results.isNotEmpty) ...[
          for (final c in results.take(8)) _row(c, detail: _vehicleOf(c), key: ValueKey('lookup-hit-${c.id}')),
        ] else if (showNew) ...[
          Container(
            padding: const EdgeInsets.all(Space.md),
            decoration: BoxDecoration(color: AppColors.infoSoft, borderRadius: BorderRadius.circular(Radii.md)),
            child: Row(children: [
              const Icon(LucideIcons.userPlus, color: AppColors.blueDeep, size: 20),
              const SizedBox(width: Space.sm),
              Expanded(child: Text('No customer with ${_country.flag} +${_country.dialCode} $_digits yet. Add a name to register them and link them to your shop.', style: t.bodySmall?.copyWith(color: AppColors.slate700))),
            ]),
          ),
          const SizedBox(height: Space.md),
          Row(children: [
            InkWell(
              borderRadius: BorderRadius.circular(Radii.md),
              onTap: () async {
                final c = await showAppSheet<Country>(context, child: Column(children: [for (final c in Country.fallback) ListTile(leading: Text(c.flag, style: const TextStyle(fontSize: 22)), title: Text(c.name), trailing: Text('+${c.dialCode}'), onTap: () => Navigator.pop(context, c))]));
                if (c != null) setState(() => _country = c);
              },
              child: Container(height: 56, padding: const EdgeInsets.symmetric(horizontal: 12), decoration: BoxDecoration(border: Border.all(color: AppColors.slate200), borderRadius: BorderRadius.circular(Radii.md)), child: Row(children: [Text(_country.flag, style: const TextStyle(fontSize: 20)), const SizedBox(width: 4), Text('+${_country.dialCode}', style: const TextStyle(fontWeight: FontWeight.w700))])),
            ),
            const SizedBox(width: Space.sm),
            Expanded(child: TextField(key: const ValueKey('lookup-name'), controller: _name, autofocus: true, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(hintText: 'Customer name', prefixIcon: Icon(LucideIcons.user, size: 20)), onChanged: (_) => setState(() {}), onSubmitted: (_) { if (_name.text.trim().length >= 2 && !_registering) _register(); })),
          ]),
          const SizedBox(height: Space.md),
          GradientButton(label: 'Register & continue', icon: LucideIcons.userPlus, loading: _registering, onPressed: _name.text.trim().length >= 2 ? _register : null, height: 50),
        ] else if (nothing) ...[
          Padding(padding: const EdgeInsets.symmetric(vertical: Space.sm), child: Text('No customer matches "$_text". Type their mobile number to find or register them.', style: t.bodySmall?.copyWith(color: AppColors.slate500))),
        ] else if (_text.isEmpty && recent.isNotEmpty) ...[
          Text('Recent', style: t.labelLarge?.copyWith(color: AppColors.slate500)),
          const SizedBox(height: Space.xs),
          for (final c in recent.take(6)) _row(c),
        ],
        if (widget.allowGuest) ...[
          const SizedBox(height: Space.sm),
          const Divider(height: 1, color: AppColors.hairline),
          ListTile(
            key: const ValueKey('lookup-guest'),
            contentPadding: const EdgeInsets.symmetric(vertical: 4),
            leading: const IconBox(LucideIcons.userRound, size: 40, radius: 12, color: AppColors.slate600, background: AppColors.slate100),
            title: Text('Walk-in guest', style: t.titleSmall),
            subtitle: Text('Bill only: no points, no rewards, no messages.', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
            trailing: const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.slate400),
            onTap: () => Navigator.pop(context, PosCustomer.guest),
          ),
        ],
        const SizedBox(height: Space.sm),
      ],
    );
  }
}
// ── Customers tab ───────────────────────────────────────────────────────────

class MerchantCustomersScreen extends ConsumerStatefulWidget {
  const MerchantCustomersScreen({super.key});
  @override
  ConsumerState<MerchantCustomersScreen> createState() => _MerchantCustomersScreenState();
}

class _MerchantCustomersScreenState extends ConsumerState<MerchantCustomersScreen> {
  final _search = TextEditingController();
  final _debounce = Debouncer(delay: const Duration(milliseconds: 400));
  final _scroll = ScrollController();
  final List<PosCustomer> _items = [];
  PosCustomer? _phoneHit;

  /// Server search results (name, mobile or vehicle); null while browsing the list or on an older server.
  List<CustomerMatch>? _matches;
  int _page = 1;
  int _lastPage = 1;
  bool _loading = true;
  bool _more = false;
  Object? _error;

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

  Future<void> _load() async {
    final repo = ref.read(merchantRepositoryProvider);
    if (repo == null) return; // signed out meanwhile
    setState(() { _loading = true; _error = null; _phoneHit = null; _matches = null; });
    try {
      final typed = _search.text.trim();
      if (typed.length >= 2) {
        try {
          final found = await repo.searchCustomers(typed);
          if (!mounted || typed != _search.text.trim()) return;
          setState(() { _matches = found; _loading = false; });
          return;
        } on ApiException catch (e) {
          // A server without the search: fall back to the full-number lookup and the loaded list.
          if (e.isNetwork) rethrow;
        }
      }
      final digits = _search.text.replaceAll(RegExp(r'\D'), '');
      if (digits.length >= 7) {
        final hit = await repo.findByPhone(digits);
        if (!mounted) return;
        setState(() { _phoneHit = hit; _items.clear(); _loading = false; });
        return;
      }
      final p = await repo.customers();
      if (!mounted) return;
      setState(() { _items..clear()..addAll(p.items); _page = p.page; _lastPage = p.lastPage; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e; _loading = false; });
    }
  }

  Future<void> _loadMore() async {
    if (_more || _loading || _page >= _lastPage || _search.text.isNotEmpty) return;
    setState(() => _more = true);
    try {
      final p = await ref.read(merchantRepositoryProvider)!.customers(page: _page + 1);
      if (!mounted) return;
      setState(() { _items.addAll(p.items); _page = p.page; _lastPage = p.lastPage; });
    } catch (_) {} finally {
      if (mounted) setState(() => _more = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _search.text.trim().toLowerCase();
    final matches = _matches;
    final visible = matches != null
        ? matches.map((m) => m.customer).toList()
        : (q.isEmpty || _phoneHit != null ? _items : _items.where((c) => c.name.toLowerCase().contains(q) || (c.phone ?? '').contains(q)).toList());
    final saleFields = ref.watch(merchantCatalogProvider).value?.saleFields ?? const <SaleField>[];
    final byVehicle = saleFields.any((f) => f.key == 'vehicle_number');
    return Scaffold(
      appBar: AppBar(
        title: const Text('Customers'),
        actions: [
          IconButton(icon: const Icon(LucideIcons.scanLine), tooltip: 'Scan QR', onPressed: () => context.push('/merchant/scan')),
          IconButton(
            icon: const Icon(LucideIcons.userPlus),
            tooltip: 'Add customer',
            onPressed: () async {
              final c = await showAppSheet<PosCustomer>(context, child: const CustomerLookupSheet());
              if (c != null && context.mounted) {
                ref.read(recentCustomersProvider.notifier).push(c);
                context.push('/merchant/customers/${c.id}');
              }
            },
          ),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.md),
          child: SearchField(controller: _search, hint: byVehicle ? 'Name, mobile or vehicle number' : 'Name or mobile number', onChanged: (_) { setState(() {}); _debounce(_load); }, onClear: () { _search.clear(); _load(); }),
        ),
        Expanded(
          child: RefreshIndicator(
            color: AppColors.blue,
            onRefresh: _load,
            child: _loading
                ? const SkeletonList(count: 6, height: 72)
                : _error != null
                    ? ListView(children: [ErrorState(error: _error!, onRetry: _load)])
                    : (_phoneHit == null && visible.isEmpty)
                        ? ListView(children: [EmptyState(icon: LucideIcons.users, title: q.isEmpty ? 'No customers yet' : 'No match', message: q.isEmpty ? 'Customers appear here after their first sale or scan.' : (matches != null ? (byVehicle ? 'No customer with that name, number or vehicle.' : 'No customer with that name or number.') : 'Enter the full mobile number to search all customers.'))])
                        : ListView.separated(
                            controller: _scroll,
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, 120),
                            itemCount: (_phoneHit != null ? 1 : visible.length) + (_more ? 1 : 0),
                            separatorBuilder: (_, __) => const SizedBox(height: Space.sm),
                            itemBuilder: (_, i) {
                              if (_phoneHit != null) return _CustomerRow(c: _phoneHit!);
                              if (i >= visible.length) return const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator(strokeWidth: 2)));
                              return _CustomerRow(c: visible[i], sets: matches == null ? const [] : matches[i].sets);
                            },
                          ),
          ),
        ),
      ]),
    );
  }
}

class _CustomerRow extends ConsumerWidget {
  const _CustomerRow({required this.c, this.sets = const []});
  final PosCustomer c;

  /// The customer's vehicles when the row came from a search (the matching one first).
  final List<SaleFieldSet> sets;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    return SurfaceCard(
      padding: const EdgeInsets.all(Space.md),
      onTap: () {
        ref.read(recentCustomersProvider.notifier).push(c);
        context.push('/merchant/customers/${c.id}');
      },
      child: Row(children: [
        Avatar(name: c.name, size: 42, radius: 12),
        const SizedBox(width: Space.md),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(c.name, style: t.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
          Text(Fmt.maskPhone(c.phone), style: t.bodySmall?.copyWith(color: AppColors.slate500)),
          if (sets.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Row(children: [
                const Icon(LucideIcons.carFront, size: 13, color: AppColors.slate600),
                const SizedBox(width: 5),
                Flexible(child: Text('${saleFieldSetLabel(sets.first)}${sets.length > 1 ? '  +${sets.length - 1}' : ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall?.copyWith(color: AppColors.slate700, fontWeight: FontWeight.w700, fontSize: 11.5))),
              ]),
            ),
        ])),
        ContactActions(phone: c.phone, countryCode: c.countryCode, size: 34),
        const SizedBox(width: Space.md),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(Fmt.points(c.points), style: t.titleSmall?.copyWith(color: AppColors.blueDeep)),
          Text('points', style: t.bodySmall?.copyWith(color: AppColors.slate400, fontSize: 11)),
        ]),
      ]),
    );
  }
}

// ── Customer detail: balance, redeem, stamps, history ──────────────────────

class MerchantCustomerDetailScreen extends ConsumerStatefulWidget {
  const MerchantCustomerDetailScreen({super.key, required this.customerId});
  final int customerId;
  @override
  ConsumerState<MerchantCustomerDetailScreen> createState() => _MerchantCustomerDetailScreenState();
}

class _MerchantCustomerDetailScreenState extends ConsumerState<MerchantCustomerDetailScreen> {
  int? _poppedStampCard;

  void _refresh() {
    ref.invalidate(merchantClaimablesProvider(widget.customerId));
    ref.invalidate(merchantCustomerStampsProvider(widget.customerId));
    ref.invalidate(merchantCustomerActivityProvider(widget.customerId));
    ref.invalidate(merchantCustomerSummaryProvider(widget.customerId));
    ref.invalidate(merchantTransactionsProvider);
  }

  /// True while a reward action (stamp, redeem, cashback) is in flight. A second
  /// tap during that window is ignored so one tap can never issue twice.
  bool _acting = false;

  Future<void> _run(Future<String> Function() fn, {String? success}) async {
    if (_acting) return;
    setState(() => _acting = true);
    try {
      final msg = await fn();
      Haptics.success();
      _refresh();
      if (mounted) showToast(context, success ?? msg);
    } on ApiException catch (e) {
      Haptics.medium();
      if (mounted) showToast(context, e.message, error: true);
      _refresh();
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.customerId;
    final claim = ref.watch(merchantClaimablesProvider(id));
    final stamps = ref.watch(merchantCustomerStampsProvider(id));
    final activity = ref.watch(merchantCustomerActivityProvider(id));
    final m = ref.watch(sessionProvider).value?.merchant;
    final recent = ref.watch(recentCustomersProvider).where((c) => c.id == id).firstOrNull;
    final name = recent?.name ?? activity.value?['name']?.toString() ?? 'Customer';
    final t = Theme.of(context).textTheme;
    // Session expired or signed out while open: the router redirects on the
    // next frame; render nothing instead of force-unwrapping a null repository.
    final repo = ref.watch(merchantRepositoryProvider);
    if (repo == null) return const SizedBox.shrink();

    return Scaffold(
      appBar: AppBar(title: Text(name), actions: [IconButton(icon: const Icon(LucideIcons.refreshCw, size: 20), onPressed: _refresh)]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.page, Space.sm, Space.page, Space.md),
          child: GradientButton(label: 'New sale for $name', icon: LucideIcons.plus, onPressed: () => context.push('/merchant/sale?customer=$id')),
        ),
      ),
      body: RefreshIndicator(
        color: AppColors.blue,
        onRefresh: () async {
          _refresh();
          await ref.read(merchantClaimablesProvider(id).future).catchError((_) => const Claimables(availablePoints: 0, expiredPoints: 0, currency: '₹', valuePerPoint: 0));
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, 120),
          children: [
            claim.when(
              loading: () => const SkeletonCard(height: 120),
              error: (e, _) => ErrorState(error: e, compact: true, onRetry: _refresh),
              data: (c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Container(
                  padding: const EdgeInsets.all(Space.xl),
                  decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(Radii.xl)),
                  child: Row(children: [
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Available points', style: t.labelMedium?.copyWith(color: Colors.white70)),
                      Text(Fmt.points(c.availablePoints), style: t.displaySmall?.copyWith(color: Colors.white, fontSize: 40)),
                      if (c.valuePerPoint > 0) Text('= ${Fmt.money(c.availablePoints * c.valuePerPoint, currency: c.currency)}', style: t.bodySmall?.copyWith(color: Colors.white70)),
                    ])),
                    if (recent != null)
                      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Text(Fmt.maskPhone(recent.phone), style: t.bodySmall?.copyWith(color: Colors.white70)),
                        if (recent.visits != null) Text(recent.visitsText, style: t.bodySmall?.copyWith(color: Colors.white70)),
                        if (c.expiredPoints > 0) Text('${Fmt.points(c.expiredPoints)} expired', style: t.bodySmall?.copyWith(color: Colors.white70)),
                        Padding(padding: const EdgeInsets.only(top: Space.sm), child: ContactActions(phone: recent.phone, countryCode: recent.countryCode, size: 36, onDark: true)),
                      ]),
                  ]),
                ),
                const SizedBox(height: Space.md),
                Row(children: [
                  Expanded(child: OutlinedButton.icon(
                    onPressed: c.availablePoints <= 0 ? null : () => _redeemPoints(context, c, repo),
                    icon: const Icon(LucideIcons.coins, size: 18),
                    label: const Text('Redeem points'),
                  )),
                  const SizedBox(width: Space.sm),
                  Expanded(child: OutlinedButton.icon(
                    onPressed: () => _redeemVoucherByCode(context, c, repo),
                    icon: const Icon(LucideIcons.ticket, size: 18),
                    label: const Text('Voucher code'),
                  )),
                ]),

                if (c.vouchers.isNotEmpty) ...[
                  const SectionHeader(title: 'Vouchers to redeem', padding: EdgeInsets.only(top: Space.xl, bottom: Space.sm)),
                  for (final v in c.vouchers)
                    _RedeemRow(
                      icon: v['type'] == 'scratch' ? LucideIcons.sparkles : LucideIcons.ticket,
                      color: AppColors.voucherRed,
                      title: toStr(v['name']) ?? 'Voucher',
                      subtitle: '${toStr(v['unique_id'])}${v['expiry_date'] != null ? ' · till ${v['expiry_date']}' : ''}',
                      action: 'Redeem',
                      onTap: () => _confirm(context, 'Redeem "${v['name']}"?', 'The customer should show this voucher (${v['unique_id']}) now.', () => _run(() => repo.claimVoucher(customerId: id, assignmentId: toInt(v['id']), uniqueId: toStr(v['unique_id']) ?? ''))),
                    ),
                ],
                if (c.cashbacks.isNotEmpty) ...[
                  const SectionHeader(title: 'Cashback', padding: EdgeInsets.only(top: Space.xl, bottom: Space.sm)),
                  for (final cb in c.cashbacks)
                    _RedeemRow(
                      icon: LucideIcons.banknote,
                      color: AppColors.success,
                      title: '${toStr(cb['name'])} · ${Fmt.money(toDouble(cb['value']), currency: c.currency)}',
                      subtitle: toBool(cb['is_available']) ? (cb['minimum_purchase_amount'] != null ? 'Min bill ${Fmt.money(toDouble(cb['minimum_purchase_amount']), currency: c.currency)}' : 'Available now') : 'Available from ${cb['available_at']}',
                      action: 'Use',
                      enabled: toBool(cb['is_available']),
                      onTap: () => _confirm(context, 'Use ${Fmt.money(toDouble(cb['value']), currency: c.currency)} cashback?', 'Deduct it from today\'s bill.', () => _run(() async { await repo.claimCashback(customerId: id, customerCashbackId: toInt(cb['id'])); return 'Cashback applied'; })),
                    ),
                ],
                if (c.catalog.any((p) => toInt(p['required_points']) > 0 || toBool(p['visit_based']))) ...[
                  const SectionHeader(title: 'Rewards catalogue', padding: EdgeInsets.only(top: Space.xl, bottom: Space.sm)),
                  for (final p in c.catalog.where((p) => toInt(p['required_points']) > 0 || toBool(p['visit_based'])))
                    _RedeemRow(
                      icon: LucideIcons.gift,
                      color: AppColors.purple,
                      title: toStr(p['name']) ?? '',
                      subtitle: p['status'] != null
                          ? 'Already ${p['status']}'
                          : (toBool(p['visit_based']) ? '${p['total_visits']} / ${p['required_visits']} visits' : '${Fmt.points(p['required_points'])} points'),
                      action: 'Claim',
                      enabled: p['status'] == null && (toBool(p['visit_based']) ? toBool(p['visit_eligible']) : c.availablePoints >= toInt(p['required_points'])),
                      onTap: () => _confirm(context, 'Give "${p['name']}"?', toBool(p['visit_based']) ? 'Free on visits.' : 'Deducts ${Fmt.points(p['required_points'])} points.', () => _run(() => repo.claimCatalog(customerId: id, productServiceId: toInt(p['id'])))),
                    ),
                ],
              ]),
            ),

            // Everything this shop knows about the customer
            ref.watch(merchantCustomerSummaryProvider(id)).when(
                  loading: () => const Padding(padding: EdgeInsets.only(top: Space.lg), child: SkeletonCard(height: 200)),
                  error: (e, _) => Padding(padding: const EdgeInsets.only(top: Space.lg), child: InlineError(error: e, onRetry: _refresh)),
                  data: (s) => CustomerInsights(summary: s),
                ),

            // Stamp cards
            stamps.when(
              loading: () => const Padding(padding: EdgeInsets.only(top: Space.lg), child: SkeletonCard(height: 160)),
              error: (e, _) => Padding(padding: const EdgeInsets.only(top: Space.lg), child: InlineError(error: e, onRetry: _refresh)),
              data: (cards) => cards.isEmpty
                  ? const SizedBox.shrink()
                  : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      const SectionHeader(title: 'Stamp cards', padding: EdgeInsets.only(top: Space.xl, bottom: Space.sm)),
                      for (final s in cards)
                        Padding(
                          padding: const EdgeInsets.only(bottom: Space.md),
                          child: StampCardTile(
                            stampIcon: IndustryTheme.of(ref.watch(sessionProvider).value?.merchant?.category).stampIcon,
                            name: s.name,
                            total: s.totalStamps,
                            filled: s.filledStamps,
                            finalReward: s.finalReward,
                            status: s.status,
                            animateLast: _poppedStampCard == s.stampCardId,
                            milestones: s.milestones.map((m) => (count: toInt(m['count']), reward: toStr(m['reward']) ?? '')).toList(),
                            trailing: s.isClaimed
                                ? const Pill('Redeemed', color: Colors.white54, textColor: AppColors.slate600)
                                : s.isComplete
                                    ? FilledButton(
                                        style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.success, minimumSize: const Size(0, 34), padding: const EdgeInsets.symmetric(horizontal: 12)),
                                        onPressed: () => _confirm(context, 'Give the reward?', s.finalReward ?? 'Mark this card as redeemed.', () => _run(() async { await repo.claimStampCard(customerId: id, stampCardId: s.stampCardId); return 'Stamp card redeemed'; })),
                                        child: const Text('Give reward'),
                                      )
                                    : FilledButton.icon(
                                        style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.blueDeep, minimumSize: const Size(0, 34), padding: const EdgeInsets.symmetric(horizontal: 12)),
                                        onPressed: () => _run(() async {
                                          final r = await repo.markStamp(customerId: id, stampCardId: s.stampCardId, count: s.filledStamps + 1);
                                          setState(() => _poppedStampCard = s.stampCardId);
                                          return toBool(r['completed']) ? 'Card complete! Reward is ready.' : 'Stamp added (${r['filled_stamps']}/${s.totalStamps})';
                                        }),
                                        icon: const Icon(LucideIcons.plus, size: 16),
                                        label: const Text('Stamp'),
                                      ),
                          ),
                        ),
                    ]),
            ),

            // History
            activity.maybeWhen(
              data: (a) {
                final purchases = listOfMaps(a['purchases']);
                final claims = listOfMaps(a['claims']);
                final rows = [
                  ...purchases.map((p) => ActivityItem(id: 'p${p['id']}', type: 'purchase', title: ['Purchase', ...(p['extra_fields'] is Map ? mapOf(p['extra_fields']).values.map((v) => v.toString()).where((v) => v.isNotEmpty) : const <String>[])].join(' · '), amount: toDouble(p['purchased_amount']), createdAt: Fmt.parseDate(p['created_at']))),
                  ...claims.map((c) => ActivityItem(id: 'c${c['id']}', type: 'redeemed', title: toStr(c['comment']) ?? 'Redeemed', points: toInt(c['points']), createdAt: Fmt.parseDate(c['created_at']))),
                ]..sort((x, y) => (y.createdAt ?? DateTime(0)).compareTo(x.createdAt ?? DateTime(0)));
                if (rows.isEmpty) return const SizedBox.shrink();
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const SectionHeader(title: 'History at your shop', padding: EdgeInsets.only(top: Space.lg, bottom: Space.sm)),
                  SurfaceCard(
                    padding: const EdgeInsets.symmetric(horizontal: Space.md),
                    child: Column(children: [
                      for (final r in rows.take(15))
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: IconBox(r.type == 'purchase' ? LucideIcons.receipt : LucideIcons.arrowUpRight, size: 36, color: r.type == 'purchase' ? AppColors.slate600 : AppColors.voucherRed),
                          title: Text(r.title, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(Fmt.dateTime(r.createdAt), style: t.bodySmall?.copyWith(color: AppColors.slate500)),
                          trailing: Text(r.type == 'purchase' ? Fmt.money(r.amount, currency: m?.currency ?? '₹') : '−${Fmt.points(r.points)} pts', style: t.titleSmall),
                        ),
                    ]),
                  ),
                ]);
              },
              orElse: () => const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirm(BuildContext context, String title, String body, Future<void> Function() action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(title: Text(title), content: Text(body), actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Confirm'))]),
    );
    if (ok == true) await action();
  }

  Future<void> _redeemPoints(BuildContext context, Claimables c, MerchantRepository repo) async {
    final ctrl = TextEditingController();
    final points = await showAppSheet<int>(
      context,
      child: StatefulBuilder(builder: (ctx, setS) {
        final n = int.tryParse(ctrl.text) ?? 0;
        final valid = n > 0 && n <= c.availablePoints;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.only(top: Space.sm, bottom: Space.xs), child: Text('Redeem points', style: Theme.of(ctx).textTheme.headlineSmall)),
          Text('${Fmt.points(c.availablePoints)} available${c.valuePerPoint > 0 ? ' · 1 point = ${Fmt.money(c.valuePerPoint, currency: c.currency, compactDecimals: false)}' : ''}', style: const TextStyle(color: AppColors.slate500)),
          const SizedBox(height: Space.lg),
          TextField(controller: ctrl, autofocus: true, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly], decoration: const InputDecoration(hintText: 'Points to redeem', prefixIcon: Icon(LucideIcons.coins, size: 20)), onChanged: (_) => setS(() {})),
          if (n > 0 && c.valuePerPoint > 0) Padding(padding: const EdgeInsets.only(top: Space.sm), child: Text('= ${Fmt.money(n * c.valuePerPoint, currency: c.currency)} off the bill', style: const TextStyle(color: AppColors.success, fontWeight: FontWeight.w700))),
          const SizedBox(height: Space.lg),
          Row(children: [
            for (final p in [100, 250, 500].where((p) => p <= c.availablePoints)) Padding(padding: const EdgeInsets.only(right: 8), child: ActionChip(label: Text('$p'), onPressed: () { ctrl.text = '$p'; setS(() {}); })),
            Padding(padding: const EdgeInsets.only(right: 8), child: ActionChip(label: const Text('All'), onPressed: () { ctrl.text = '${c.availablePoints}'; setS(() {}); })),
          ]),
          const SizedBox(height: Space.lg),
          GradientButton(label: 'Redeem', onPressed: valid ? () => Navigator.pop(ctx, n) : null, gradient: AppColors.greenGradient),
        ]);
      }),
    );
    if (points == null) return;
    await _run(() async {
      final d = await repo.claimPoints(customerId: widget.customerId, points: points);
      return '${Fmt.points(d['claimed_points'])} points redeemed';
    });
  }

  Future<void> _redeemVoucherByCode(BuildContext context, Claimables c, MerchantRepository repo) async {
    final ctrl = TextEditingController();
    final code = await showAppSheet<String>(
      context,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.only(top: Space.sm, bottom: Space.xs), child: Text('Voucher code', style: Theme.of(context).textTheme.headlineSmall)),
        const Text('Type the VA- code shown on the customer\'s voucher.', style: TextStyle(color: AppColors.slate500)),
        const SizedBox(height: Space.lg),
        TextField(controller: ctrl, autofocus: true, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(hintText: 'VA-XXXXXXXX', prefixIcon: Icon(LucideIcons.ticket, size: 20))),
        const SizedBox(height: Space.lg),
        GradientButton(label: 'Redeem voucher', onPressed: () => Navigator.pop(context, ctrl.text.trim().toUpperCase())),
      ]),
    );
    if (code == null || code.isEmpty) return;
    final match = c.vouchers.where((v) => (toStr(v['unique_id']) ?? '').toUpperCase() == (code.startsWith('VA-') ? code : 'VA-$code')).firstOrNull;
    if (match == null) {
      if (context.mounted) showToast(context, 'No pending voucher with that code for this customer.', error: true);
      return;
    }
    await _run(() => repo.claimVoucher(customerId: widget.customerId, assignmentId: toInt(match['id']), uniqueId: code));
  }
}

class _RedeemRow extends StatelessWidget {
  const _RedeemRow({required this.icon, required this.color, required this.title, required this.subtitle, required this.action, required this.onTap, this.enabled = true});
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final String action;
  final VoidCallback onTap;
  final bool enabled;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.sm),
      child: SurfaceCard(
        padding: const EdgeInsets.all(Space.md),
        child: Row(children: [
          IconBox(icon, color: color, size: 38),
          const SizedBox(width: Space.md),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: t.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis), Text(subtitle, style: t.bodySmall?.copyWith(color: AppColors.slate500), maxLines: 1, overflow: TextOverflow.ellipsis)])),
          FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(0, 36), padding: const EdgeInsets.symmetric(horizontal: 14)), onPressed: enabled ? onTap : null, child: Text(action)),
        ]),
      ),
    );
  }
}
