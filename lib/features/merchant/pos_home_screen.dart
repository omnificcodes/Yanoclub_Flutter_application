import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/states.dart';
import '../../shared/repositories/merchant_repository.dart';
import '../auth/session_controller.dart';
import 'merchant_providers.dart';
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

    return Scaffold(
      body: RefreshIndicator(
        color: AppColors.blue,
        onRefresh: () => ref.refresh(merchantTransactionsProvider.future).then((_) {}).catchError((_) {}),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          slivers: [
            SliverToBoxAdapter(
              child: Container(
                decoration: const BoxDecoration(color: AppColors.slate900),
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(Space.page, Space.md, Space.page, Space.xl),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Avatar(url: m.logo, name: m.businessName, size: 40, radius: 12),
                          const SizedBox(width: Space.md),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(m.businessName, style: t.titleMedium?.copyWith(color: Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis),
                            Text('${session!.name} · ${m.isOwner ? 'Owner' : 'Staff'}', style: t.bodySmall?.copyWith(color: Colors.white60)),
                          ])),
                          const YanoLogo(height: 18, white: true),
                        ]),
                        const SizedBox(height: Space.xl),
                        tx.when(
                          loading: () => Row(children: const [Skeleton(width: 120, height: 36, radius: 8), SizedBox(width: 24), Skeleton(width: 80, height: 36, radius: 8)]),
                          error: (_, __) => Text('Today\'s totals unavailable', style: t.bodySmall?.copyWith(color: Colors.white60)),
                          data: (p) => Row(children: [
                            _todayStat('Today\'s sales', Fmt.money(p.today.sales, currency: m.currency), t),
                            const SizedBox(width: Space.xxl),
                            _todayStat('Bills', '${p.today.count}', t),
                            const SizedBox(width: Space.xxl),
                            _todayStat('Points given', Fmt.points(p.today.points), t),
                          ]),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Space.page, Space.lg, Space.page, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    GradientButton(label: 'New sale', icon: LucideIcons.plus, height: 64, onPressed: () => context.push('/merchant/sale')),
                    const SizedBox(height: Space.md),
                    Row(children: [
                      Expanded(child: _QuickAction(icon: LucideIcons.scanLine, label: 'Scan QR', onTap: () => context.push('/merchant/scan'))),
                      const SizedBox(width: Space.md),
                      Expanded(child: _QuickAction(icon: LucideIcons.search, label: 'Find customer', onTap: () => context.go('/merchant/customers'))),
                      const SizedBox(width: Space.md),
                      Expanded(child: _QuickAction(icon: LucideIcons.gift, label: 'Redeem', onTap: () => context.go('/merchant/customers'))),
                    ]),
                  ],
                ),
              ),
            ),
            if (recent.isNotEmpty) ...[
              const SliverToBoxAdapter(child: SectionHeader(title: 'Served recently', padding: EdgeInsets.fromLTRB(Space.page, Space.xxl, Space.page, Space.sm))),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 92,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: Space.page),
                    itemCount: recent.length,
                    separatorBuilder: (_, __) => const SizedBox(width: Space.sm),
                    itemBuilder: (_, i) => _RecentChip(c: recent[i]),
                  ),
                ),
              ),
            ],
            SliverToBoxAdapter(child: SectionHeader(title: 'Recent sales', actionLabel: 'All', onAction: () => context.go('/merchant/transactions'))),
            tx.when(
              loading: () => const SliverToBoxAdapter(child: SkeletonList(count: 3, height: 72, padding: EdgeInsets.symmetric(horizontal: Space.page))),
              error: (e, _) => SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.symmetric(horizontal: Space.page), child: InlineError(error: e, onRetry: () => ref.invalidate(merchantTransactionsProvider)))),
              data: (p) => p.items.isEmpty
                  ? const SliverToBoxAdapter(child: EmptyState(icon: LucideIcons.receipt, title: 'No sales yet', message: 'Tap New sale to record your first bill.', compact: true))
                  : SliverPadding(
                      padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.xxl),
                      sliver: SliverList.separated(
                        itemCount: p.items.length.clamp(0, 6),
                        separatorBuilder: (_, __) => const SizedBox(height: Space.sm),
                        itemBuilder: (_, i) => TransactionTile(tx: p.items[i], currency: p.currency),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _todayStat(String label, String value, TextTheme t) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(value, style: t.titleLarge?.copyWith(color: Colors.white)),
        Text(label, style: t.bodySmall?.copyWith(color: Colors.white60)),
      ]);
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(vertical: Space.md),
      child: Column(children: [
        Icon(icon, color: AppColors.blueDeep, size: 24),
        const SizedBox(height: 6),
        Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.slate700)),
      ]),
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
      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Avatar(name: c.name, size: 30, radius: 10),
        const SizedBox(height: 6),
        Text(c.name.split(' ').first, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        Text('${Fmt.points(c.points)} pts', style: const TextStyle(color: AppColors.slate500, fontSize: 11)),
      ]),
    );
  }
}
