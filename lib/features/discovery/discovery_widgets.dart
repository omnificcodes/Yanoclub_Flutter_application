import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/motion.dart';
import '../../shared/models/shop.dart';
import '../merchant/industry.dart';
import 'location_controller.dart';

IconData categoryIcon(String? slug) => switch (slug) {
      'restaurant_cafe' => LucideIcons.utensils,
      'bakery' => LucideIcons.cake,
      'retail_shopping' => LucideIcons.shoppingBag,
      'grocery_supermarket' => LucideIcons.store,
      'salon_spa' => LucideIcons.scissors,
      'fitness_gym' => LucideIcons.dumbbell,
      'healthcare_clinic' => LucideIcons.heartPulse,
      'fashion_apparel' => LucideIcons.shirt,
      'electronics' => LucideIcons.cpu,
      'automotive' => LucideIcons.carFront,
      'car_wash' => LucideIcons.droplets,
      'education' => LucideIcons.graduationCap,
      'real_estate' => LucideIcons.building2,
      'hotel_hospitality' => LucideIcons.bed,
      _ => LucideIcons.store,
    };

/// Category colours come from the one industry palette shared with the merchant app.
Color categoryTint(String? slug) => IndustryTheme.of(slug).accentSoft;

Color categoryInk(String? slug) => IndustryTheme.of(slug).accent;

/// Editorial shop card: generous logo, clear hierarchy, one hairline.
class ShopCard extends StatelessWidget {
  const ShopCard({super.key, required this.shop, this.compact = false, this.index = 0});
  final Shop shop;
  final bool compact;
  final int index;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final dist = Fmt.distance(shop.distanceKm);
    final rule = shop.headlineRule;
    final size = compact ? 64.0 : 84.0;
    return FadeSlideIn(
      index: index,
      child: SurfaceCard(
        padding: const EdgeInsets.all(14),
        radius: Radii.xl,
        onTap: () => context.push(shop.isDirectory ? '/directory/${shop.id}' : '/shops/${shop.id}'),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                shop.logo != null
                    ? NetImage(url: shop.logo, width: size, height: size, radius: 20, fallbackText: shop.name)
                    : Container(
                        width: size,
                        height: size,
                        decoration: BoxDecoration(color: categoryTint(shop.category), borderRadius: BorderRadius.circular(20)),
                        child: Icon(categoryIcon(shop.category), color: categoryInk(shop.category), size: size * 0.4),
                      ),
                if (dist != null)
                  Positioned(
                    left: 6,
                    bottom: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(color: AppColors.slate900.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(8)),
                      child: Text(dist, style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800)),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(shop.name, style: t.titleMedium?.copyWith(fontSize: 16.5, letterSpacing: -0.3), maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 3),
                  Text(
                    [if (shop.categoryLabel != null) shop.categoryLabel!, if (shop.address != null && shop.address!.isNotEmpty) shop.address!].join(' · '),
                    style: t.bodySmall?.copyWith(color: AppColors.slate500),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (!compact && shop.subtitle != null && shop.subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(shop.subtitle!, style: t.bodySmall?.copyWith(color: AppColors.slate600), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (rule != null) Pill(rule.describe(shop.currency), icon: LucideIcons.coins, color: AppColors.successSoft, textColor: AppColors.success, small: true),
                      if (shop.stampCards > 0) Pill(Fmt.plural(shop.stampCards, 'stamp card'), icon: LucideIcons.stamp, color: const Color(0xFFF3E8FF), textColor: AppColors.purple, small: true),
                      if (shop.offers > 0) Pill(Fmt.plural(shop.offers, 'offer'), icon: LucideIcons.badgePercent, color: AppColors.warningSoft, textColor: AppColors.warning, small: true),
                      // Directory listings carry no badge; the detail page explains the source.
                      if (!shop.isDirectory && rule == null && shop.stampCards == 0 && shop.offers == 0)
                        const Pill('On YanoClub', icon: LucideIcons.badgeCheck, small: true),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            const Padding(padding: EdgeInsets.only(top: 4), child: Icon(LucideIcons.chevronRight, size: 18, color: AppColors.slate300)),
          ],
        ),
      ),
    );
  }
}

/// Artwork for an offer with no photo: the shop's industry tint, a large faded
/// industry glyph and the shop logo, so a bakery's offer never looks like a
/// generic banner. Real photos always win when the shop uploaded one.
class OfferArtwork extends StatelessWidget {
  const OfferArtwork({super.key, required this.offer, this.height, this.radius = 0});
  final Offer offer;
  final double? height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    if (offer.image != null) return NetImage(url: offer.image, height: height, width: double.infinity, radius: radius, fallbackIcon: LucideIcons.badgePercent);
    final th = IndustryTheme.byLabel(offer.businessCategoryLabel);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Container(
        height: height,
        width: double.infinity,
        decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [th.accentSoft, Color.lerp(th.accentSoft, Colors.white, 0.5)!])),
        child: Stack(children: [
          Positioned(right: -18, bottom: -22, child: Icon(th.icon, size: 150, color: th.accent.withValues(alpha: 0.10))),
          Positioned(left: 18, top: 18, child: Icon(th.stampIcon, size: 22, color: th.accent.withValues(alpha: 0.55))),
          Center(child: Avatar(url: offer.businessLogo, name: offer.businessName, size: 64, radius: 20)),
        ]),
      ),
    );
  }
}

/// Immersive photo card with a gradient scrim and the shop badge inside the image.
class OfferCard extends StatelessWidget {
  const OfferCard({super.key, required this.offer, this.width, this.height = 190, this.index = 0});
  final Offer offer;
  final double? width;
  final double height;
  final int index;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return FadeSlideIn(
      index: index,
      child: SizedBox(
        width: width,
        child: PressScale(
          onTap: () {
            Haptics.select();
            context.push('/offers/${offer.id}');
          },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Radii.xl),
            child: Stack(
              children: [
                OfferArtwork(offer: offer, height: height),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: const [0.35, 1], colors: [Colors.transparent, Colors.black.withValues(alpha: 0.72)]),
                    ),
                  ),
                ),
                Positioned(
                  top: 12,
                  left: 12,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(999)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Avatar(url: offer.businessLogo, name: offer.businessName, size: 22, radius: 11),
                      const SizedBox(width: 6),
                      Text(offer.businessName ?? '', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.slate900)),
                    ]),
                  ),
                ),
                Positioned(
                  left: 14,
                  right: 14,
                  bottom: 14,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(offer.title, style: t.titleMedium?.copyWith(color: Colors.white, fontSize: 17, height: 1.2, letterSpacing: -0.3), maxLines: 2, overflow: TextOverflow.ellipsis),
                      if (offer.description != null && offer.description!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(offer.description!, style: t.bodySmall?.copyWith(color: Colors.white70), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ],
                    ],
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

/// "Deliver to"-style area selector adapted for shops.
class LocationBar extends ConsumerWidget {
  const LocationBar({super.key, this.light = false});
  final bool light;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loc = ref.watch(locationProvider);
    final t = Theme.of(context).textTheme;
    final fg = light ? Colors.white : AppColors.slate900;
    final sub = light ? Colors.white70 : AppColors.slate500;
    return InkWell(
      onTap: () => showLocationSheet(context, ref),
      borderRadius: BorderRadius.circular(Radii.md),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(color: light ? Colors.white.withValues(alpha: 0.18) : AppColors.infoSoft, borderRadius: BorderRadius.circular(11)),
              child: Icon(loc.hasPoint ? LucideIcons.mapPinned : LucideIcons.mapPin, size: 17, color: light ? Colors.white : AppColors.blueDeep),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('SHOPS NEAR', style: t.labelSmall?.copyWith(color: sub, fontSize: 9.5, letterSpacing: 1.2)),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Flexible(child: Text(loc.displayLabel, style: t.titleSmall?.copyWith(color: fg, fontSize: 15), maxLines: 1, overflow: TextOverflow.ellipsis)),
                    Icon(LucideIcons.chevronDown, size: 16, color: fg),
                  ]),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showLocationSheet(BuildContext context, WidgetRef ref) {
  return showAppSheet(context, child: const _LocationSheet());
}

class _LocationSheet extends ConsumerStatefulWidget {
  const _LocationSheet();
  @override
  ConsumerState<_LocationSheet> createState() => _LocationSheetState();
}

class _LocationSheetState extends ConsumerState<_LocationSheet> {
  String _filter = '';

  @override
  Widget build(BuildContext context) {
    final loc = ref.watch(locationProvider);
    final t = Theme.of(context).textTheme;
    final areas = ManualArea.presets.where((a) => a.name.toLowerCase().contains(_filter.toLowerCase())).toList();
    final blocked = loc.status == LocationStatus.deniedForever || loc.status == LocationStatus.serviceOff;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(padding: const EdgeInsets.only(top: Space.sm, bottom: Space.xs), child: Text('Where are you?', style: t.headlineSmall)),
        Text('We only use your location while the app is open, to sort shops by distance. Nothing is stored on our servers.', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
        const SizedBox(height: Space.lg),
        SurfaceCard(
          shadow: false,
          padding: const EdgeInsets.all(Space.md),
          onTap: () async {
            if (blocked) {
              await ref.read(locationProvider.notifier).openSettings();
              return;
            }
            final ok = await ref.read(locationProvider.notifier).request();
            if (ok && context.mounted) Navigator.pop(context);
          },
          child: Row(children: [
            IconBox(loc.status == LocationStatus.asking ? LucideIcons.loader : LucideIcons.locateFixed, color: AppColors.blueDeep),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(blocked ? 'Enable location in Settings' : 'Use my current location', style: t.titleSmall),
                Text(
                  switch (loc.status) {
                    LocationStatus.granted => loc.label == null ? 'Using your current location' : 'Near ${loc.label}',
                    LocationStatus.deniedForever => 'Permission was turned off for YanoClub',
                    LocationStatus.serviceOff => 'Location services are switched off',
                    LocationStatus.asking => 'Finding you…',
                    LocationStatus.unavailable => 'Could not find you. Tap to try again, or pick an area below.',
                    LocationStatus.denied => 'Location permission was declined. Tap to ask again.',
                    _ => 'Nearest shops first',
                  },
                  style: t.bodySmall?.copyWith(color: AppColors.slate500),
                ),
              ]),
            ),
            if (loc.status == LocationStatus.granted) const Icon(LucideIcons.circleCheck, color: AppColors.success, size: 20),
          ]),
        ),
        const SizedBox(height: Space.lg),
        Text('Or pick an area', style: t.labelLarge?.copyWith(color: AppColors.slate600)),
        const SizedBox(height: Space.sm),
        TextField(
          decoration: const InputDecoration(hintText: 'Search city', prefixIcon: Icon(LucideIcons.search, size: 18), isDense: true),
          onChanged: (v) => setState(() => _filter = v),
        ),
        const SizedBox(height: Space.sm),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 300),
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final a in areas)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(LucideIcons.mapPin, size: 18),
                  title: Text(a.name),
                  trailing: loc.isManual && loc.label == a.name ? const Icon(LucideIcons.check, color: AppColors.blueDeep, size: 18) : null,
                  onTap: () async {
                    await ref.read(locationProvider.notifier).useManual(a);
                    if (context.mounted) Navigator.pop(context);
                  },
                ),
              if (areas.isEmpty) const Padding(padding: EdgeInsets.all(Space.md), child: Text('No matching area. Try the current-location option above.', style: TextStyle(color: AppColors.slate500))),
            ],
          ),
        ),
      ],
    );
  }
}

/// Contextual, one-time nudge shown on Home until the user decides.
class LocationNudge extends ConsumerWidget {
  const LocationNudge({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loc = ref.watch(locationProvider);
    if (loc.hasPoint || loc.askedBefore || loc.status == LocationStatus.asking) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.page, Space.lg, Space.page, 0),
      child: Container(
        padding: const EdgeInsets.all(Space.lg),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(Radii.xl), border: Border.all(color: AppColors.hairline), boxShadow: Shadows.card),
        child: Row(children: [
          const IconBox(LucideIcons.navigation, color: AppColors.blueDeep),
          const SizedBox(width: Space.md),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('See shops closest to you', style: t.titleSmall),
            Text('Turn on location to sort by distance.', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
          ])),
          const SizedBox(width: Space.sm),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.slate900, minimumSize: const Size(0, 38), padding: const EdgeInsets.symmetric(horizontal: 14)),
            onPressed: () => ref.read(locationProvider.notifier).request(),
            child: const Text('Turn on'),
          ),
        ]),
      ),
    );
  }
}

class SearchField extends StatelessWidget {
  const SearchField({super.key, this.controller, this.hint = 'Search shops, cafes, salons…', this.onChanged, this.onTap, this.readOnly = false, this.autofocus = false, this.onClear, this.elevated = false});
  final TextEditingController? controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onTap;
  final bool readOnly;
  final bool autofocus;
  final VoidCallback? onClear;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: elevated ? Colors.white : AppColors.hairline),
        boxShadow: elevated ? Shadows.floating : null,
      ),
      child: TextField(
        controller: controller,
        readOnly: readOnly,
        autofocus: autofocus,
        onTap: onTap,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: hint,
          prefixIcon: const Icon(LucideIcons.search, size: 19, color: AppColors.slate500),
          suffixIcon: (controller?.text.isNotEmpty ?? false) ? IconButton(icon: const Icon(LucideIcons.x, size: 18), onPressed: onClear) : null,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(Radii.md), borderSide: BorderSide.none),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(Radii.md), borderSide: BorderSide.none),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(Radii.md), borderSide: const BorderSide(color: AppColors.blue, width: 1.4)),
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
        ),
      ),
    );
  }
}

/// Category chips for filter rows (Explore).
class CategoryChips extends StatelessWidget {
  const CategoryChips({super.key, required this.categories, required this.selected, required this.onSelected, this.showAll = true});
  final List<ShopCategory> categories;
  final String? selected;
  final ValueChanged<String?> onSelected;
  final bool showAll;

  @override
  Widget build(BuildContext context) {
    final items = categories.where((c) => c.shops > 0).toList();
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: Space.page),
        children: [
          if (showAll) _chip(context, label: 'All', icon: LucideIcons.layoutGrid, active: selected == null, onTap: () => onSelected(null)),
          for (final c in items) _chip(context, label: c.label, icon: categoryIcon(c.slug), active: selected == c.slug, onTap: () => onSelected(selected == c.slug ? null : c.slug)),
        ],
      ),
    );
  }

  Widget _chip(BuildContext context, {required String label, required IconData icon, required bool active, required VoidCallback onTap}) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.pill),
        onTap: () {
          Haptics.select();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: active ? AppColors.slate900 : Colors.white,
            borderRadius: BorderRadius.circular(Radii.pill),
            border: Border.all(color: active ? AppColors.slate900 : AppColors.hairline),
          ),
          child: Row(children: [
            Icon(icon, size: 15, color: active ? Colors.white : AppColors.slate600),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: active ? Colors.white : AppColors.slate700)),
          ]),
        ),
      ),
    );
  }
}

/// Home: square tinted tiles, Swiggy-style category strip.
class CategoryTiles extends StatelessWidget {
  const CategoryTiles({super.key, required this.categories, required this.onSelected, this.showAll = false});
  final List<ShopCategory> categories;
  final ValueChanged<String> onSelected;

  /// Home lists every category (horizontal scroll); elsewhere only ones with shops.
  final bool showAll;

  @override
  Widget build(BuildContext context) {
    final items = showAll ? categories : categories.where((c) => c.shops > 0).toList();
    return SizedBox(
      height: 96,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: Space.page),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (_, i) {
          final c = items[i];
          return FadeSlideIn(
            index: i,
            child: PressScale(
              onTap: () {
                Haptics.select();
                onSelected(c.slug);
              },
              child: SizedBox(
                width: 76,
                child: Column(children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(color: categoryTint(c.slug), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white, width: 2), boxShadow: Shadows.card),
                    child: Icon(categoryIcon(c.slug), color: categoryInk(c.slug), size: 26),
                  ),
                  const SizedBox(height: 7),
                  Text(c.label.split(' & ').first, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.slate700), maxLines: 1, overflow: TextOverflow.ellipsis),
                ]),
              ),
            ),
          );
        },
      ),
    );
  }
}
