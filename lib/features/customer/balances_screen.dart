import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/states.dart';
import '../../shared/models/loyalty.dart';
import 'customer_providers.dart';

enum BalanceKind { points, cashback }

/// Every shop the customer belongs to, with their points (or cashback) there.
/// Numbers come straight from the server's home payload; nothing is summed here.
class BalancesScreen extends ConsumerWidget {
  const BalancesScreen({super.key, required this.kind});
  final BalanceKind kind;

  bool get _points => kind == BalanceKind.points;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = ref.watch(customerHomeProvider);
    final t = Theme.of(context).textTheme;
    final title = _points ? 'My points' : 'My cashback';

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: RefreshIndicator(
        color: AppColors.blue,
        onRefresh: () => ref.refresh(customerHomeProvider.future).then((_) {}).catchError((_) {}),
        child: home.when(
          loading: () => const SkeletonList(count: 4, height: 84),
          error: (e, _) => ListView(children: [ErrorState(error: e, onRetry: () => ref.invalidate(customerHomeProvider))]),
          data: (h) {
            final list = h.businesses.where((m) => _points ? m.points > 0 : m.wallet > 0).toList()
              ..sort((a, b) => _points ? b.points.compareTo(a.points) : b.wallet.compareTo(a.wallet));
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, 120),
              children: [
                Container(
                  padding: const EdgeInsets.all(Space.lg),
                  decoration: BoxDecoration(gradient: _points ? AppColors.brandGradient : AppColors.greenGradient, borderRadius: BorderRadius.circular(Radii.xl), boxShadow: Shadows.raised),
                  child: Row(children: [
                    Container(width: 46, height: 46, decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)), child: Icon(_points ? LucideIcons.coins : LucideIcons.banknote, color: Colors.white, size: 22)),
                    const SizedBox(width: Space.md),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_points ? 'TOTAL POINTS' : 'TOTAL CASHBACK', style: t.labelSmall?.copyWith(color: Colors.white70, letterSpacing: 1.2, fontSize: 10)),
                      const SizedBox(height: 2),
                      Text(_points ? Fmt.points(h.totalPoints) : Fmt.money(h.walletBalance), style: t.headlineMedium?.copyWith(color: Colors.white, fontSize: 30, height: 1.05)),
                      Text('across ${Fmt.plural(list.length, 'shop')}', style: t.bodySmall?.copyWith(color: Colors.white70)),
                    ])),
                  ]),
                ),
                const SizedBox(height: Space.sm),
                Text(
                  _points ? 'Points are redeemed at the shop that gave them. Tap a shop to see what you can get.' : 'Cashback is spent at the shop that gave it, on your next bill there.',
                  style: t.bodySmall?.copyWith(color: AppColors.slate500),
                ),
                const SizedBox(height: Space.lg),
                if (list.isEmpty)
                  EmptyState(
                    icon: _points ? LucideIcons.coins : LucideIcons.banknote,
                    title: _points ? 'No points yet' : 'No cashback yet',
                    message: _points ? 'Show your QR at any YanoClub shop when you pay and points land here.' : 'Shops give cashback with purchases and offers. It shows up here, per shop.',
                    compact: true,
                  )
                else
                  for (var i = 0; i < list.length; i++)
                    Padding(padding: const EdgeInsets.only(bottom: Space.sm), child: FadeSlideIn(index: i, child: _ShopBalanceRow(m: list[i], points: _points))),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ShopBalanceRow extends StatelessWidget {
  const _ShopBalanceRow({required this.m, required this.points});
  final Membership m;
  final bool points;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final worth = points && m.valuePerPoint > 0 ? Fmt.money(m.points * m.valuePerPoint, currency: m.currency) : null;
    return SurfaceCard(
      onTap: () => context.push('/me/shops/${m.businessId}'),
      padding: const EdgeInsets.all(12),
      child: Row(children: [
        Avatar(url: m.logo, name: m.name, size: 48, radius: 14),
        const SizedBox(width: Space.md),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(m.name, style: t.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
          if (m.categoryLabel != null) Text(m.categoryLabel!, style: t.bodySmall?.copyWith(color: AppColors.slate500), maxLines: 1, overflow: TextOverflow.ellipsis),
        ])),
        const SizedBox(width: Space.sm),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(points ? '${Fmt.points(m.points)} pts' : Fmt.money(m.wallet, currency: m.currency), style: t.titleMedium?.copyWith(color: points ? AppColors.blueDeep : AppColors.success)),
          if (worth != null) Text('worth $worth', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
        ]),
        const SizedBox(width: 4),
        const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.slate300),
      ]),
    );
  }
}

/// Two tappable balance chips for the signed-in customer, shown in the home hero.
class HeroBalances extends ConsumerWidget {
  const HeroBalances({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = ref.watch(customerHomeProvider);
    final h = home.value;
    return Row(children: [
      Expanded(child: _BalanceChip(icon: LucideIcons.coins, label: 'Points', value: h == null ? null : Fmt.points(h.totalPoints), onTap: () => context.push('/me/points'))),
      const SizedBox(width: Space.sm),
      Expanded(child: _BalanceChip(icon: LucideIcons.banknote, label: 'Cashback', value: h == null ? null : Fmt.money(h.walletBalance), onTap: () => context.push('/me/cashback'))),
    ]);
  }
}

class _BalanceChip extends StatelessWidget {
  const _BalanceChip({required this.icon, required this.label, required this.value, required this.onTap});
  final IconData icon;
  final String label;
  final String? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: value == null ? '$label, loading' : '$label $value. Opens your balance per shop.',
      child: PressScale(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(Radii.md),
          border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
        ),
        child: Row(children: [
          Icon(icon, color: Colors.white, size: 18),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label.toUpperCase(), style: const TextStyle(color: Colors.white70, fontSize: 9.5, fontWeight: FontWeight.w700, letterSpacing: 1.1)),
            value == null
                ? const Padding(padding: EdgeInsets.only(top: 3), child: Skeleton(width: 56, height: 14, radius: 6))
                : Text(value!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800, height: 1.15)),
          ])),
          const Icon(LucideIcons.chevronRight, color: Colors.white70, size: 16),
        ]),
      ),
    ),
    );
  }
}
