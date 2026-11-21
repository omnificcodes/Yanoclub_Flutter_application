import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/desktop.dart';
import '../auth/session_controller.dart';
import '../shell/customer_shell.dart' show NavItem;
import 'merchant_providers.dart';
import 'order_alerts.dart';

/// The merchant side on a desktop-sized window: a top bar instead of the phone's bottom
/// bar, the POS tab across the full width, and the other tabs as a centred column.
///
/// Same tabs, same routes, same screens as the phone: only the frame differs.
class MerchantDesktopShell extends ConsumerWidget {
  const MerchantDesktopShell({super.key, required this.shell, required this.items, required this.index, required this.onTab, required this.onOrders, required this.fullWidth});

  final StatefulNavigationShell shell;
  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onTab;
  final VoidCallback onOrders;

  /// The visible tab lays itself out across the whole window (the billing desk).
  final bool fullWidth;

  /// Width of a tab that is still the phone-designed list (Customers, Sales, Shop…).
  static const double columnWidth = 760;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mq = MediaQuery.of(context);
    final width = fullWidth ? mq.size.width : columnWidth.clamp(0, mq.size.width).toDouble();
    return Scaffold(
      backgroundColor: kDeskBackground,
      body: Column(children: [
        _TopBar(items: items, index: index, onTab: onTab),
        Expanded(
          child: Stack(children: [
            // One fixed widget shape for every tab, so switching tabs never rebuilds the
            // shell (and the bill on the desk survives a visit to Customers).
            DesktopScope(
              desktop: true,
              child: Center(
                child: Container(
                  width: width,
                  margin: EdgeInsets.only(top: fullWidth ? 0 : 18),
                  decoration: BoxDecoration(
                    color: fullWidth ? kDeskBackground : AppColors.background,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(fullWidth ? 0 : 28)),
                    boxShadow: fullWidth ? const [] : [BoxShadow(color: const Color(0xFF0F172A).withValues(alpha: 0.10), blurRadius: 40, offset: const Offset(0, 10))],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: MediaQuery(
                    data: mq.copyWith(size: Size(width, mq.size.height - _TopBar.height), padding: EdgeInsets.zero, viewPadding: EdgeInsets.zero),
                    child: shell,
                  ),
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Center(child: SizedBox(width: 460, child: NewOrderBanner(onOpen: onOrders))),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _TopBar extends ConsumerWidget {
  const _TopBar({required this.items, required this.index, required this.onTab});
  final List<NavItem> items;
  final int index;
  final ValueChanged<int> onTab;

  static const double height = 70;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
    final m = session?.merchant;
    final today = ref.watch(merchantTransactionsProvider).value;
    return Container(
      height: height,
      decoration: const BoxDecoration(
        gradient: LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, colors: [Color(0xFF0B1220), Color(0xFF101B33), Color(0xFF0B1220)]),
      ),
      child: Stack(children: [
        // The brand gradient as a hairline under the bar.
        const Positioned(left: 0, right: 0, bottom: 0, child: SizedBox(height: 2, child: DecoratedBox(decoration: BoxDecoration(gradient: AppColors.brandGradient)))),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(13), border: Border.all(color: Colors.white12)),
              child: Avatar(url: m?.logo, name: m?.businessName, size: 38, radius: 11),
            ),
            const SizedBox(width: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 220),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(m?.businessName ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.w700, letterSpacing: -0.1)),
                Text('${session?.name ?? ''} · ${(m?.isOwner ?? false) ? 'Owner' : 'Staff'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white54, fontSize: 11.5, fontWeight: FontWeight.w600)),
              ]),
            ),
            const SizedBox(width: 28),
            for (var i = 0; i < items.length; i++) Padding(padding: const EdgeInsets.only(right: 6), child: _Tab(item: items[i], active: i == index, onTap: () => onTab(i))),
            const Spacer(),
            if (today != null)
              Container(
                key: const ValueKey('desk-today'),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(999), border: Border.all(color: Colors.white12)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 7, height: 7, decoration: const BoxDecoration(color: AppColors.mint, shape: BoxShape.circle)),
                  const SizedBox(width: 8),
                  const Text('TODAY', style: TextStyle(color: Colors.white54, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.1)),
                  const SizedBox(width: 8),
                  Text(Fmt.money(today.today.sales, currency: today.currency), style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w800)),
                  const SizedBox(width: 8),
                  Text('${Fmt.plural(today.today.count, 'bill')} · ${Fmt.points(today.today.points)} pts', style: const TextStyle(color: Colors.white60, fontSize: 12, fontWeight: FontWeight.w600)),
                ]),
              ),
          ]),
        ),
      ]),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.item, required this.active, required this.onTap});
  final NavItem item;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? Colors.white : Colors.white60;
    return Semantics(
      button: true,
      selected: active,
      label: item.badge > 0 ? '${item.label}, ${item.badge} new' : item.label,
      excludeSemantics: true,
      child: Material(
        color: active ? Colors.white.withValues(alpha: 0.13) : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('desk-tab-${item.label}'),
          onTap: () {
            Haptics.select();
            onTap();
          },
          hoverColor: Colors.white.withValues(alpha: 0.06),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(item.icon, size: 18, color: color),
              const SizedBox(width: 9),
              Text(item.label, style: TextStyle(color: color, fontSize: 14, fontWeight: active ? FontWeight.w700 : FontWeight.w600)),
              if (item.badge > 0) ...[
                const SizedBox(width: 8),
                Container(
                  constraints: const BoxConstraints(minWidth: 19, minHeight: 19),
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: AppColors.voucherRed, borderRadius: BorderRadius.circular(999)),
                  child: Text(item.badge > 99 ? '99+' : '${item.badge}', style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800, height: 1.1)),
                ),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}
