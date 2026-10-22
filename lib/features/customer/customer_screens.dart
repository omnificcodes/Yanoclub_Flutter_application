import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/states.dart';
import '../../shared/models/loyalty.dart';
import '../../shared/repositories/customer_repository.dart';
import '../auth/session_controller.dart';
import '../stamp_cards/stamp_card_widgets.dart';
import '../vouchers/voucher_screens.dart';
import 'customer_providers.dart';

// ── Rewards tab ─────────────────────────────────────────────────────────────

class RewardsScreen extends ConsumerWidget {
  const RewardsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    registerCustomerPrivateProviders();
    final session = ref.watch(sessionProvider).value;
    if (session == null) return const _GuestRewards();
    if (session.isMerchant && !session.isCustomer) return const _MerchantOnlyRewards();

    final home = ref.watch(customerHomeProvider);
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Rewards'),
        actions: [
          IconButton(icon: const Icon(LucideIcons.qrCode), tooltip: 'My QR', onPressed: () => context.push('/me/qr')),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.blue,
        onRefresh: () async {
          refreshCustomerData(ref);
          await ref.read(customerHomeProvider.future).catchError((_) => const CustomerHome(totalPoints: 0, walletBalance: 0, businessCount: 0, activeVouchers: 0, scratchCards: 0));
        },
        child: home.when(
          loading: () => const SkeletonList(count: 4, height: 120),
          error: (e, _) => ListView(children: [ErrorState(error: e, onRetry: () => ref.invalidate(customerHomeProvider))]),
          data: (h) => ListView(
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            padding: const EdgeInsets.fromLTRB(Space.page, Space.xs, Space.page, 120),
            children: [
              _WalletHero(home: h, name: session.name),
              const SizedBox(height: Space.lg),
              Row(children: [
                Expanded(child: StatTile(label: 'Vouchers', value: '${h.activeVouchers}', icon: LucideIcons.ticket, color: AppColors.voucherRed, onTap: () => context.push('/me/vouchers'))),
                const SizedBox(width: Space.md),
                Expanded(child: StatTile(label: 'Scratch cards', value: '${h.scratchCards}', icon: LucideIcons.sparkles, color: AppColors.purple, onTap: () => context.push('/me/vouchers'))),
                const SizedBox(width: Space.md),
                Expanded(child: StatTile(label: 'Stamp cards', value: '${h.stampCards.length}', icon: LucideIcons.stamp, color: AppColors.blueDeep, onTap: () => context.push('/me/stamps'))),
              ]),

              if (h.businesses.isEmpty) ...[
                const SizedBox(height: Space.xl),
                const EmptyState(icon: LucideIcons.store, title: 'No shops yet', message: 'Show your QR code at any YanoClub shop to start collecting points.', compact: true),
                OutlinedButton.icon(onPressed: () => context.push('/me/qr'), icon: const Icon(LucideIcons.qrCode, size: 18), label: const Text('Show my QR code')),
              ] else ...[
                SectionHeader(title: 'Your shops', subtitle: 'Points are kept per shop', padding: const EdgeInsets.only(top: Space.xxl, bottom: Space.md)),
                for (var i = 0; i < h.businesses.length; i++) Padding(padding: const EdgeInsets.only(bottom: Space.md), child: _MembershipCard(m: h.businesses[i], index: i + 1)),
              ],

              if (h.stampCards.isNotEmpty) ...[
                SectionHeader(title: 'Stamp cards in progress', actionLabel: 'All', onAction: () => context.push('/me/stamps'), padding: const EdgeInsets.only(top: Space.lg, bottom: Space.md)),
                for (final c in h.stampCards.take(2))
                  Padding(
                    padding: const EdgeInsets.only(bottom: Space.md),
                    child: StampCardTile(name: c.name, total: c.totalStamps, filled: c.filledStamps, finalReward: c.finalReward, businessName: c.businessName, businessLogo: c.businessLogo, status: c.status, milestones: c.milestones.map((m) => (count: toInt(m['count']), reward: toStr(m['reward']) ?? '')).toList()),
                  ),
              ],

              if (h.recentActivity.isNotEmpty) ...[
                SectionHeader(title: 'Recent activity', actionLabel: 'All', onAction: () => context.push('/me/activity'), padding: const EdgeInsets.only(top: Space.lg, bottom: Space.md)),
                SurfaceCard(padding: const EdgeInsets.symmetric(horizontal: Space.md), child: Column(children: [for (final a in h.recentActivity.take(6)) ActivityRow(item: a)])),
              ],
              const SizedBox(height: Space.lg),
              Text('Point values differ per shop. Each shop sets its own earning rule and expiry.', style: t.bodySmall?.copyWith(color: AppColors.slate400), textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}

class _WalletHero extends StatelessWidget {
  const _WalletHero({required this.home, required this.name});
  final CustomerHome home;
  final String name;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return FadeSlideIn(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Radii.xl),
        child: Container(
          decoration: const BoxDecoration(gradient: AppColors.brandGradient),
          child: Stack(children: [
            const Positioned.fill(child: GlowBlobs()),
            Padding(
              padding: const EdgeInsets.all(Space.xxl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    const YanoLogo(height: 18, white: true),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(999)),
                      child: Text('MEMBER', style: t.labelSmall?.copyWith(color: Colors.white, letterSpacing: 1.4, fontSize: 9.5)),
                    ),
                  ]),
                  const SizedBox(height: Space.xxl),
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: InkWell(
                        onTap: () => context.push('/me/points'),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [Text('TOTAL POINTS', style: t.labelSmall?.copyWith(color: Colors.white70, letterSpacing: 1.4, fontSize: 10)), const SizedBox(width: 4), const Icon(LucideIcons.chevronRight, size: 12, color: Colors.white70)]),
                          const SizedBox(height: 2),
                          CountUp(value: home.totalPoints, format: (v) => Fmt.points(v), style: t.displayMedium?.copyWith(color: Colors.white, fontSize: 44, height: 1)),
                        ]),
                      ),
                    ),
                    Expanded(
                      child: InkWell(
                        onTap: () => context.push('/me/cashback'),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [Text('CASHBACK', style: t.labelSmall?.copyWith(color: Colors.white70, letterSpacing: 1.4, fontSize: 10)), const SizedBox(width: 4), const Icon(LucideIcons.chevronRight, size: 12, color: Colors.white70)]),
                          const SizedBox(height: 2),
                          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: CountUp(value: home.walletBalance, format: (v) => Fmt.money(v), style: t.displayMedium?.copyWith(color: Colors.white, fontSize: 44, height: 1))),
                        ]),
                      ),
                    ),
                  ]),
                  const SizedBox(height: Space.lg),
                  Row(children: [
                    _glassStat(Fmt.plural(home.businessCount, 'shop'), LucideIcons.store),
                    const Spacer(),
                    Text(name.split(' ').first, style: t.titleSmall?.copyWith(color: Colors.white)),
                  ]),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _glassStat(String label, IconData icon) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(999), border: Border.all(color: Colors.white24)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 13, color: Colors.white),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
        ]),
      );
}

class _MembershipCard extends StatelessWidget {
  const _MembershipCard({required this.m, this.index = 0});
  final Membership m;
  final int index;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return FadeSlideIn(
      index: index,
      child: SurfaceCard(
        onTap: () => context.push('/me/shops/${m.businessId}'),
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          Avatar(url: m.logo, name: m.name, size: 56, radius: 18),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(m.name, style: t.titleMedium?.copyWith(fontSize: 15.5), maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 3),
            Text(
              m.valuePerPoint > 0 ? 'Worth ${Fmt.money(m.pointsValue, currency: m.currency)}${m.wallet > 0 ? ' · ${Fmt.money(m.wallet, currency: m.currency)} cashback' : ''}' : (m.categoryLabel ?? 'Member'),
              style: t.bodySmall?.copyWith(color: AppColors.slate500),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ])),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: AppColors.infoSoft, borderRadius: BorderRadius.circular(14)),
            child: Column(children: [
              Text(Fmt.points(m.points), style: t.titleMedium?.copyWith(color: AppColors.blueDeep, fontSize: 17)),
              Text('pts', style: t.labelSmall?.copyWith(color: AppColors.blueDeep, fontSize: 10)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class ActivityRow extends StatelessWidget {
  const ActivityRow({super.key, required this.item, this.showBusiness = true});
  final ActivityItem item;
  final bool showBusiness;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final (icon, color, trailing) = switch (item.type) {
      'purchase' => (LucideIcons.receipt, AppColors.slate600, item.amount == null ? '' : Fmt.money(item.amount)),
      'earned' => (LucideIcons.arrowDownLeft, AppColors.success, '+${Fmt.points(item.points)} pts'),
      _ => (LucideIcons.arrowUpRight, AppColors.voucherRed, '−${Fmt.points(item.points)} pts'),
    };
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: IconBox(icon, color: color, size: 38),
      title: Text(item.title, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text([if (showBusiness && item.business != null) item.business!, Fmt.relative(item.createdAt)].join(' · '), style: t.bodySmall?.copyWith(color: AppColors.slate500)),
      trailing: Text(trailing, style: t.titleSmall?.copyWith(color: color)),
    );
  }
}

class _GuestRewards extends ConsumerWidget {
  const _GuestRewards();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Rewards')),
      body: ListView(
        padding: const EdgeInsets.all(Space.page),
        children: [
          Container(
            padding: const EdgeInsets.all(Space.xl),
            decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(Radii.xl)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Your rewards wallet', style: t.labelMedium?.copyWith(color: Colors.white70)),
              const SizedBox(height: 4),
              Text('Sign in to see your points', style: t.headlineSmall?.copyWith(color: Colors.white)),
              const SizedBox(height: Space.lg),
              FilledButton(style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.blueDeep), onPressed: () => context.push('/auth'), child: const Text('Sign in or join free')),
            ]),
          ),
          const SizedBox(height: Space.xxl),
          Text('What you get', style: t.titleLarge),
          const SizedBox(height: Space.md),
          const _Perk(icon: LucideIcons.coins, color: AppColors.success, title: 'Points on every bill', text: 'Shops reward you automatically when you pay. Redeem for discounts and gifts.'),
          const _Perk(icon: LucideIcons.stamp, color: AppColors.blueDeep, title: 'Digital stamp cards', text: 'Collect stamps on each visit. Complete the card, claim the reward.'),
          const _Perk(icon: LucideIcons.sparkles, color: AppColors.purple, title: 'Scratch cards & vouchers', text: 'Surprise rewards from the shops you love, straight to your wallet.'),
          const _Perk(icon: LucideIcons.qrCode, color: AppColors.voucherRed, title: 'One QR for every shop', text: 'No cards to carry. Show your YanoClub QR at the counter.'),
        ],
      ),
    );
  }
}

class _Perk extends StatelessWidget {
  const _Perk({required this.icon, required this.color, required this.title, required this.text});
  final IconData icon;
  final Color color;
  final String title;
  final String text;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: SurfaceCard(
        padding: const EdgeInsets.all(Space.md),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          IconBox(icon, color: color),
          const SizedBox(width: Space.md),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: t.titleSmall), const SizedBox(height: 2), Text(text, style: t.bodySmall?.copyWith(color: AppColors.slate500))])),
        ]),
      ),
    );
  }
}

class _MerchantOnlyRewards extends StatelessWidget {
  const _MerchantOnlyRewards();
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Rewards')),
        body: EmptyState(icon: LucideIcons.store, title: 'This is a business account', message: 'Customer rewards are not available on a merchant login. Open the POS instead.', actionLabel: 'Open POS', action: () => context.go('/merchant')),
      );
}

// ── My QR ───────────────────────────────────────────────────────────────────

class MyQrScreen extends ConsumerWidget {
  const MyQrScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    registerCustomerPrivateProviders();
    final qr = ref.watch(customerQrProvider);
    final session = ref.watch(sessionProvider).value;
    final t = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(backgroundColor: Colors.white, title: const Text('My QR code')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(Space.xxl),
          child: Column(
            children: [
              Text('Show this at the counter', style: t.headlineSmall, textAlign: TextAlign.center),
              const SizedBox(height: Space.sm),
              Text('The shop scans it to add points, stamps and rewards to your account.', style: t.bodyMedium?.copyWith(color: AppColors.slate500), textAlign: TextAlign.center),
              const SizedBox(height: Space.xxl),
              Container(
                padding: const EdgeInsets.all(Space.xl),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(Radii.xl), boxShadow: Shadows.card, border: Border.all(color: AppColors.slate100)),
                child: qr.when(
                  loading: () => const SizedBox(width: 220, height: 220, child: Center(child: CircularProgressIndicator())),
                  error: (e, _) => SizedBox(width: 220, child: ErrorState(error: e, compact: true, onRetry: () => ref.invalidate(customerQrProvider))),
                  data: (q) => Column(children: [
                    Semantics(label: 'Your YanoClub membership QR code. Show it at the counter to earn rewards.', image: true, child: QrImageView(data: q.token, size: 220, backgroundColor: Colors.white, eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: AppColors.slate900), dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: AppColors.slate900))),
                    const SizedBox(height: Space.md),
                    Text(session?.name ?? '', style: t.titleMedium),
                    Text(session?.displayPhone ?? '', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
                  ]),
                ),
              ),
              const SizedBox(height: Space.lg),
              qr.maybeWhen(
                data: (q) => Text('Refreshes automatically · valid until ${Fmt.dateTime(q.expiresAt)}', style: t.bodySmall?.copyWith(color: AppColors.slate400), textAlign: TextAlign.center),
                orElse: () => const SizedBox.shrink(),
              ),
              const SizedBox(height: Space.sm),
              TextButton.icon(onPressed: () => ref.invalidate(customerQrProvider), icon: const Icon(LucideIcons.refreshCw, size: 16), label: const Text('Refresh code')),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Activity ────────────────────────────────────────────────────────────────

class ActivityScreen extends ConsumerWidget {
  const ActivityScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    registerCustomerPrivateProviders();
    final a = ref.watch(customerActivityProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Activity')),
      body: RefreshIndicator(
        color: AppColors.blue,
        onRefresh: () => ref.refresh(customerActivityProvider.future).catchError((_) => <ActivityItem>[]),
        child: a.when(
          loading: () => const SkeletonList(count: 6, height: 70),
          error: (e, _) => ListView(children: [ErrorState(error: e, onRetry: () => ref.invalidate(customerActivityProvider))]),
          data: (items) => items.isEmpty
              ? ListView(children: const [EmptyState(icon: LucideIcons.history, title: 'No activity yet', message: 'Purchases, points and redemptions will show up here.')])
              : ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, 120),
                  itemCount: items.length,
                  itemBuilder: (_, i) => ActivityRow(item: items[i]),
                ),
        ),
      ),
    );
  }
}

// ── Stamp cards ─────────────────────────────────────────────────────────────

class StampCardsScreen extends ConsumerWidget {
  const StampCardsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    registerCustomerPrivateProviders();
    final cards = ref.watch(customerStampCardsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Stamp cards')),
      body: RefreshIndicator(
        color: AppColors.blue,
        onRefresh: () => ref.refresh(customerStampCardsProvider.future).catchError((_) => <CustomerStampCard>[]),
        child: cards.when(
          loading: () => const SkeletonList(count: 3, height: 200),
          error: (e, _) => ListView(children: [ErrorState(error: e, onRetry: () => ref.invalidate(customerStampCardsProvider))]),
          data: (list) => list.isEmpty
              ? ListView(children: const [EmptyState(icon: LucideIcons.stamp, title: 'No stamp cards yet', message: 'When a shop stamps your card at the counter it appears here.')])
              : ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(Space.page),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: Space.md),
                  itemBuilder: (_, i) {
                    final c = list[i];
                    return StampCardTile(
                      name: c.name,
                      total: c.totalStamps,
                      filled: c.filledStamps,
                      finalReward: c.finalReward,
                      businessName: c.businessName,
                      businessLogo: c.businessLogo,
                      status: c.status,
                      milestones: c.milestones.map((m) => (count: toInt(m['count']), reward: toStr(m['reward']) ?? '')).toList(),
                      onTap: c.businessId == null ? null : () => context.push('/me/shops/${c.businessId}'),
                    );
                  },
                ),
        ),
      ),
    );
  }
}

// ── Per-shop membership page ────────────────────────────────────────────────

class MembershipScreen extends ConsumerWidget {
  const MembershipScreen({super.key, required this.businessId});
  final int businessId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    registerCustomerPrivateProviders();
    final m = ref.watch(membershipProvider(businessId));
    final home = ref.watch(customerHomeProvider).value;
    final member = home?.businesses.where((b) => b.businessId == businessId).firstOrNull;
    final currency = member?.currency ?? '₹';
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(member?.name ?? 'My rewards'),
        actions: [IconButton(icon: const Icon(LucideIcons.store), tooltip: 'Shop page', onPressed: () => context.push('/shops/$businessId'))],
      ),
      body: m.when(
        loading: () => const SkeletonList(count: 3, height: 140),
        error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(membershipProvider(businessId))),
        data: (d) => RefreshIndicator(
          color: AppColors.blue,
          onRefresh: () => ref.refresh(membershipProvider(businessId).future).then((_) {}).catchError((_) {}),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(Space.page),
            children: [
              Container(
                padding: const EdgeInsets.all(Space.xl),
                decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(Radii.xl)),
                child: Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Available points', style: t.labelMedium?.copyWith(color: Colors.white70)),
                    Text(Fmt.points(d.points), style: t.displaySmall?.copyWith(color: Colors.white, fontSize: 40)),
                    if ((member?.valuePerPoint ?? 0) > 0) Text('≈ ${Fmt.money(d.points * member!.valuePerPoint, currency: currency)} to spend here', style: t.bodySmall?.copyWith(color: Colors.white70)),
                  ])),
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    if (d.wallet > 0) ...[Text(Fmt.money(d.wallet, currency: currency), style: t.titleMedium?.copyWith(color: Colors.white)), Text('cashback', style: t.bodySmall?.copyWith(color: Colors.white70))],
                    const SizedBox(height: 6),
                    Text('${Fmt.points(d.claimed)} redeemed', style: t.bodySmall?.copyWith(color: Colors.white70)),
                  ]),
                ]),
              ),
              const SizedBox(height: Space.md),
              SurfaceCard(
                onTap: () => context.push('/me/qr'),
                padding: const EdgeInsets.all(Space.md),
                child: Row(children: [
                  const IconBox(LucideIcons.qrCode, color: AppColors.slate800),
                  const SizedBox(width: Space.md),
                  Expanded(child: Text('Show my QR to earn or redeem here', style: t.titleSmall)),
                  const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.slate400),
                ]),
              ),
              if (d.activeCashbacks.isNotEmpty) ...[
                const SectionHeader(title: 'Active cashbacks', padding: EdgeInsets.only(top: Space.xxl, bottom: Space.md)),
                for (final c in d.activeCashbacks)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Space.sm),
                    child: SurfaceCard(
                      padding: const EdgeInsets.all(Space.md),
                      child: Row(children: [
                        const IconBox(LucideIcons.banknote, color: AppColors.success),
                        const SizedBox(width: Space.md),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(toStr(c['name']) ?? 'Cashback', style: t.titleSmall), Text(toStr(c['validity']) ?? 'Redeem at the counter', style: t.bodySmall?.copyWith(color: AppColors.slate500))])),
                        Text(Fmt.money(toDouble(c['value']), currency: currency), style: t.titleMedium?.copyWith(color: AppColors.success)),
                      ]),
                    ),
                  ),
              ],
              if (d.stampCards.isNotEmpty) ...[
                const SectionHeader(title: 'Stamp cards', padding: EdgeInsets.only(top: Space.xxl, bottom: Space.md)),
                for (final c in d.stampCards)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Space.md),
                    child: StampCardTile(name: c.name, total: c.totalStamps, filled: c.filledStamps, finalReward: c.finalReward, status: c.status, milestones: c.milestones.map((m) => (count: toInt(m['count']), reward: toStr(m['reward']) ?? '')).toList()),
                  ),
              ],
              if (d.rewards.isNotEmpty || d.claims.isNotEmpty) ...[
                const SectionHeader(title: 'History', padding: EdgeInsets.only(top: Space.lg, bottom: Space.md)),
                SurfaceCard(
                  padding: const EdgeInsets.symmetric(horizontal: Space.md),
                  child: Column(children: [
                    for (final r in _history(d))
                      ActivityRow(item: r, showBusiness: false),
                  ]),
                ),
              ],
              const SizedBox(height: Space.xxl),
            ],
          ),
        ),
      ),
    );
  }

  List<ActivityItem> _history(MembershipDetail d) {
    final earned = d.rewards.map((r) => ActivityItem(id: 'r${r['id']}', type: 'earned', title: toStr(r['comment']) ?? 'Points earned', points: toInt(r['points']), createdAt: Fmt.parseDate(r['created_at'])));
    final claims = d.claims.map((c) => ActivityItem(id: 'c${c['id']}', type: 'redeemed', title: toStr(c['comment']) ?? 'Redeemed', points: toInt(c['points']), status: toStr(c['status']), createdAt: Fmt.parseDate(c['created_at'])));
    final all = <ActivityItem>[...earned, ...claims]..sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
    return all.take(40).toList();
  }
}

// ── Edit profile ────────────────────────────────────────────────────────────

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});
  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  late final _name = TextEditingController(text: ref.read(sessionProvider).value?.name ?? '');
  late final _email = TextEditingController(text: ref.read(sessionProvider).value?.email ?? '');
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() { _busy = true; _error = null; });
    try {
      final d = await ref.read(authRepositoryProvider).updateProfile(name: _name.text.trim(), email: _email.text.trim());
      ref.read(sessionProvider.notifier).patch((s) => s.copyWith(name: toStr(d['name']) ?? _name.text.trim(), email: toStr(d['email'])));
      ref.invalidate(customerProfileProvider);
      if (mounted) {
        showToast(context, 'Profile updated');
        context.pop();
      }
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider).value;
    return Scaffold(
      appBar: AppBar(title: const Text('Edit profile')),
      body: ListView(
        padding: const EdgeInsets.all(Space.page),
        children: [
          if (_error != null) Padding(padding: const EdgeInsets.only(bottom: Space.md), child: InlineError(error: ApiException(_error!))),
          TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Name', prefixIcon: Icon(LucideIcons.user, size: 20))),
          const SizedBox(height: Space.md),
          TextField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(LucideIcons.mail, size: 20))),
          const SizedBox(height: Space.md),
          TextField(enabled: false, controller: TextEditingController(text: session?.displayPhone ?? ''), decoration: const InputDecoration(labelText: 'Mobile number (verified)', prefixIcon: Icon(LucideIcons.smartphone, size: 20))),
          const SizedBox(height: Space.xl),
          GradientButton(label: 'Save changes', loading: _busy, onPressed: _name.text.trim().length >= 2 ? _save : null),
        ],
      ),
    );
  }
}

// Re-export so the router only needs one import for customer screens.
typedef VouchersScreenAlias = VouchersScreen;
