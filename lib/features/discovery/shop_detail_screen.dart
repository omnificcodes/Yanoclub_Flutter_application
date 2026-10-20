import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/states.dart';
import '../../shared/models/shop.dart';
import '../auth/auth_flow.dart';
import '../auth/session_controller.dart';
import '../stamp_cards/stamp_card_widgets.dart';
import 'discovery_providers.dart';
import 'discovery_screens.dart';
import 'discovery_widgets.dart';

class ShopDetailScreen extends ConsumerWidget {
  const ShopDetailScreen({super.key, required this.id});
  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(shopDetailProvider(id));
    final session = ref.watch(sessionProvider).value;
    final t = Theme.of(context).textTheme;

    return Scaffold(
      body: detail.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Scaffold(appBar: AppBar(), body: ErrorState(error: e, onRetry: () => ref.invalidate(shopDetailProvider(id)))),
        data: (d) {
          final s = d.shop;
          final dist = Fmt.distance(s.distanceKm);
          final isMember = session != null && session.isCustomer;
          return CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              SliverAppBar(
                expandedHeight: 230,
                pinned: true,
                backgroundColor: Colors.white,
                leading: RoundIconButton(icon: LucideIcons.arrowLeft, onTap: () => context.canPop() ? context.pop() : context.go('/')),
                actions: [
                  RoundIconButton(icon: LucideIcons.share2, onTap: () => SharePlus.instance.share(ShareParams(text: '${s.name} on YanoClub — earn rewards here: ${AppConfig.webBaseUrl}'))),
                  const SizedBox(width: 8),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  background: s.cover != null
                      ? NetImage(url: s.cover, radius: 0)
                      : Container(
                          decoration: const BoxDecoration(gradient: AppColors.brandGradient),
                          child: Center(child: Opacity(opacity: 0.18, child: Icon(categoryIcon(s.category), size: 120, color: Colors.white))),
                        ),
                ),
              ),
              SliverToBoxAdapter(
                child: Transform.translate(
                  offset: const Offset(0, -36),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.page),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), boxShadow: Shadows.card),
                          child: NetImage(url: s.logo, width: 84, height: 84, radius: 18, fallbackText: s.name),
                        ),
                        const SizedBox(height: Space.md),
                        Text(s.name, style: t.headlineSmall),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (s.categoryLabel != null) Pill(s.categoryLabel!, icon: categoryIcon(s.category)),
                            if (dist != null) Pill(dist, icon: LucideIcons.navigation, color: AppColors.infoSoft, textColor: AppColors.blueDeep),
                          ],
                        ),
                        if (s.subtitle != null && s.subtitle!.isNotEmpty) ...[
                          const SizedBox(height: Space.sm),
                          Text(s.subtitle!, style: t.bodyMedium?.copyWith(color: AppColors.slate600)),
                        ],
                        const SizedBox(height: Space.lg),
                        Row(children: [
                          if (s.hasLocation || d.googleMapLink != null)
                            Expanded(child: _ActionButton(icon: LucideIcons.navigation, label: 'Directions', onTap: () => _openDirections(context, d))),
                          if (d.contactPhone != null && d.contactPhone!.isNotEmpty) ...[
                            const SizedBox(width: Space.sm),
                            Expanded(child: _ActionButton(icon: LucideIcons.phone, label: 'Call', onTap: () => _launch(context, 'tel:${d.contactPhone}'))),
                          ],
                          if (d.instagram != null) ...[
                            const SizedBox(width: Space.sm),
                            Expanded(child: _ActionButton(icon: LucideIcons.globe, label: 'Instagram', onTap: () => _launch(context, d.instagram!))),
                          ] else if (d.website != null) ...[
                            const SizedBox(width: Space.sm),
                            Expanded(child: _ActionButton(icon: LucideIcons.globe, label: 'Website', onTap: () => _launch(context, d.website!))),
                          ],
                        ]),
                        const SizedBox(height: Space.xxl),

                        // Member status / join CTA
                        if (isMember)
                          SurfaceCard(
                            onTap: () => context.push('/me/shops/${s.id}'),
                            padding: const EdgeInsets.all(Space.lg),
                            child: Row(children: [
                              const IconBox(LucideIcons.wallet, color: AppColors.success),
                              const SizedBox(width: Space.md),
                              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('Your rewards here', style: t.titleSmall),
                                Text('Points, stamps and history at ${s.name}', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
                              ])),
                              const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.slate400),
                            ]),
                          )
                        else
                          Container(
                            padding: const EdgeInsets.all(Space.lg),
                            decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(Radii.lg)),
                            child: Row(children: [
                              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('Earn rewards at ${s.name}', style: t.titleSmall?.copyWith(color: Colors.white)),
                                const SizedBox(height: 2),
                                Text('Sign in and show your QR at the counter.', style: t.bodySmall?.copyWith(color: Colors.white.withValues(alpha: 0.9))),
                              ])),
                              const SizedBox(width: Space.sm),
                              FilledButton(
                                style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.blueDeep, minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 14)),
                                onPressed: () => requireSignIn(context, ref, reason: 'Sign in to earn and redeem rewards at ${s.name}.', returnTo: '/shops/${s.id}'),
                                child: const Text('Sign in'),
                              ),
                            ]),
                          ),

                        // How you earn
                        if (s.earnRules.isNotEmpty) ...[
                          const SectionHeader(title: 'How you earn', padding: EdgeInsets.only(top: Space.xxl, bottom: Space.md)),
                          SurfaceCard(
                            padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
                            child: Column(children: [
                              for (final r in s.earnRules)
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: IconBox(r.isRegisterBonus ? LucideIcons.partyPopper : LucideIcons.coins, size: 36, color: r.isRegisterBonus ? AppColors.purple : AppColors.success),
                                  title: Text(r.describe(s.currency), style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                                  subtitle: r.pointsValidity != null ? Text('Points valid ${r.pointsValidity} days', style: t.bodySmall?.copyWith(color: AppColors.slate500)) : null,
                                ),
                              if (d.valuePerPoint > 0)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: Space.sm, top: Space.xs),
                                  child: Row(children: [
                                    const Icon(LucideIcons.info, size: 15, color: AppColors.slate400),
                                    const SizedBox(width: 6),
                                    Expanded(child: Text('1 point = ${Fmt.money(d.valuePerPoint, currency: s.currency, compactDecimals: false)} at this shop${d.minimumRedeemPoints > 0 ? ' · redeem from ${d.minimumRedeemPoints} points' : ''}', style: t.bodySmall?.copyWith(color: AppColors.slate500))),
                                  ]),
                                ),
                            ]),
                          ),
                        ],

                        // Stamp cards
                        if (d.stampCards.isNotEmpty) ...[
                          const SectionHeader(title: 'Stamp cards', padding: EdgeInsets.only(top: Space.xxl, bottom: Space.md)),
                          for (final c in d.stampCards)
                            Padding(
                              padding: const EdgeInsets.only(bottom: Space.md),
                              child: StampCardTile(name: c.name, total: c.totalStamps, filled: 0, finalReward: c.finalReward, milestones: c.milestones.map((m) => (count: m.count, reward: m.reward)).toList(), preview: true),
                            ),
                        ],

                        // Rewards catalogue
                        if (d.catalog.isNotEmpty) ...[
                          const SectionHeader(title: 'Redeem your points for', padding: EdgeInsets.only(top: Space.lg, bottom: Space.md)),
                          for (final c in d.catalog)
                            Padding(
                              padding: const EdgeInsets.only(bottom: Space.sm),
                              child: SurfaceCard(
                                padding: const EdgeInsets.all(Space.md),
                                child: Row(children: [
                                  NetImage(url: c.image, width: 52, height: 52, fallbackIcon: LucideIcons.gift),
                                  const SizedBox(width: Space.md),
                                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text(c.name, style: t.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                                    Text(c.visitBased ? 'Free after ${Fmt.plural(c.requiredVisits, 'visit')}' : '${Fmt.points(c.requiredPoints)} points', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
                                  ])),
                                ]),
                              ),
                            ),
                        ],

                        // Cashbacks / coupons / gift cards advertised in profile
                        if (d.cashbacks.isNotEmpty || d.coupons.isNotEmpty || d.giftCards.isNotEmpty) ...[
                          const SectionHeader(title: 'More rewards', padding: EdgeInsets.only(top: Space.lg, bottom: Space.md)),
                          for (final c in d.cashbacks) _RewardRow(icon: LucideIcons.banknote, color: AppColors.success, title: toStr(c['name']) ?? 'Cashback', subtitle: '${Fmt.money(toDouble(c['value']), currency: s.currency)} cashback${c['validity'] != null ? ' · valid ${c['validity']} days' : ''}'),
                          for (final c in d.coupons) _RewardRow(icon: LucideIcons.ticketPercent, color: AppColors.pink, title: toStr(c['name']) ?? 'Coupon', subtitle: c['discount_type'] == 'percentage' ? '${toDouble(c['value'])?.toStringAsFixed(0)}% off' : '${Fmt.money(toDouble(c['value']), currency: s.currency)} off'),
                          for (final g in d.giftCards) _RewardRow(icon: LucideIcons.gift, color: AppColors.purple, title: toStr(g['name']) ?? 'Gift card', subtitle: g['discount_type'] == 'percentage' ? '${toDouble(g['value'])?.toStringAsFixed(0)}% value' : Fmt.money(toDouble(g['value']), currency: s.currency)),
                        ],

                        if (d.referral != null && toInt(d.referral!['registration_points']) > 0) ...[
                          const SizedBox(height: Space.lg),
                          _RewardRow(icon: LucideIcons.users, color: AppColors.blueDeep, title: 'Refer a friend', subtitle: '${Fmt.points(d.referral!['registration_points'])} points when a friend joins through you'),
                        ],

                        // Offers
                        if (d.offers.isNotEmpty) ...[
                          const SectionHeader(title: 'Offers', padding: EdgeInsets.only(top: Space.xxl, bottom: Space.md)),
                          for (final o in d.offers) Padding(padding: const EdgeInsets.only(bottom: Space.md), child: OfferCard(offer: o)),
                        ],

                        // About
                        if ((d.bio != null && d.bio!.isNotEmpty) || s.address != null) ...[
                          const SectionHeader(title: 'About', padding: EdgeInsets.only(top: Space.lg, bottom: Space.md)),
                          if (d.bio != null && d.bio!.isNotEmpty) Text(d.bio!, style: t.bodyMedium?.copyWith(color: AppColors.slate600)),
                          if (s.address != null && s.address!.isNotEmpty) ...[
                            const SizedBox(height: Space.md),
                            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              const Icon(LucideIcons.mapPin, size: 16, color: AppColors.slate500),
                              const SizedBox(width: 6),
                              Expanded(child: Text(s.address!, style: t.bodySmall?.copyWith(color: AppColors.slate600))),
                            ]),
                          ],
                        ],
                        const SizedBox(height: Space.xxxl),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _openDirections(BuildContext context, ShopDetail d) async {
    final s = d.shop;
    final url = s.hasLocation
        ? 'https://www.google.com/maps/dir/?api=1&destination=${s.latitude},${s.longitude}'
        : d.googleMapLink!;
    await _launch(context, url);
  }

  Future<void> _launch(BuildContext context, String url) async {
    final uri = Uri.tryParse(url.startsWith('http') || url.startsWith('tel:') ? url : 'https://$url');
    if (uri == null || !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (context.mounted) showToast(context, 'Could not open that link.', error: true);
    }
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 10), backgroundColor: Colors.white),
      icon: Icon(icon, size: 17),
      label: Text(label, overflow: TextOverflow.ellipsis),
    );
  }
}

class _RewardRow extends StatelessWidget {
  const _RewardRow({required this.icon, required this.color, required this.title, required this.subtitle});
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.sm),
      child: SurfaceCard(
        padding: const EdgeInsets.all(Space.md),
        child: Row(children: [
          IconBox(icon, color: color, size: 40),
          const SizedBox(width: Space.md),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: t.titleSmall),
            Text(subtitle, style: t.bodySmall?.copyWith(color: AppColors.slate500)),
          ])),
        ]),
      ),
    );
  }
}
