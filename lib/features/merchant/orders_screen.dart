import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/debouncer.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/states.dart';
import '../../shared/models/shop_order.dart';
import '../auth/session_controller.dart';
import '../discovery/discovery_widgets.dart';
import 'merchant_providers.dart';
import 'order_alerts.dart';

/// The Orders tab: online orders and bookings customers placed on the shop's page.
/// New ones wait for the shop to accept; accepted ones move to Upcoming until done.
class MerchantOrdersScreen extends ConsumerStatefulWidget {
  const MerchantOrdersScreen({super.key});
  @override
  ConsumerState<MerchantOrdersScreen> createState() => _MerchantOrdersScreenState();
}

class _MerchantOrdersScreenState extends ConsumerState<MerchantOrdersScreen> {
  final _search = TextEditingController();
  final _debounce = Debouncer();
  final _scroll = ScrollController();
  final List<ShopOrder> _items = [];
  final Set<int> _busy = {};
  OrderTab _tab = OrderTab.fresh;
  OrdersPage? _page;
  bool _loading = true;
  bool _more = false;
  Object? _error;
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

  bool get _searching => _search.text.trim().isNotEmpty;

  /// [silent] refreshes in place (after an action, or when the server says something changed).
  Future<void> _load({bool silent = false}) async {
    final request = ++_request;
    if (!silent) setState(() { _loading = true; _error = null; });
    try {
      final p = await ref.read(merchantRepositoryProvider)!.orders(tab: _tab, q: _search.text);
      if (!mounted || request != _request) return;
      setState(() { _page = p; _items..clear()..addAll(p.items); _loading = false; _error = null; });
    } catch (e) {
      if (!mounted || request != _request) return;
      // A background refresh that fails keeps what is on screen.
      if (!silent || _page == null) setState(() { _error = e; _loading = false; });
    }
  }

  Future<void> _loadMore() async {
    final p = _page;
    if (_more || _loading || p == null || !p.hasMore) return;
    final request = _request;
    setState(() => _more = true);
    try {
      final n = await ref.read(merchantRepositoryProvider)!.orders(tab: _tab, page: p.page + 1, q: _search.text);
      if (!mounted || request != _request) return;
      setState(() { _page = n; _items.addAll(n.items); });
    } catch (_) {} finally {
      if (mounted) setState(() => _more = false);
    }
  }

  void _pick(OrderTab tab) {
    if (tab == _tab && !_searching) return;
    Haptics.select();
    _search.clear();
    setState(() => _tab = tab);
    _load();
  }

  Future<void> _act(ShopOrder order, String action) async {
    if (_busy.contains(order.id)) return;
    String? reason;
    if (action == 'cancel') {
      reason = await _askCancel(context, order);
      if (reason == null) return;
    } else if (action == 'complete') {
      if (await _confirmComplete(context, order) != true) return;
    }
    if (!mounted) return;

    setState(() => _busy.add(order.id));
    try {
      final r = await ref.read(merchantRepositoryProvider)!.orderAction(order.id, action, reason: reason);
      if (!mounted) return;
      Haptics.success();
      showToast(context, r.message);
      if (action == 'complete') {
        // A completed order is recorded as a sale, like one made at the counter.
        ref.invalidate(merchantTransactionsProvider);
        ref.invalidate(merchantDashboardProvider);
      }
      ref.read(orderPulseProvider.notifier).check();
      await _load(silent: true);
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
      _load(silent: true); // the order may have changed elsewhere (web dashboard, the customer)
    } finally {
      if (mounted) setState(() => _busy.remove(order.id));
    }
  }

  Future<void> _open(ShopOrder order) async {
    final action = await showAppSheet<String>(context, child: OrderDetailSheet(order: order));
    if (action != null && mounted) _act(order, action);
  }

  @override
  Widget build(BuildContext context) {
    // The pulse notices new and changed orders; refresh quietly when it does.
    ref.listen(orderPulseProvider.select((s) => s.changes), (_, __) => _load(silent: true));

    final page = _page;
    final ordering = page?.ordering;
    final isOwner = ref.watch(sessionProvider).value?.merchant?.isOwner ?? false;
    final neverUsed = page != null && !page.ordering.enabled && page.counts.values.every((n) => n == 0) && !_searching;

    return Scaffold(
      appBar: AppBar(
        // Opened from the Shop tab: back returns there.
        leading: IconButton(tooltip: 'Back to Shop', icon: const Icon(LucideIcons.arrowLeft), onPressed: () => context.go('/merchant/shop')),
        title: const Text('Orders'),
        actions: [
          if (ordering?.enabled == true && ordering?.pageUrl != null)
            IconButton(
              tooltip: 'Share my order page',
              icon: const Icon(LucideIcons.share2),
              onPressed: () => SharePlus.instance.share(ShareParams(text: 'Order and book online: ${ordering!.pageUrl}')),
            ),
          if (isOwner)
            IconButton(
              tooltip: 'Order settings',
              icon: const Icon(LucideIcons.slidersHorizontal),
              onPressed: () async {
                await context.push('/merchant/orders/settings');
                if (mounted) _load(silent: true);
              },
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(children: [
        if (!neverUsed) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.sm),
            child: SearchField(
              controller: _search,
              hint: 'Order number, customer name or phone',
              onChanged: (_) { setState(() {}); _debounce(_load); },
              onClear: () { _search.clear(); setState(() {}); _load(); },
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: Space.page),
              itemCount: OrderTab.values.length,
              separatorBuilder: (_, __) => const SizedBox(width: Space.sm),
              itemBuilder: (_, i) {
                final tab = OrderTab.values[i];
                return _TabChip(
                  label: tab.label,
                  count: page?.count(tab) ?? 0,
                  selected: tab == _tab && !_searching,
                  attention: tab == OrderTab.fresh && (page?.count(tab) ?? 0) > 0,
                  onTap: () => _pick(tab),
                );
              },
            ),
          ),
          const SizedBox(height: Space.md),
        ],
        Expanded(
          child: RefreshIndicator(
            color: AppColors.blue,
            onRefresh: () => _load(silent: true),
            child: _loading
                ? const SkeletonList(count: 5, height: 132)
                : _error != null
                    ? ListView(children: [ErrorState(error: _error!, onRetry: _load)])
                    : neverUsed
                        ? ListView(padding: const EdgeInsets.fromLTRB(Space.page, Space.sm, Space.page, 120), children: [_TurnOnCard(isOwner: isOwner, onSetUp: () async {
                            await context.push('/merchant/orders/settings');
                            if (mounted) _load();
                          })])
                        : _items.isEmpty
                            ? ListView(children: [_empty(page)])
                            : ListView.separated(
                                controller: _scroll,
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, 120),
                                itemCount: _items.length + (_more ? 1 : 0),
                                separatorBuilder: (_, __) => const SizedBox(height: Space.md),
                                itemBuilder: (_, i) => i < _items.length
                                    ? OrderCard(order: _items[i], busy: _busy.contains(_items[i].id), onTap: () => _open(_items[i]), onAction: (a) => _act(_items[i], a))
                                    : const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator(strokeWidth: 2))),
                              ),
          ),
        ),
      ]),
    );
  }

  Widget _empty(OrdersPage? page) {
    if (_searching) {
      return const EmptyState(icon: LucideIcons.search, title: 'No orders found', message: 'Try the order number, or the customer\'s name or phone.');
    }
    final paused = page != null && !page.ordering.enabled;
    return switch (_tab) {
      OrderTab.fresh => EmptyState(
          icon: LucideIcons.bellRing,
          title: 'No new orders',
          message: paused
              ? 'Online orders are switched off, so customers cannot place new ones.'
              : 'New orders and bookings from your page land here, with a sound, while the app is open.',
        ),
      OrderTab.upcoming => const EmptyState(icon: LucideIcons.calendarCheck, title: 'Nothing coming up', message: 'Orders you accept wait here until they are completed.'),
      OrderTab.completed => const EmptyState(icon: LucideIcons.circleCheck, title: 'No completed orders yet', message: 'Completed orders are also recorded in Sales.'),
      OrderTab.cancelled => const EmptyState(icon: LucideIcons.circleX, title: 'No cancelled orders', message: 'Orders you decline or customers cancel show here.'),
    };
  }
}

// ── List pieces ──────────────────────────────────────────────────────────────

class _TabChip extends StatelessWidget {
  const _TabChip({required this.label, required this.count, required this.selected, required this.attention, required this.onTap});
  final String label;
  final int count;
  final bool selected;
  final bool attention;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : AppColors.slate700;
    return Semantics(
      button: true,
      selected: selected,
      label: count > 0 ? '$label, $count' : label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: selected ? AppColors.slate900 : Colors.white,
            borderRadius: BorderRadius.circular(Radii.pill),
            border: Border.all(color: selected ? AppColors.slate900 : AppColors.hairline),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(label, style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 13)),
            if (count > 0) ...[
              const SizedBox(width: 7),
              Container(
                constraints: const BoxConstraints(minWidth: 20),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: attention ? AppColors.voucherRed : (selected ? Colors.white24 : AppColors.slate100),
                  borderRadius: BorderRadius.circular(Radii.pill),
                ),
                child: Text('$count', textAlign: TextAlign.center, style: TextStyle(color: attention || selected ? Colors.white : AppColors.slate600, fontWeight: FontWeight.w800, fontSize: 11)),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

/// Colours and icon for an order's status and kind.
({Color fg, Color bg}) orderStatusColors(String status) => switch (status) {
      'pending' => (fg: AppColors.warning, bg: AppColors.warningSoft),
      'confirmed' => (fg: AppColors.blueDeep, bg: AppColors.infoSoft),
      'ready' => (fg: AppColors.purple, bg: const Color(0xFFF5EDFF)),
      'completed' => (fg: AppColors.success, bg: AppColors.successSoft),
      'cancelled' => (fg: AppColors.danger, bg: AppColors.dangerSoft),
      _ => (fg: AppColors.slate600, bg: AppColors.slate100),
    };

IconData orderKindIcon(String kind) => switch (kind) {
      'booking' => LucideIcons.calendarCheck,
      'enquiry' => LucideIcons.messageCircle,
      _ => LucideIcons.shoppingBag,
    };

/// Wording of each action button, by what the order is.
String orderActionLabel(String action, ShopOrder o) => switch (action) {
      'confirm' => 'Accept',
      'ready' => 'Mark ready',
      'complete' => o.isBooking ? 'Mark done' : 'Complete',
      'cancel' => o.isPending ? 'Decline' : 'Cancel order',
      'refunded' => 'Mark refunded',
      _ => action,
    };

class OrderCard extends StatelessWidget {
  const OrderCard({super.key, required this.order, required this.onTap, required this.onAction, this.busy = false});
  final ShopOrder order;
  final VoidCallback onTap;
  final ValueChanged<String> onAction;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final t = Theme.of(context).textTheme;
    final colors = orderStatusColors(o.status);
    // One clear next step on the card; everything else is in the detail sheet.
    final primary = o.can('confirm') ? 'confirm' : o.can('ready') ? 'ready' : o.can('complete') ? 'complete' : o.can('refunded') ? 'refunded' : null;

    return SurfaceCard(
      onTap: onTap,
      padding: const EdgeInsets.all(Space.lg),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Stack(clipBehavior: Clip.none, children: [
            IconBox(orderKindIcon(o.kind), color: colors.fg, background: colors.bg, size: 42),
            if (o.isNew)
              Positioned(
                right: -2,
                top: -2,
                child: Container(width: 11, height: 11, decoration: BoxDecoration(color: AppColors.voucherRed, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2))),
              ),
          ]),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(o.customerName, style: t.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
              Text('#${o.orderNo}${o.createdText == null ? '' : ' · ${o.createdText}'}', style: t.bodySmall?.copyWith(color: AppColors.slate500), maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
          const SizedBox(width: Space.sm),
          Pill(o.statusLabel, color: colors.bg, textColor: colors.fg, small: true),
        ]),
        const SizedBox(height: Space.md),
        Text(o.itemsText, style: t.bodyMedium?.copyWith(color: AppColors.slate800, fontWeight: FontWeight.w600), maxLines: 2, overflow: TextOverflow.ellipsis),
        if (o.whenText != null) ...[
          const SizedBox(height: 6),
          _Meta(icon: LucideIcons.calendarClock, text: '${o.whenText}${(o.guests ?? 0) > 1 ? ' · ${o.guests} people' : ''}', strong: true),
        ],
        if (o.fulfilment == 'delivery') ...[
          const SizedBox(height: 6),
          _Meta(icon: LucideIcons.truck, text: o.address == null || o.address!.isEmpty ? 'Delivery' : 'Deliver to ${o.address}'),
        ],
        if (o.status == 'cancelled' && (o.cancelReason ?? '').isNotEmpty) ...[
          const SizedBox(height: 6),
          _Meta(icon: LucideIcons.info, text: '${o.cancelledBy == 'customer' ? 'Customer' : 'You'}: ${o.cancelReason}'),
        ],
        const SizedBox(height: Space.md),
        Row(children: [
          if (o.total > 0) ...[
            Text(Fmt.money(o.total, currency: o.currency), style: t.titleMedium?.copyWith(fontSize: 16.5)),
            const SizedBox(width: Space.sm),
          ],
          Flexible(child: _PaymentPill(order: o)),
        ]),
        if (primary != null) ...[
          const SizedBox(height: Space.md),
          Row(children: [
            if (o.can('cancel') && o.isPending) ...[
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger, side: const BorderSide(color: AppColors.slate200), minimumSize: const Size(0, 44)),
                  onPressed: busy ? null : () => onAction('cancel'),
                  child: const Text('Decline'),
                ),
              ),
              const SizedBox(width: Space.sm),
            ],
            Expanded(
              flex: 2,
              child: GradientButton(
                label: orderActionLabel(primary, o),
                height: 44,
                loading: busy,
                gradient: primary == 'confirm' ? AppColors.brandGradient : AppColors.greenGradient,
                onPressed: () => onAction(primary),
              ),
            ),
          ]),
        ],
      ]),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.text, this.strong = false});
  final IconData icon;
  final String text;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.only(top: 2), child: Icon(icon, size: 14, color: strong ? AppColors.blueDeep : AppColors.slate500)),
      const SizedBox(width: 6),
      Expanded(child: Text(text, style: t.bodySmall?.copyWith(color: strong ? AppColors.slate800 : AppColors.slate600, fontWeight: strong ? FontWeight.w700 : FontWeight.w500), maxLines: 2, overflow: TextOverflow.ellipsis)),
    ]);
  }
}

class _PaymentPill extends StatelessWidget {
  const _PaymentPill({required this.order});
  final ShopOrder order;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg, IconData icon) = switch (order.paymentStatus) {
      'paid' => (AppColors.successSoft, AppColors.success, LucideIcons.circleCheck),
      'partial' => (AppColors.infoSoft, AppColors.blueDeep, LucideIcons.wallet),
      'refund_due' => (AppColors.dangerSoft, AppColors.danger, LucideIcons.undo2),
      'refunded' => (AppColors.slate100, AppColors.slate600, LucideIcons.undo2),
      _ => (AppColors.warningSoft, AppColors.warning, LucideIcons.banknote),
    };
    return Pill(order.paymentText(), color: bg, textColor: fg, icon: icon, small: true);
  }
}

class _TurnOnCard extends StatelessWidget {
  const _TurnOnCard({required this.isOwner, required this.onSetUp});
  final bool isOwner;
  final VoidCallback onSetUp;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget point(IconData icon, String title, String text) => Padding(
          padding: const EdgeInsets.only(top: Space.md),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            IconBox(icon, size: 36, color: AppColors.blueDeep),
            const SizedBox(width: Space.md),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: t.titleSmall),
              Text(text, style: t.bodySmall?.copyWith(color: AppColors.slate500)),
            ])),
          ]),
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(Space.xl),
        decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(Radii.lg), boxShadow: Shadows.raised),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(LucideIcons.shoppingBag, color: Colors.white, size: 28),
          const SizedBox(height: Space.md),
          Text('Take orders and bookings online', style: t.titleLarge?.copyWith(color: Colors.white, fontSize: 20)),
          const SizedBox(height: 4),
          Text('Customers order or book straight from your YanoClub page. You accept them here.', style: t.bodyMedium?.copyWith(color: Colors.white.withValues(alpha: 0.92))),
        ]),
      ),
      const SizedBox(height: Space.sm),
      SurfaceCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          point(LucideIcons.calendarCheck, 'Bookings with date and time', 'Appointments, classes, tables, rooms and tickets.'),
          point(LucideIcons.shoppingBag, 'Products with a basket', 'Pickup or delivery, paid online or at the shop.'),
          point(LucideIcons.bellRing, 'A sound for every new order', 'Here and on the web dashboard.'),
          point(LucideIcons.coins, 'Points like any other sale', 'Completed orders reward your members automatically.'),
          const SizedBox(height: Space.xl),
          if (isOwner)
            GradientButton(label: 'Set up online orders', icon: LucideIcons.arrowRight, onPressed: onSetUp)
          else
            Text('Ask the shop owner to switch on online orders.', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
        ]),
      ),
    ]);
  }
}

// ── Detail sheet ─────────────────────────────────────────────────────────────

/// Everything about one order. Pops with the action the merchant chose, if any.
class OrderDetailSheet extends StatelessWidget {
  const OrderDetailSheet({super.key, required this.order});
  final ShopOrder order;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final t = Theme.of(context).textTheme;
    final colors = orderStatusColors(o.status);
    final digits = o.customerPhoneDigits;
    final hasPhone = digits != null && digits.length >= 8;

    Widget row(String label, String value, {bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text(label, style: (bold ? t.titleSmall : t.bodyMedium)?.copyWith(color: bold ? null : AppColors.slate600))),
            const SizedBox(width: Space.md),
            Text(value, style: bold ? t.titleSmall : t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
          ]),
        );

    Widget fact(IconData icon, String label, String value) => Padding(
          padding: const EdgeInsets.only(bottom: Space.md),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 17, color: AppColors.slate500),
            const SizedBox(width: Space.md),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: t.labelSmall?.copyWith(color: AppColors.slate500)),
              Text(value, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600, color: AppColors.slate800)),
            ])),
          ]),
        );

    final secondary = [for (final a in o.actions) if (a != 'cancel') a];

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      const SizedBox(height: Space.sm),
      Row(children: [
        IconBox(orderKindIcon(o.kind), color: colors.fg, background: colors.bg, size: 46),
        const SizedBox(width: Space.md),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${o.kind == 'purchase' ? 'Order' : o.typeLabel} #${o.orderNo}', style: t.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
          Text(o.createdText == null ? 'Online order' : 'Placed ${o.createdText}', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
        ])),
        Pill(o.statusLabel, color: colors.bg, textColor: colors.fg),
      ]),
      const SizedBox(height: Space.lg),

      // Customer
      Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(color: AppColors.slate50, borderRadius: BorderRadius.circular(Radii.md), border: Border.all(color: AppColors.hairline)),
        child: Row(children: [
          Avatar(name: o.customerName, size: 42, radius: 13),
          const SizedBox(width: Space.md),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(o.customerName, style: t.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
            Text([if (o.customerPhone != null) o.customerPhone!, o.customerId == null ? 'Guest' : 'Member'].join(' · '), style: t.bodySmall?.copyWith(color: AppColors.slate500)),
          ])),
          if (hasPhone) ...[
            _RoundAction(icon: LucideIcons.phone, color: AppColors.blueDeep, tooltip: 'Call', onTap: () => _launch(context, 'tel:+$digits')),
            const SizedBox(width: Space.sm),
            _RoundAction(icon: LucideIcons.messageCircle, color: AppColors.success, tooltip: 'WhatsApp', onTap: () => _launch(context, 'https://wa.me/$digits')),
          ],
        ]),
      ),
      const SizedBox(height: Space.lg),

      if (o.whenText != null) fact(LucideIcons.calendarClock, 'When', o.whenText!),
      if ((o.guests ?? 0) > 0) fact(LucideIcons.users, 'People', '${o.guests}'),
      if (o.kind == 'purchase' && o.fulfilment != null) fact(o.fulfilment == 'delivery' ? LucideIcons.truck : LucideIcons.store, o.fulfilment == 'delivery' ? 'Delivery to' : 'Collection', o.fulfilment == 'delivery' ? (o.address ?? 'Address not given') : 'Pickup at the shop'),
      for (final a in o.answers) fact(LucideIcons.messageSquareText, a.label, a.value),
      if ((o.note ?? '').isNotEmpty) fact(LucideIcons.stickyNote, 'Note from the customer', o.note!),
      if (o.status == 'cancelled') fact(LucideIcons.circleX, o.cancelledBy == 'customer' ? 'Cancelled by the customer' : 'Cancelled by the shop', (o.cancelReason ?? '').isEmpty ? 'No reason given' : o.cancelReason!),

      // Bill
      const Divider(height: Space.xl, color: AppColors.hairline),
      for (final i in o.items)
        row('${i.qty > 1 ? '${i.qty} × ' : ''}${i.name}${i.units > 1 ? ' (× ${i.units})' : ''}', i.lineTotal > 0 ? Fmt.money(i.lineTotal, currency: o.currency) : '—'),
      if (o.deliveryFee > 0) row('Delivery', Fmt.money(o.deliveryFee, currency: o.currency)),
      if (o.total > 0) ...[
        const SizedBox(height: 4),
        row('Total', Fmt.money(o.total, currency: o.currency), bold: true),
      ],
      const SizedBox(height: Space.sm),
      Align(alignment: Alignment.centerLeft, child: _PaymentPill(order: o)),
      if (o.balanceDue > 0 && o.amountPaid > 0 && o.status != 'cancelled')
        Padding(
          padding: const EdgeInsets.only(top: Space.sm),
          child: Text('Collect ${Fmt.money(o.balanceDue, currency: o.currency)} from the customer.', style: t.bodySmall?.copyWith(color: AppColors.slate600)),
        ),

      // Actions
      if (o.actions.isNotEmpty) ...[
        const SizedBox(height: Space.xl),
        for (final a in secondary)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: a == secondary.first
                ? GradientButton(label: orderActionLabel(a, o), gradient: a == 'confirm' ? AppColors.brandGradient : AppColors.greenGradient, onPressed: () => Navigator.pop(context, a))
                : OutlinedButton(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50), side: const BorderSide(color: AppColors.slate200)),
                    onPressed: () => Navigator.pop(context, a),
                    child: Text(orderActionLabel(a, o)),
                  ),
          ),
        if (o.can('cancel'))
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.danger, minimumSize: const Size(0, 46)),
            onPressed: () => Navigator.pop(context, 'cancel'),
            child: Text(orderActionLabel('cancel', o)),
          ),
      ],
      const SizedBox(height: Space.sm),
    ]);
  }

  static Future<void> _launch(BuildContext context, String url) async {
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication).catchError((_) => false);
    if (!ok && context.mounted) showToast(context, 'Could not open that on this device.', error: true);
  }
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({required this.icon, required this.color, required this.tooltip, required this.onTap});
  final IconData icon;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Material(
          color: color.withValues(alpha: 0.1),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Padding(padding: const EdgeInsets.all(11), child: Icon(icon, size: 18, color: color)),
          ),
        ),
      );
}

/// Asks why an order is being declined or cancelled. Returns the reason ('' when
/// left blank), or null when the merchant backed out.
Future<String?> _askCancel(BuildContext context, ShopOrder o) {
  final reason = TextEditingController();
  final paid = o.amountPaid > 0;
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(o.isPending ? 'Decline this ${o.isBooking ? 'booking' : 'order'}?' : 'Cancel this ${o.isBooking ? 'booking' : 'order'}?'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          paid
              ? '${o.customerName} paid ${Fmt.money(o.amountPaid, currency: o.currency)} online. You will need to refund it yourself.'
              : '${o.customerName} will be told it is cancelled.',
          style: const TextStyle(color: AppColors.slate600),
        ),
        const SizedBox(height: Space.md),
        TextField(
          controller: reason,
          maxLength: 300,
          maxLines: 2,
          minLines: 1,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Reason (shown to the customer)', hintText: 'Fully booked, out of stock…', counterText: ''),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Keep it')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
          onPressed: () => Navigator.pop(c, reason.text.trim()),
          child: Text(o.isPending ? 'Decline' : 'Cancel order'),
        ),
      ],
    ),
  );
}

Future<bool?> _confirmComplete(BuildContext context, ShopOrder o) => showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(o.isBooking ? 'Mark this booking as done?' : 'Complete this order?'),
        content: Text(
          [
            if (o.balanceDue > 0) 'Collect ${Fmt.money(o.balanceDue, currency: o.currency)} from ${o.customerName} first.',
            if (o.total > 0) o.customerId == null ? 'It will be marked as paid.' : 'It is recorded as a sale and ${o.customerName} gets their points.',
          ].join(' '),
          style: const TextStyle(color: AppColors.slate600),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Not yet')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(o.isBooking ? 'Mark done' : 'Complete')),
        ],
      ),
    );
