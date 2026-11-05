import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/states.dart';
import '../../shared/models/shop_order.dart';
import 'customer_providers.dart';

/// Orders and bookings the customer placed on shops' pages. Each one opens its
/// live status page (cancel, pay the balance, contact the shop).
class MyOrdersScreen extends ConsumerWidget {
  const MyOrdersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(customerOrdersProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Orders & bookings')),
      body: RefreshIndicator(
        color: AppColors.blue,
        onRefresh: () => ref.refresh(customerOrdersProvider.future).then((_) {}).catchError((_) {}),
        child: orders.when(
          loading: () => const SkeletonList(count: 4, height: 112),
          error: (e, _) => ListView(children: [ErrorState(error: e, onRetry: () => ref.invalidate(customerOrdersProvider))]),
          data: (list) => list.isEmpty
              ? ListView(children: [
                  EmptyState(
                    icon: LucideIcons.shoppingBag,
                    title: 'No orders yet',
                    message: 'Order products or book a service from a shop\'s page and follow it here.',
                    actionLabel: 'Find shops',
                    action: () => context.go('/explore'),
                  ),
                ])
              : ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(Space.page, Space.sm, Space.page, Space.xxxl),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: Space.md),
                  itemBuilder: (_, i) => FadeSlideIn(index: i.clamp(0, 8), child: CustomerOrderCard(order: list[i])),
                ),
        ),
      ),
    );
  }
}

class CustomerOrderCard extends StatelessWidget {
  const CustomerOrderCard({super.key, required this.order});
  final CustomerOrder order;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final t = Theme.of(context).textTheme;
    final (Color fg, Color bg) = switch (o.status) {
      'pending' || 'awaiting_payment' => (AppColors.warning, AppColors.warningSoft),
      'confirmed' => (AppColors.blueDeep, AppColors.infoSoft),
      'ready' => (AppColors.purple, const Color(0xFFF5EDFF)),
      'completed' => (AppColors.success, AppColors.successSoft),
      'cancelled' => (AppColors.danger, AppColors.dangerSoft),
      _ => (AppColors.slate600, AppColors.slate100),
    };
    final payment = switch (o.paymentStatus) {
      'paid' => 'Paid',
      'partial' => '${Fmt.money(o.balanceDue, currency: o.currency)} due at the shop',
      'refund_due' => 'Refund on its way',
      'refunded' => 'Refunded',
      _ => o.total > 0 && o.status != 'cancelled' ? 'Pay at the shop' : null,
    };

    return SurfaceCard(
      onTap: o.trackingUrl == null ? null : () => _open(context, o.trackingUrl!),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Avatar(url: o.businessLogo, name: o.businessName, size: 42, radius: 13),
          const SizedBox(width: Space.md),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(o.businessName, style: t.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
            Text('#${o.orderNo} · ${Fmt.relative(o.createdAt)}', style: t.bodySmall?.copyWith(color: AppColors.slate500), maxLines: 1, overflow: TextOverflow.ellipsis),
          ])),
          const SizedBox(width: Space.sm),
          Pill(o.statusLabel, color: bg, textColor: fg, small: true),
        ]),
        const SizedBox(height: Space.md),
        Text(o.itemsText, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600, color: AppColors.slate800), maxLines: 2, overflow: TextOverflow.ellipsis),
        if (o.whenText != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(children: [
              const Icon(LucideIcons.calendarClock, size: 14, color: AppColors.blueDeep),
              const SizedBox(width: 6),
              Expanded(child: Text(o.whenText!, style: t.bodySmall?.copyWith(color: AppColors.slate800, fontWeight: FontWeight.w700))),
            ]),
          ),
        const SizedBox(height: Space.md),
        Row(children: [
          if (o.total > 0) Text(Fmt.money(o.total, currency: o.currency), style: t.titleSmall),
          if (o.total > 0 && payment != null) Text('  ·  ', style: t.bodySmall?.copyWith(color: AppColors.slate400)),
          if (payment != null) Expanded(child: Text(payment, style: t.bodySmall?.copyWith(color: AppColors.slate600), maxLines: 1, overflow: TextOverflow.ellipsis)) else const Spacer(),
          if (o.trackingUrl != null) ...[
            Text(o.isOpen ? 'Track' : 'Details', style: t.labelLarge?.copyWith(color: AppColors.blueDeep)),
            const Icon(LucideIcons.chevronRight, size: 16, color: AppColors.blueDeep),
          ],
        ]),
      ]),
    );
  }

  static Future<void> _open(BuildContext context, String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (context.mounted) showToast(context, 'Could not open the order page.', error: true);
    }
  }
}
