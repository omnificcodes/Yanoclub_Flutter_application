import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/motion.dart';
import '../../shared/models/shop.dart';
import '../merchant/industry.dart';

// ── Ad banners ──────────────────────────────────────────────────────────────

/// Admin promo images under the categories. Slides horizontally: one banner
/// fills the strip and the next peeks in at the right. Auto-advances every few
/// seconds unless the OS asks for reduced motion; a touch pauses it.
class AdBannerCarousel extends StatefulWidget {
  const AdBannerCarousel({super.key, required this.banners, this.height = 150});
  final List<AdBanner> banners;
  final double height;

  @override
  State<AdBannerCarousel> createState() => _AdBannerCarouselState();
}

class _AdBannerCarouselState extends State<AdBannerCarousel> {
  late final PageController _page = PageController(viewportFraction: 0.88);
  Timer? _timer;
  int _index = 0;
  bool _userTouched = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _arm());
  }

  void _arm() {
    _timer?.cancel();
    if (!mounted || widget.banners.length < 2 || MediaQuery.of(context).disableAnimations) return;
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || _userTouched || !_page.hasClients) return;
      final next = (_index + 1) % widget.banners.length;
      _page.animateToPage(next, duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _page.dispose();
    super.dispose();
  }

  Future<void> _open(AdBanner b) async {
    final link = b.link;
    if (link == null || link.isEmpty) return;
    final uri = Uri.tryParse(link);
    if (uri == null) return;
    Haptics.select();
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.banners;
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: Space.xl),
      child: Column(
        children: [
          SizedBox(
            height: widget.height,
            child: Listener(
              onPointerDown: (_) => _userTouched = true,
              onPointerUp: (_) {
                _userTouched = false;
                _arm();
              },
              // Horizontal paging; the page controller's viewport fraction leaves the
              // next banner peeking in at the right edge.
              child: PageView.builder(
                controller: _page,
                scrollDirection: Axis.horizontal,
                padEnds: false,
                itemCount: items.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (_, i) {
                  final b = items[i];
                  return Padding(
                    padding: EdgeInsets.only(left: i == 0 ? Space.page : 6, right: i == items.length - 1 ? Space.page : 6),
                    child: Semantics(
                      label: b.title ?? 'Promotion',
                      button: b.link != null,
                      child: PressScale(
                        onTap: b.link == null ? null : () => _open(b),
                        child: Container(
                          decoration: BoxDecoration(borderRadius: BorderRadius.circular(Radii.lg), boxShadow: Shadows.card),
                          clipBehavior: Clip.antiAlias,
                          child: NetImage(url: b.image, radius: 0, width: double.infinity, height: double.infinity, fallbackIcon: LucideIcons.image),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          if (items.length > 1) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < items.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    height: 6,
                    width: i == _index ? 22 : 6,
                    decoration: BoxDecoration(color: i == _index ? AppColors.blueDeep : AppColors.slate300, borderRadius: BorderRadius.circular(3)),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// ── Partners ────────────────────────────────────────────────────────────────

/// Home: up to four partner cards in a 2×2 grid, then a full-width "View all".
class PartnersGrid extends StatelessWidget {
  const PartnersGrid({super.key, required this.shops, required this.onViewAll, this.total});
  final List<Shop> shops;
  final VoidCallback onViewAll;
  final int? total;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.page),
      child: LayoutBuilder(
        builder: (context, c) {
          final w = (c.maxWidth - Space.md) / 2;
          return Column(
            children: [
              Wrap(
                spacing: Space.md,
                runSpacing: Space.md,
                children: [
                  for (var i = 0; i < shops.length; i++)
                    SizedBox(
                      height: 226,
                      child: PartnerCard(shop: shops[i], index: i, width: w),
                    ),
                ],
              ),
              const SizedBox(height: Space.md),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () {
                    Haptics.select();
                    onViewAll();
                  },
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.blueDeep,
                    side: const BorderSide(color: AppColors.hairline),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.md)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Text('View all partners', style: TextStyle(fontWeight: FontWeight.w700)),
                      SizedBox(width: 6),
                      Icon(LucideIcons.arrowRight, size: 16),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Horizontal strip of registered YanoClub shops: cover (or industry artwork),
/// logo, name, category and the shop's headline benefit.
class PartnersRow extends StatelessWidget {
  const PartnersRow({super.key, required this.shops});
  final List<Shop> shops;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 232,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: Space.page),
        itemCount: shops.length,
        separatorBuilder: (_, __) => const SizedBox(width: Space.md),
        itemBuilder: (_, i) => PartnerCard(shop: shops[i], index: i),
      ),
    );
  }
}

class PartnerCard extends StatelessWidget {
  const PartnerCard({super.key, required this.shop, this.index = 0, this.width = 196});
  final Shop shop;
  final int index;
  final double width;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final th = IndustryTheme.of(shop.category);
    final rule = shop.headlineRule;
    final dist = Fmt.distance(shop.distanceKm);
    return FadeSlideIn(
      index: index,
      child: SizedBox(
        width: width,
        child: PressScale(
          onTap: () {
            Haptics.select();
            context.push('/shops/${shop.id}');
          },
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(Radii.lg),
              border: Border.all(color: AppColors.hairline),
              boxShadow: Shadows.card,
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Cover: the shop's photo, or its industry tint with a faded glyph.
                SizedBox(
                  height: 92,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (shop.cover != null && shop.cover!.isNotEmpty)
                        NetImage(url: shop.cover, radius: 0, fallbackIcon: th.icon)
                      else
                        Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [th.accentSoft, Color.lerp(th.accentSoft, Colors.white, 0.45)!]),
                          ),
                          child: Stack(
                            children: [Positioned(right: -10, bottom: -14, child: Icon(th.icon, size: 84, color: th.accent.withValues(alpha: 0.12)))],
                          ),
                        ),
                      if (dist != null)
                        Positioned(
                          right: 8,
                          top: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(8)),
                            child: Text(
                              dist,
                              style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: AppColors.slate700),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Logo overlaps the cover edge.
                        Transform.translate(
                          offset: const Offset(0, -20),
                          child: Container(
                            padding: const EdgeInsets.all(2.5),
                            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                            child: Avatar(url: shop.logo, name: shop.name, size: 40, radius: 20),
                          ),
                        ),
                        Transform.translate(
                          offset: const Offset(0, -14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(shop.name, style: t.titleSmall?.copyWith(fontSize: 14.5, letterSpacing: -0.2), maxLines: 1, overflow: TextOverflow.ellipsis),
                              const SizedBox(height: 2),
                              Text(
                                shop.categoryLabel ?? th.label,
                                style: t.bodySmall?.copyWith(color: AppColors.slate500, fontSize: 11.5),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 8),
                              // Long benefit text ("5% back in points on every bill") scales
                              // down instead of overflowing the fixed card width.
                              SizedBox(
                                width: double.infinity,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: rule != null
                                      ? Pill(rule.describe(shop.currency), icon: LucideIcons.coins, color: AppColors.successSoft, textColor: AppColors.success, small: true)
                                      : shop.stampCards > 0
                                      ? Pill(Fmt.plural(shop.stampCards, 'stamp card'), icon: LucideIcons.stamp, color: const Color(0xFFF3E8FF), textColor: AppColors.purple, small: true)
                                      : shop.offers > 0
                                      ? Pill(Fmt.plural(shop.offers, 'offer'), icon: LucideIcons.badgePercent, color: AppColors.warningSoft, textColor: AppColors.warning, small: true)
                                      : const Pill('YanoClub partner', icon: LucideIcons.badgeCheck, color: AppColors.infoSoft, textColor: AppColors.blueDeep, small: true),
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
          ),
        ),
      ),
    );
  }
}

/// Skeleton for the partners strip while it loads.
class PartnersSkeleton extends StatelessWidget {
  const PartnersSkeleton({super.key});
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 232,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: Space.page),
        itemCount: 3,
        separatorBuilder: (_, __) => const SizedBox(width: Space.md),
        itemBuilder: (_, __) => Container(
          width: 196,
          decoration: BoxDecoration(color: AppColors.slate100, borderRadius: BorderRadius.circular(Radii.lg)),
        ),
      ),
    );
  }
}
