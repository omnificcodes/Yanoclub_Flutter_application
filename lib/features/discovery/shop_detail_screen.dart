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
import '../../core/widgets/motion.dart';
import '../../core/widgets/states.dart';
import '../../shared/models/shop.dart';
import '../auth/auth_flow.dart';
import '../auth/session_controller.dart';
import '../customer/customer_providers.dart';
import '../merchant/industry.dart';
import '../stamp_cards/stamp_card_widgets.dart';
import 'discovery_providers.dart';
import 'discovery_screens.dart';
import 'discovery_widgets.dart';

/// Shop page: hero cover, identity card, quick facts, actions, then every
/// reward and detail the merchant published, in the order a customer cares.
class ShopDetailScreen extends ConsumerWidget {
  const ShopDetailScreen({super.key, required this.id});
  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(shopDetailProvider(id));
    return Scaffold(
      backgroundColor: AppColors.background,
      body: detail.when(
        loading: () => const _DetailSkeleton(),
        error: (e, _) => Scaffold(
          appBar: AppBar(),
          body: ErrorState(error: e, onRetry: () => ref.invalidate(shopDetailProvider(id))),
        ),
        data: (d) => _ShopDetailBody(detail: d),
      ),
    );
  }
}

class _ShopDetailBody extends ConsumerStatefulWidget {
  const _ShopDetailBody({required this.detail});
  final ShopDetail detail;

  @override
  ConsumerState<_ShopDetailBody> createState() => _ShopDetailBodyState();
}

class _ShopDetailBodyState extends ConsumerState<_ShopDetailBody> {
  final _scroll = ScrollController();
  bool _collapsed = false;
  bool _ordering = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final c = _scroll.offset > 200;
      if (c != _collapsed) setState(() => _collapsed = c);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.detail;
    final s = d.shop;
    final t = Theme.of(context).textTheme;
    final session = ref.watch(sessionProvider).value;
    final isMember = session != null && session.isCustomer;
    final theme = IndustryTheme.of(s.category);
    final dist = Fmt.distance(s.distanceKm);
    final hasAbout = (d.bio != null && d.bio!.isNotEmpty) || d.amenities.isNotEmpty || (s.address != null && s.address!.isNotEmpty) || d.establishedYear != null;
    final socials = _socialLinks(d);
    final hasMore = d.cashbacks.isNotEmpty || d.coupons.isNotEmpty || d.giftCards.isNotEmpty || (d.referral != null && toInt(d.referral!['registration_points']) > 0);
    // With online ordering on, priced items are listed in the order section; this row keeps the rewards.
    final rewards = d.canOrder ? d.catalog.where((c) => c.redeemable || !c.orderable).toList() : d.catalog;
    var i = 0;

    return CustomScrollView(
      controller: _scroll,
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverAppBar(
          expandedHeight: 300,
          pinned: true,
          stretch: true,
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          leading: Padding(
            padding: const EdgeInsets.only(left: 8),
            child: RoundIconButton(icon: LucideIcons.arrowLeft, onTap: () => context.canPop() ? context.pop() : context.go('/')),
          ),
          leadingWidth: 56,
          title: AnimatedOpacity(
            opacity: _collapsed ? 1 : 0,
            duration: const Duration(milliseconds: 180),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                NetImage(url: s.logo, width: 28, height: 28, radius: 8, fallbackText: s.name),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(s.name, style: t.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ],
            ),
          ),
          centerTitle: false,
          actions: [
            RoundIconButton(icon: LucideIcons.share2, onTap: () => _share(d)),
            const SizedBox(width: 8),
          ],
          flexibleSpace: FlexibleSpaceBar(
            stretchModes: const [StretchMode.zoomBackground],
            background: _Hero(shop: s, theme: theme),
          ),
        ),

        // Identity card overlapping the hero
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.page),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: Space.xs),
                FadeSlideIn(
                  index: i++,
                  child: _IdentityCard(detail: d, distance: dist, accent: theme.accent),
                ),
                const SizedBox(height: Space.lg),
                FadeSlideIn(
                  index: i++,
                  child: _ActionRow(detail: d, onLaunch: (u) => _launch(context, u), onShare: () => _share(d)),
                ),
                const SizedBox(height: Space.xl),

                // Membership
                FadeSlideIn(
                  index: i++,
                  child: isMember
                      ? SurfaceCard(
                          onTap: () => context.push('/me/shops/${s.id}'),
                          padding: const EdgeInsets.all(Space.lg),
                          child: Row(
                            children: [
                              const IconBox(LucideIcons.wallet, color: AppColors.success),
                              const SizedBox(width: Space.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Your rewards here', style: t.titleSmall),
                                    Text('Points, stamps and history at ${s.name}', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
                                  ],
                                ),
                              ),
                              const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.slate400),
                            ],
                          ),
                        )
                      : _JoinBanner(
                          shop: s,
                          onSignIn: () => requireSignIn(context, ref, reason: 'Sign in to earn and redeem rewards at ${s.name}.', returnTo: '/shops/${s.id}'),
                        ),
                ),

                // Order or book online
                if (d.canOrder) ...[
                  _Header(d.shopTabLabel ?? 'Shop', trailing: d.orderableItems.isEmpty ? null : '${d.orderableItems.length}'),
                  FadeSlideIn(
                    index: i++,
                    child: _OrderCard(detail: d, accent: theme.accent, opening: _ordering, onOrder: () => _order(d)),
                  ),
                ],

                // Gallery
                if (d.gallery.isNotEmpty) ...[
                  _Header('Photos', trailing: '${d.gallery.length}'),
                  FadeSlideIn(
                    index: i++,
                    child: _GalleryStrip(images: d.gallery, name: s.name),
                  ),
                ],

                // Hours
                if (d.openingHours != null) ...[
                  const _Header('Opening hours'),
                  FadeSlideIn(
                    index: i++,
                    child: _HoursCard(detail: d),
                  ),
                ],

                // Earn
                if (s.earnRules.isNotEmpty || d.valuePerPoint > 0) ...[
                  const _Header('How you earn'),
                  FadeSlideIn(
                    index: i++,
                    child: _EarnCard(detail: d, accent: theme.accent),
                  ),
                ],

                // Stamp cards
                if (d.stampCards.isNotEmpty) ...[
                  const _Header('Stamp cards'),
                  for (final c in d.stampCards)
                    FadeSlideIn(
                      index: i++,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: Space.md),
                        child: StampCardTile(
                          name: c.name,
                          total: c.totalStamps,
                          filled: 0,
                          finalReward: c.finalReward,
                          milestones: c.milestones.map((m) => (count: m.count, reward: m.reward)).toList(),
                          preview: true,
                        ),
                      ),
                    ),
                ],

                // Catalogue
                if (rewards.isNotEmpty) ...[
                  _Header('Redeem your points for', trailing: '${rewards.length}'),
                  FadeSlideIn(
                    index: i++,
                    child: _CatalogRow(items: rewards, accent: theme.accent),
                  ),
                ],

                // More rewards
                if (hasMore) ...[
                  const _Header('More ways to save'),
                  FadeSlideIn(
                    index: i++,
                    child: SurfaceCard(
                      padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.xs),
                      child: Column(
                        children: [
                          for (final c in d.cashbacks)
                            _RewardRow(
                              icon: LucideIcons.banknote,
                              color: AppColors.success,
                              title: toStr(c['name']) ?? 'Cashback',
                              subtitle: '${Fmt.money(toDouble(c['value']), currency: s.currency)} cashback${c['validity'] != null ? ' · valid ${c['validity']} days' : ''}',
                            ),
                          for (final c in d.coupons)
                            _RewardRow(
                              icon: LucideIcons.ticketPercent,
                              color: AppColors.pink,
                              title: toStr(c['name']) ?? 'Coupon',
                              subtitle: c['discount_type'] == 'percentage' ? '${toDouble(c['value'])?.toStringAsFixed(0)}% off' : '${Fmt.money(toDouble(c['value']), currency: s.currency)} off',
                            ),
                          for (final g in d.giftCards)
                            _RewardRow(
                              icon: LucideIcons.gift,
                              color: AppColors.purple,
                              title: toStr(g['name']) ?? 'Gift card',
                              subtitle: g['discount_type'] == 'percentage' ? '${toDouble(g['value'])?.toStringAsFixed(0)}% value' : Fmt.money(toDouble(g['value']), currency: s.currency),
                            ),
                          if (d.referral != null && toInt(d.referral!['registration_points']) > 0)
                            _RewardRow(
                              icon: LucideIcons.users,
                              color: AppColors.blueDeep,
                              title: 'Refer a friend',
                              subtitle: '${Fmt.points(d.referral!['registration_points'])} points when a friend joins through you',
                            ),
                        ],
                      ),
                    ),
                  ),
                ],

                // Offers
                if (d.offers.isNotEmpty) ...[
                  _Header('Offers', trailing: '${d.offers.length}'),
                  for (final o in d.offers)
                    FadeSlideIn(
                      index: i++,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: Space.md),
                        child: OfferCard(offer: o),
                      ),
                    ),
                ],

                // About
                if (hasAbout) ...[
                  _Header('About ${s.name}'),
                  FadeSlideIn(
                    index: i++,
                    child: _AboutCard(detail: d, accent: theme.accent, onDirections: () => _openDirections(context, d)),
                  ),
                ],

                // Find them online
                if (socials.isNotEmpty) ...[
                  const _Header('Find them online'),
                  FadeSlideIn(
                    index: i++,
                    child: Wrap(
                      spacing: Space.sm,
                      runSpacing: Space.sm,
                      children: [for (final l in socials) _SocialChip(link: l, onTap: () => _launch(context, l.url))],
                    ),
                  ),
                ],

                const SizedBox(height: Space.xxxl),
                Center(
                  child: Text('Rewards powered by YanoClub', style: t.bodySmall?.copyWith(color: AppColors.slate400)),
                ),
                const SizedBox(height: Space.xxl),
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<_SocialLink> _socialLinks(ShopDetail d) => [
    if (d.website != null && d.website!.isNotEmpty) _SocialLink('Website', LucideIcons.globe, d.website!, AppColors.blueDeep),
    if (d.instagram != null && d.instagram!.isNotEmpty) _SocialLink('Instagram', LucideIcons.camera, d.instagram!, AppColors.pink),
    if (d.facebook != null && d.facebook!.isNotEmpty) _SocialLink('Facebook', LucideIcons.thumbsUp, d.facebook!, AppColors.royal),
    if (d.googleReviewLink != null && d.googleReviewLink!.isNotEmpty) _SocialLink('Rate on Google', LucideIcons.star, d.googleReviewLink!, AppColors.amber),
  ];

  Future<void> _share(ShopDetail d) => SharePlus.instance.share(ShareParams(text: '${d.shop.name} on YanoClub — earn rewards here: ${AppConfig.webBaseUrl}/shops/${d.shop.id}'));

  /// Opens the shop's order page. A signed-in customer gets a link that signs them in
  /// there too, so the order is theirs and earns points; everyone else gets the public page.
  Future<void> _order(ShopDetail d) async {
    final fallback = d.orderUrl;
    if (_ordering || fallback == null) return;
    setState(() => _ordering = true);
    var url = fallback;
    try {
      final session = ref.read(sessionProvider).value;
      if (session != null && session.isCustomer) {
        url = await ref.read(customerRepositoryProvider).orderLink(d.shop.id) ?? fallback;
      }
    } catch (_) {
      // Offline or an older server: the public page still takes the order.
    }
    if (!mounted) return;
    setState(() => _ordering = false);
    await _launch(context, url);
    ref.invalidate(customerOrdersProvider); // so "Orders & bookings" is fresh when they come back
  }

  Future<void> _openDirections(BuildContext context, ShopDetail d) async {
    final s = d.shop;
    final url = s.hasLocation ? 'https://www.google.com/maps/dir/?api=1&destination=${s.latitude},${s.longitude}' : d.googleMapLink;
    if (url == null) return;
    await _launch(context, url);
  }

  Future<void> _launch(BuildContext context, String url) async {
    final hasScheme = url.startsWith('http') || url.startsWith('tel:') || url.startsWith('mailto:');
    final uri = Uri.tryParse(hasScheme ? url : 'https://$url');
    if (uri == null || !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (context.mounted) showToast(context, 'Could not open that link.', error: true);
    }
  }
}

// ── Hero ─────────────────────────────────────────────────────────────────────

const double _sheetLip = 26;

class _Hero extends StatelessWidget {
  const _Hero({required this.shop, required this.theme});
  final Shop shop;
  final IndustryTheme theme;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // Behind the lip's corners: continue the cover/gradient so the curve reads as a cut-out.
        Positioned.fill(
          child: shop.cover != null && shop.cover!.isNotEmpty
              ? NetImage(url: shop.cover, radius: 0)
              : DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [theme.accent, AppColors.blueDeep]),
                  ),
                ),
        ),
        Positioned.fill(
          bottom: _sheetLip,
          child: shop.cover != null && shop.cover!.isNotEmpty
              ? NetImage(url: shop.cover, radius: 0)
              : Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [theme.accent, AppColors.blueDeep]),
                  ),
                  child: Stack(
                    children: [
                      const GlowBlobs(),
                      Positioned(
                        right: -20,
                        bottom: 30,
                        child: Opacity(opacity: 0.16, child: Icon(theme.icon, size: 180, color: Colors.white)),
                      ),
                    ],
                  ),
                ),
        ),
        // Legibility scrim for the round buttons: darker at the top, clear below.
        const Positioned.fill(
          bottom: _sheetLip,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: [0, 0.5], colors: [Color(0x3D000000), Color(0x00000000)]),
            ),
          ),
        ),
        // The content sheet's rounded lip, drawn here so nothing has to overlap the pinned bar.
        const Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: _sheetLip + 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
            ),
          ),
        ),
      ],
    );
  }
}

// ── Identity card ────────────────────────────────────────────────────────────

class _IdentityCard extends StatelessWidget {
  const _IdentityCard({required this.detail, required this.distance, required this.accent});
  final ShopDetail detail;
  final String? distance;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final d = detail;
    final s = d.shop;
    final t = Theme.of(context).textTheme;
    final today = d.hoursToday;
    final tagline = d.tagline ?? s.subtitle;

    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(Radii.xl),
        border: Border.all(color: AppColors.hairline),
        boxShadow: Shadows.floating,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.hairline),
                ),
                child: NetImage(url: s.logo, width: 72, height: 72, radius: 17, fallbackText: s.name),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(s.name, style: t.headlineSmall?.copyWith(height: 1.1), maxLines: 2, overflow: TextOverflow.ellipsis),
                        ),
                        const SizedBox(width: 6),
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Tooltip(
                            message: 'Verified YanoClub partner',
                            child: Icon(LucideIcons.badgeCheck, size: 20, color: accent),
                          ),
                        ),
                      ],
                    ),
                    if (tagline != null && tagline.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        tagline,
                        style: t.bodyMedium?.copyWith(color: AppColors.slate600, height: 1.3),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (d.openNow != null) _OpenChip(open: d.openNow!, today: today),
              if (s.categoryLabel != null) Pill(s.categoryLabel!, icon: categoryIcon(s.category)),
              if (distance != null) Pill(distance!, icon: LucideIcons.navigation, color: AppColors.infoSoft, textColor: AppColors.blueDeep),
              if (d.establishedYear != null) Pill('Since ${d.establishedYear}', icon: LucideIcons.award, color: AppColors.warningSoft, textColor: AppColors.warning),
            ],
          ),
          if (s.address != null && s.address!.isNotEmpty) ...[
            const SizedBox(height: Space.md),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(LucideIcons.mapPin, size: 15, color: AppColors.slate400),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    s.address!,
                    style: t.bodySmall?.copyWith(color: AppColors.slate500, height: 1.35),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
          // Quick facts
          const SizedBox(height: Space.lg),
          Container(
            padding: const EdgeInsets.symmetric(vertical: Space.md),
            decoration: BoxDecoration(color: AppColors.slate50, borderRadius: BorderRadius.circular(Radii.md)),
            child: Row(
              children: [
                Expanded(
                  child: _Fact(value: s.headlineRule?.describeShort() ?? '—', label: 'you earn'),
                ),
                _factDivider(),
                Expanded(
                  child: _Fact(value: '${d.stampCards.length}', label: d.stampCards.length == 1 ? 'stamp card' : 'stamp cards'),
                ),
                _factDivider(),
                Expanded(
                  child: _Fact(value: '${d.offers.length}', label: d.offers.length == 1 ? 'offer' : 'offers'),
                ),
                _factDivider(),
                Expanded(
                  child: _Fact(value: '${d.catalog.length}', label: 'rewards'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _factDivider() => Container(width: 1, height: 28, color: AppColors.hairline);
}

class _Fact extends StatelessWidget {
  const _Fact({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: AppColors.slate900),
          ),
        ),
        const SizedBox(height: 1),
        Text(
          label,
          style: t.bodySmall?.copyWith(color: AppColors.slate500, fontSize: 11),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

class _OpenChip extends StatelessWidget {
  const _OpenChip({required this.open, this.today});
  final bool open;
  final OpeningDay? today;

  @override
  Widget build(BuildContext context) {
    final color = open ? AppColors.success : AppColors.danger;
    final bg = open ? AppColors.successSoft : AppColors.dangerSoft;
    final text = open
        ? (today?.close != null ? 'Open · closes ${OpeningDay.fmtTime(today!.close!)}' : 'Open now')
        : (today != null && !today!.closed && today!.open != null ? 'Closed · opens ${OpeningDay.fmtTime(today!.open!)}' : 'Closed today');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(Radii.pill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
              boxShadow: [BoxShadow(color: color.withValues(alpha: 0.45), blurRadius: 6, spreadRadius: 1)],
            ),
          ),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );
  }
}

// ── Actions ──────────────────────────────────────────────────────────────────

class _ActionRow extends StatelessWidget {
  const _ActionRow({required this.detail, required this.onLaunch, required this.onShare});
  final ShopDetail detail;
  final void Function(String url) onLaunch;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final d = detail;
    final s = d.shop;
    final phone = d.contactPhone;
    final wa = d.whatsapp;
    final actions = <_Action>[
      if (phone != null && phone.isNotEmpty) _Action('Call', LucideIcons.phone, AppColors.blueDeep, () => onLaunch('tel:$phone')),
      if (wa != null && wa.isNotEmpty)
        _Action('WhatsApp', LucideIcons.messageCircle, AppColors.success, () => onLaunch('https://wa.me/$wa?text=${Uri.encodeComponent('Hi ${s.name}, I found you on YanoClub.')}')),
      if (s.hasLocation || d.googleMapLink != null)
        _Action(
          'Directions',
          LucideIcons.navigation,
          AppColors.royal,
          () => onLaunch(s.hasLocation ? 'https://www.google.com/maps/dir/?api=1&destination=${s.latitude},${s.longitude}' : d.googleMapLink!),
        ),
      _Action('Share', LucideIcons.share2, AppColors.slate700, onShare),
    ];

    return Row(
      children: [
        for (var k = 0; k < actions.length; k++) ...[if (k > 0) const SizedBox(width: Space.sm), Expanded(child: _ActionButton(action: actions[k]))],
      ],
    );
  }
}

class _Action {
  const _Action(this.label, this.icon, this.color, this.onTap);
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.action});
  final _Action action;

  @override
  Widget build(BuildContext context) {
    return PressScale(
      onTap: action.onTap,
      child: Semantics(
        button: true,
        label: action.label,
        child: Column(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.hairline),
                boxShadow: Shadows.card,
              ),
              child: Icon(action.icon, size: 21, color: action.color),
            ),
            const SizedBox(height: 6),
            Text(
              action.label,
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.slate700),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _JoinBanner extends StatelessWidget {
  const _JoinBanner({required this.shop, required this.onSignIn});
  final Shop shop;
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(Radii.lg), boxShadow: Shadows.raised),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Earn rewards at ${shop.name}', style: t.titleSmall?.copyWith(color: Colors.white)),
                const SizedBox(height: 2),
                Text('Sign in and show your QR at the counter.', style: t.bodySmall?.copyWith(color: Colors.white.withValues(alpha: 0.9))),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.blueDeep, minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 14)),
            onPressed: onSignIn,
            child: const Text('Sign in'),
          ),
        ],
      ),
    );
  }
}

// ── Gallery ──────────────────────────────────────────────────────────────────

class _GalleryStrip extends StatelessWidget {
  const _GalleryStrip({required this.images, required this.name});
  final List<String> images;
  final String name;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 150,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        physics: const BouncingScrollPhysics(),
        itemCount: images.length,
        separatorBuilder: (_, _) => const SizedBox(width: Space.sm),
        itemBuilder: (context, k) => PressScale(
          onTap: () => _GalleryViewer.open(context, images, k, name),
          child: NetImage(url: images[k], width: k == 0 ? 220 : 160, height: 150, radius: Radii.md, fallbackIcon: LucideIcons.image),
        ),
      ),
    );
  }
}

class _GalleryViewer extends StatefulWidget {
  const _GalleryViewer({required this.images, required this.initial, required this.name});
  final List<String> images;
  final int initial;
  final String name;

  static Future<void> open(BuildContext context, List<String> images, int initial, String name) => Navigator.of(context, rootNavigator: true).push(
    PageRouteBuilder(
      opaque: false,
      barrierColor: Colors.black,
      pageBuilder: (_, _, _) => _GalleryViewer(images: images, initial: initial, name: name),
      transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
    ),
  );

  @override
  State<_GalleryViewer> createState() => _GalleryViewerState();
}

class _GalleryViewerState extends State<_GalleryViewer> {
  late final PageController _page = PageController(initialPage: widget.initial);
  late int _index = widget.initial;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          PageView.builder(
            controller: _page,
            itemCount: widget.images.length,
            onPageChanged: (k) => setState(() => _index = k),
            itemBuilder: (_, k) => InteractiveViewer(
              minScale: 1,
              maxScale: 4,
              child: Center(
                child: NetImage(url: widget.images[k], radius: 0, fit: BoxFit.contain),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(Space.md),
              child: Row(
                children: [
                  RoundIconButton(icon: LucideIcons.x, onTap: () => Navigator.of(context).pop()),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(Radii.pill)),
                    child: Text(
                      '${_index + 1} / ${widget.images.length}',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(Space.lg),
                child: Text(
                  widget.name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Opening hours ────────────────────────────────────────────────────────────

class _HoursCard extends StatefulWidget {
  const _HoursCard({required this.detail});
  final ShopDetail detail;

  @override
  State<_HoursCard> createState() => _HoursCardState();
}

class _HoursCardState extends State<_HoursCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final d = widget.detail;
    final days = d.openingHours ?? const <OpeningDay>[];
    final today = d.hoursToday;
    final t = Theme.of(context).textTheme;
    final open = d.openNow ?? false;

    return SurfaceCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(Radii.lg),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.all(Space.lg),
              child: Row(
                children: [
                  IconBox(LucideIcons.clock, color: open ? AppColors.success : AppColors.danger),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(open ? 'Open now' : 'Closed now', style: t.titleSmall?.copyWith(color: open ? AppColors.success : AppColors.danger)),
                        const SizedBox(height: 2),
                        Text(today == null ? 'Hours not set for today' : '${today.label} · ${today.text}', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
                      ],
                    ),
                  ),
                  AnimatedRotation(
                    turns: _expanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: const Icon(LucideIcons.chevronDown, size: 18, color: AppColors.slate400),
                  ),
                ],
              ),
            ),
          ),
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 200),
            crossFadeState: _expanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
            firstChild: const SizedBox(width: double.infinity),
            secondChild: Padding(
              padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.md),
              child: Column(
                children: [
                  const Divider(height: 1, color: AppColors.hairline),
                  const SizedBox(height: Space.sm),
                  for (final day in days)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 100,
                            child: Text(
                              day.label,
                              style: t.bodyMedium?.copyWith(
                                fontWeight: day.day == today?.day ? FontWeight.w800 : FontWeight.w500,
                                color: day.day == today?.day ? AppColors.slate900 : AppColors.slate600,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              day.text,
                              textAlign: TextAlign.right,
                              style: t.bodyMedium?.copyWith(color: day.closed ? AppColors.danger : AppColors.slate700, fontWeight: day.day == today?.day ? FontWeight.w700 : FontWeight.w500),
                            ),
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
    );
  }
}

// ── Earn ─────────────────────────────────────────────────────────────────────

class _EarnCard extends StatelessWidget {
  const _EarnCard({required this.detail, required this.accent});
  final ShopDetail detail;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final d = detail;
    final s = d.shop;
    final t = Theme.of(context).textTheme;
    return SurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
      child: Column(
        children: [
          for (final r in s.earnRules)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: IconBox(r.isRegisterBonus ? LucideIcons.partyPopper : LucideIcons.coins, size: 38, color: r.isRegisterBonus ? AppColors.purple : accent),
              title: Text(r.describe(s.currency), style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
              subtitle: r.pointsValidity != null ? Text('Points valid ${r.pointsValidity} days', style: t.bodySmall?.copyWith(color: AppColors.slate500)) : null,
            ),
          if (d.valuePerPoint > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.sm, top: Space.xs),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm),
                decoration: BoxDecoration(color: AppColors.slate50, borderRadius: BorderRadius.circular(Radii.sm)),
                child: Row(
                  children: [
                    const Icon(LucideIcons.info, size: 15, color: AppColors.slate400),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '1 point = ${Fmt.money(d.valuePerPoint, currency: s.currency, compactDecimals: false)} here${d.minimumRedeemPoints > 0 ? ' · redeem from ${Fmt.points(d.minimumRedeemPoints)} points' : ''}',
                        style: t.bodySmall?.copyWith(color: AppColors.slate600),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Catalogue ────────────────────────────────────────────────────────────────

class _CatalogRow extends StatelessWidget {
  const _CatalogRow({required this.items, required this.accent});
  final List<CatalogReward> items;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SizedBox(
      height: 196,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        physics: const BouncingScrollPhysics(),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: Space.sm),
        itemBuilder: (context, k) {
          final c = items[k];
          return SizedBox(
            width: 150,
            child: SurfaceCard(
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(Radii.lg)),
                    child: c.image != null
                        ? NetImage(url: c.image, width: 150, height: 100, radius: 0)
                        : Container(
                            width: 150,
                            height: 100,
                            color: accent.withValues(alpha: 0.08),
                            child: Icon(LucideIcons.gift, size: 36, color: accent),
                          ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Space.md, Space.sm, Space.md, Space.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.name, style: t.titleSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 4),
                        Text(
                          c.visitBased ? 'After ${Fmt.plural(c.requiredVisits, 'visit')}' : '${Fmt.points(c.requiredPoints)} pts',
                          style: t.bodySmall?.copyWith(color: accent, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ── Order online ─────────────────────────────────────────────────────────────

/// What can be ordered or booked online, and the button that opens the shop's order page.
class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.detail, required this.accent, required this.opening, required this.onOrder});
  final ShopDetail detail;
  final Color accent;
  final bool opening;
  final VoidCallback onOrder;

  static const _shown = 4;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final items = detail.orderableItems;
    final more = items.length - _shown;

    return SurfaceCard(
      padding: const EdgeInsets.all(Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final c in items.take(_shown))
            Padding(
              padding: const EdgeInsets.only(bottom: Space.md),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: opening ? null : onOrder,
                child: Row(
                  children: [
                    c.image != null
                        ? NetImage(url: c.image, width: 46, height: 46, radius: 12)
                        : IconBox(c.type == 'service' ? LucideIcons.calendarCheck : LucideIcons.shoppingBag, size: 46, color: accent),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(c.name, style: t.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                          if (c.price > 0) Text(Fmt.money(c.price, currency: detail.shop.currency), style: t.bodySmall?.copyWith(color: AppColors.slate600, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(color: accent.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(Radii.pill)),
                      child: Text(c.orderButton!, style: TextStyle(color: accent, fontWeight: FontWeight.w800, fontSize: 12)),
                    ),
                  ],
                ),
              ),
            ),
          if (more > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.md),
              child: Text('and ${Fmt.plural(more, 'more item')} on the order page', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
            ),
          GradientButton(label: detail.orderButton ?? 'Order online', icon: LucideIcons.shoppingBag, loading: opening, onPressed: onOrder),
          const SizedBox(height: Space.sm),
          Text('Opens ${detail.shop.name}\'s order page. Track it later in Profile > Orders & bookings.', textAlign: TextAlign.center, style: t.bodySmall?.copyWith(color: AppColors.slate500, fontSize: 11.5)),
        ],
      ),
    );
  }
}

// ── About ────────────────────────────────────────────────────────────────────

class _AboutCard extends StatelessWidget {
  const _AboutCard({required this.detail, required this.accent, required this.onDirections});
  final ShopDetail detail;
  final Color accent;
  final VoidCallback onDirections;

  @override
  Widget build(BuildContext context) {
    final d = detail;
    final s = d.shop;
    final t = Theme.of(context).textTheme;
    final canNavigate = s.hasLocation || d.googleMapLink != null;

    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (d.bio != null && d.bio!.isNotEmpty) ...[_ExpandableText(d.bio!), const SizedBox(height: Space.md)],
          if (d.establishedYear != null) ...[
            Row(
              children: [
                const Icon(LucideIcons.award, size: 15, color: AppColors.slate400),
                const SizedBox(width: 6),
                Expanded(
                  child: Text('Serving customers since ${d.establishedYear}', style: t.bodySmall?.copyWith(color: AppColors.slate600)),
                ),
              ],
            ),
            const SizedBox(height: Space.md),
          ],
          if (d.amenities.isNotEmpty) ...[
            Text('Amenities', style: t.labelLarge?.copyWith(color: AppColors.slate500)),
            const SizedBox(height: Space.sm),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final a in d.amenities) _AmenityChip(slug: a, accent: accent)],
            ),
            const SizedBox(height: Space.md),
          ],
          if (s.address != null && s.address!.isNotEmpty)
            PressScale(
              onTap: canNavigate ? onDirections : null,
              child: Container(
                padding: const EdgeInsets.all(Space.md),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(Radii.md),
                  gradient: LinearGradient(colors: [accent.withValues(alpha: 0.10), AppColors.blue.withValues(alpha: 0.06)]),
                ),
                child: Row(
                  children: [
                    IconBox(LucideIcons.mapPin, color: accent, size: 42),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Location', style: t.labelLarge?.copyWith(color: AppColors.slate500)),
                          Text(s.address!, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600, height: 1.3)),
                        ],
                      ),
                    ),
                    if (canNavigate) ...[const SizedBox(width: Space.sm), Icon(LucideIcons.navigation, size: 18, color: accent)],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ExpandableText extends StatefulWidget {
  const _ExpandableText(this.text);
  final String text;

  @override
  State<_ExpandableText> createState() => _ExpandableTextState();
}

class _ExpandableTextState extends State<_ExpandableText> {
  bool _more = false;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final long = widget.text.length > 180;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.text,
          style: t.bodyMedium?.copyWith(color: AppColors.slate600, height: 1.45),
          maxLines: _more ? null : 4,
          overflow: _more ? null : TextOverflow.ellipsis,
        ),
        if (long)
          GestureDetector(
            onTap: () => setState(() => _more = !_more),
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                _more ? 'Show less' : 'Read more',
                style: t.bodySmall?.copyWith(color: AppColors.blueDeep, fontWeight: FontWeight.w700),
              ),
            ),
          ),
      ],
    );
  }
}

/// Amenity slugs saved by the merchant dashboard, with a label and icon each.
const amenityCatalog = <String, (String, IconData)>{
  'parking': ('Parking', LucideIcons.circleParking),
  'card': ('Cards accepted', LucideIcons.creditCard),
  'upi': ('UPI payments', LucideIcons.smartphoneNfc),
  'wifi': ('Free Wi-Fi', LucideIcons.wifi),
  'ac': ('Air conditioned', LucideIcons.snowflake),
  'delivery': ('Home delivery', LucideIcons.bike),
  'takeaway': ('Takeaway', LucideIcons.shoppingBag),
  'family': ('Family friendly', LucideIcons.baby),
  'wheelchair': ('Wheelchair access', LucideIcons.accessibility),
  'pets': ('Pet friendly', LucideIcons.pawPrint),
  'veg': ('Pure veg', LucideIcons.leaf),
  'appointment': ('By appointment', LucideIcons.calendarCheck),
  'open_late': ('Open late', LucideIcons.moon),
  'restroom': ('Restroom', LucideIcons.doorOpen),
};

class _AmenityChip extends StatelessWidget {
  const _AmenityChip({required this.slug, required this.accent});
  final String slug;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final entry = amenityCatalog[slug];
    final label = entry?.$1 ?? slug.replaceAll('_', ' ');
    final icon = entry?.$2 ?? LucideIcons.check;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.slate50,
        borderRadius: BorderRadius.circular(Radii.pill),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: accent),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.slate700),
          ),
        ],
      ),
    );
  }
}

// ── Social ───────────────────────────────────────────────────────────────────

class _SocialLink {
  const _SocialLink(this.label, this.icon, this.url, this.color);
  final String label;
  final IconData icon;
  final String url;
  final Color color;
}

class _SocialChip extends StatelessWidget {
  const _SocialChip({required this.link, required this.onTap});
  final _SocialLink link;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressScale(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(Radii.pill),
          border: Border.all(color: AppColors.hairline),
          boxShadow: Shadows.card,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(link.icon, size: 16, color: link.color),
            const SizedBox(width: 8),
            Text(
              link.label,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.slate800),
            ),
            const SizedBox(width: 4),
            const Icon(LucideIcons.arrowUpRight, size: 14, color: AppColors.slate400),
          ],
        ),
      ),
    );
  }
}

// ── Bits ─────────────────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  const _Header(this.title, {this.trailing});
  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: Space.xxl, bottom: Space.md),
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          ),
          if (trailing != null) Pill(trailing!, small: true),
        ],
      ),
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
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: IconBox(icon, color: color, size: 40),
      title: Text(title, style: t.titleSmall),
      subtitle: Text(subtitle, style: t.bodySmall?.copyWith(color: AppColors.slate500)),
    );
  }
}

/// Placeholder shapes while the shop loads; same silhouette as the page.
class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();

  @override
  Widget build(BuildContext context) {
    Widget box(double w, double h, [double r = Radii.md]) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(color: AppColors.slate100, borderRadius: BorderRadius.circular(r)),
    );
    return Stack(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            box(double.infinity, 300 - _sheetLip, 0),
            Padding(
              padding: const EdgeInsets.only(top: Space.md),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.page),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(Space.lg),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(Radii.xl),
                        border: Border.all(color: AppColors.hairline),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              box(78, 78, 20),
                              const SizedBox(width: Space.md),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [box(180, 22), const SizedBox(height: 8), box(120, 14)]),
                              ),
                            ],
                          ),
                          const SizedBox(height: Space.lg),
                          box(double.infinity, 56),
                        ],
                      ),
                    ),
                    const SizedBox(height: Space.lg),
                    Row(
                      children: [for (var k = 0; k < 4; k++) Expanded(child: Center(child: box(52, 52, 26)))],
                    ),
                    const SizedBox(height: Space.xl),
                    box(double.infinity, 80, Radii.lg),
                  ],
                ),
              ),
            ),
          ],
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: RoundIconButton(icon: LucideIcons.arrowLeft, onTap: () => context.canPop() ? context.pop() : context.go('/')),
          ),
        ),
        const Center(child: CircularProgressIndicator()),
      ],
    );
  }
}
