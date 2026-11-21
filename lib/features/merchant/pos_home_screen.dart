import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/desktop.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/states.dart';
import '../../shared/repositories/merchant_repository.dart';
import '../auth/session_controller.dart';
import 'industry.dart';
import 'merchant_providers.dart';
import 'sale_screen.dart';
import 'transactions_screen.dart';

class PosHomeScreen extends ConsumerWidget {
  const PosHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
    final m = session?.merchant;
    final tx = ref.watch(merchantTransactionsProvider);
    final recent = ref.watch(recentCustomersProvider);
    final t = Theme.of(context).textTheme;
    if (m == null) return const SizedBox.shrink();
    // Desktop: the POS tab is the billing desk itself (items on the left, the live bill on the right).
    if (DesktopScope.of(context)) return const NewSaleScreen(desk: true);
    final industry = IndustryTheme.of(m.category);

    return Scaffold(
      backgroundColor: const Color(0xFF0B1220),
      body: RefreshIndicator(
        color: AppColors.blue,
        onRefresh: () => ref.refresh(merchantTransactionsProvider.future).then((_) {}).catchError((_) {}),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          slivers: [
            // ── Dark hero ──────────────────────────────────────────────────
            SliverToBoxAdapter(
              child: Stack(
                children: [
                  Positioned.fill(child: GlowBlobs(color: m.category == null ? AppColors.cyan : industry.accent)),
                  SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(Space.page, Space.md, Space.page, Space.xxl),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Container(
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white12)),
                              child: Avatar(url: m.logo, name: m.businessName, size: 42, radius: 12),
                            ),
                            const SizedBox(width: Space.md),
                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(m.businessName, style: t.titleMedium?.copyWith(color: Colors.white, fontSize: 17), maxLines: 1, overflow: TextOverflow.ellipsis),
                              Text('${session!.name} · ${m.isOwner ? 'Owner' : 'Staff'}${m.category == null ? '' : ' · ${industry.label}'}', style: t.bodySmall?.copyWith(color: Colors.white54), maxLines: 1, overflow: TextOverflow.ellipsis),
                            ])),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(999), border: Border.all(color: Colors.white12)),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                Container(width: 7, height: 7, decoration: const BoxDecoration(color: AppColors.mint, shape: BoxShape.circle)),
                                const SizedBox(width: 6),
                                const Text('Live', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
                              ]),
                            ),
                          ]),
                          const SizedBox(height: Space.xxl),
                          Text('TODAY', style: t.labelSmall?.copyWith(color: Colors.white38, letterSpacing: 1.4, fontSize: 10)),
                          const SizedBox(height: 6),
                          tx.when(
                            loading: () => const Skeleton(width: 180, height: 44, radius: 10),
                            error: (_, __) => Text('Totals unavailable', style: t.bodyMedium?.copyWith(color: Colors.white54)),
                            data: (p) => Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                CountUp(value: p.today.sales, format: (v) => Fmt.money(v, currency: m.currency), style: t.displaySmall?.copyWith(color: Colors.white, fontSize: 42, height: 1)),
                                const SizedBox(width: Space.lg),
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: Row(children: [
                                    _miniStat('${p.today.count}', 'bills'),
                                    const SizedBox(width: Space.lg),
                                    _miniStat(Fmt.points(p.today.points), 'pts given'),
                                  ]),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // ── Light sheet with actions ──────────────────────────────────
            SliverToBoxAdapter(
              child: Container(
                decoration: const BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
                padding: const EdgeInsets.fromLTRB(Space.page, Space.xxl, Space.page, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FadeSlideIn(child: GradientButton(label: 'New sale', icon: LucideIcons.plus, height: 64, onPressed: () => context.push('/merchant/sale'))),
                    const SizedBox(height: Space.md),
                    Row(children: [
                      Expanded(child: _QuickAction(index: 1, icon: LucideIcons.scanLine, label: 'Scan QR', color: AppColors.blueDeep, onTap: () => context.push('/merchant/scan'))),
                      const SizedBox(width: Space.md),
                      Expanded(child: _QuickAction(index: 2, icon: LucideIcons.search, label: 'Find', color: AppColors.purple, onTap: () => context.go('/merchant/customers'))),
                      const SizedBox(width: Space.md),
                      Expanded(child: _QuickAction(index: 3, icon: LucideIcons.gift, label: 'Redeem', color: AppColors.voucherRed, onTap: () => context.go('/merchant/customers'))),
                    ]),
                    // Everything below lives in this one sheet: separate slivers left hairline
                    // gaps where the dark page showed through between the sections.
                    if (recent.isNotEmpty) ...[
                      const SectionHeader(title: 'Served recently', padding: EdgeInsets.only(top: Space.xxl, bottom: Space.md)),
                      SizedBox(
                        height: 92,
                        // Bleeds to the screen edges so the row scrolls under the page margin.
                        child: OverflowBox(
                          maxWidth: MediaQuery.sizeOf(context).width,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            clipBehavior: Clip.none,
                            padding: const EdgeInsets.symmetric(horizontal: Space.page),
                            itemCount: recent.length,
                            separatorBuilder: (_, __) => const SizedBox(width: Space.md),
                            itemBuilder: (_, i) => _RecentChip(c: recent[i]),
                          ),
                        ),
                      ),
                    ],
                    SectionHeader(title: 'Recent sales', actionLabel: 'All', onAction: () => context.go('/merchant/transactions'), padding: const EdgeInsets.only(top: Space.xxl, bottom: Space.md)),
                    tx.when(
                      loading: () => const SkeletonList(count: 3, height: 72, padding: EdgeInsets.zero),
                      error: (e, _) => InlineError(error: e, onRetry: () => ref.invalidate(merchantTransactionsProvider)),
                      data: (p) => p.items.isEmpty
                          ? const EmptyState(icon: LucideIcons.receipt, title: 'No sales yet', message: 'Tap New sale to record your first bill.', compact: true)
                          : Column(children: [
                              for (var i = 0; i < p.items.length.clamp(0, 6); i++)
                                Padding(padding: const EdgeInsets.only(bottom: Space.md), child: FadeSlideIn(index: i + 4, child: TransactionTile(tx: p.items[i], currency: p.currency))),
                            ]),
                    ),
                    // Room for the floating tab bar.
                    const SizedBox(height: 110),
                  ],
                ),
              ),
            ),
            // On a tall screen the sheet runs to the bottom; 1px overlap so no line shows at the join.
            SliverFillRemaining(hasScrollBody: false, child: Transform.translate(offset: const Offset(0, -1), child: Container(color: AppColors.background))),
          ],
        ),
      ),
    );
  }

  Widget _miniStat(String value, String label) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17, height: 1.1)),
        Text(label, style: const TextStyle(color: Colors.white38, fontSize: 11, fontWeight: FontWeight.w600)),
      ]);
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({required this.icon, required this.label, required this.onTap, required this.color, required this.index});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color color;
  final int index;
  @override
  Widget build(BuildContext context) {
    return FadeSlideIn(
      index: index,
      child: SurfaceCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(vertical: Space.lg),
        child: Column(children: [
          IconBox(icon, color: color, size: 42),
          const SizedBox(height: 8),
          Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.slate700)),
        ]),
      ),
    );
  }
}

class _RecentChip extends StatelessWidget {
  const _RecentChip({required this.c});
  final PosCustomer c;
  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm),
      onTap: () => context.push('/merchant/customers/${c.id}'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 64, maxWidth: 120),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Avatar(name: c.name, size: 32, radius: 10),
          const SizedBox(height: 8),
          Text(c.name.split(' ').first, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, height: 1.2)),
          Text('${Fmt.points(c.points)} pts', style: const TextStyle(color: AppColors.slate500, fontSize: 11, height: 1.3)),
        ]),
      ),
    );
  }
}
