import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../shared/models/shop.dart';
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

/// Horizontal shop card used in lists.
class ShopCard extends StatelessWidget {
  const ShopCard({super.key, required this.shop, this.compact = false});
  final Shop shop;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final dist = Fmt.distance(shop.distanceKm);
    final rule = shop.headlineRule;
    return SurfaceCard(
      padding: const EdgeInsets.all(Space.md),
      onTap: () => context.push('/shops/${shop.id}'),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NetImage(url: shop.logo, width: compact ? 60 : 76, height: compact ? 60 : 76, radius: Radii.md, fallbackText: shop.name),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(shop.name, style: t.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    if (dist != null) ...[
                      const SizedBox(width: 6),
                      Pill(dist, icon: LucideIcons.navigation, color: AppColors.infoSoft, textColor: AppColors.blueDeep, small: true),
                    ],
                  ],
                ),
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
                const SizedBox(height: Space.sm),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (rule != null) Pill(rule.describe(shop.currency), icon: LucideIcons.coins, color: AppColors.successSoft, textColor: AppColors.success, small: true),
                    if (shop.stampCards > 0) Pill(Fmt.plural(shop.stampCards, 'stamp card'), icon: LucideIcons.stamp, color: const Color(0xFFF3E8FF), textColor: AppColors.purple, small: true),
                    if (shop.offers > 0) Pill(Fmt.plural(shop.offers, 'offer'), icon: LucideIcons.badgePercent, color: AppColors.warningSoft, textColor: AppColors.warning, small: true),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Large photo offer card.
class OfferCard extends StatelessWidget {
  const OfferCard({super.key, required this.offer, this.width});
  final Offer offer;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SizedBox(
      width: width,
      child: SurfaceCard(
        padding: EdgeInsets.zero,
        onTap: () => context.push('/offers/${offer.id}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                NetImage(url: offer.image, height: 150, width: double.infinity, radius: 0, fallbackIcon: LucideIcons.badgePercent),
                Positioned(
                  left: 0, right: 0, bottom: 0,
                  child: Container(
                    height: 70,
                    decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.black.withValues(alpha: 0.45)])),
                  ),
                ),
                Positioned(
                  left: 12, bottom: 10, right: 12,
                  child: Row(children: [
                    Avatar(url: offer.businessLogo, name: offer.businessName, size: 26, radius: 8),
                    const SizedBox(width: 8),
                    Expanded(child: Text(offer.businessName ?? '', style: t.labelMedium?.copyWith(color: Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis)),
                  ]),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, Space.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(offer.title, style: t.titleMedium?.copyWith(fontSize: 15), maxLines: 2, overflow: TextOverflow.ellipsis),
                  if (offer.description != null && offer.description!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(offer.description!, style: t.bodySmall?.copyWith(color: AppColors.slate500), maxLines: 2, overflow: TextOverflow.ellipsis),
                  ],
                ],
              ),
            ),
          ],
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
            Icon(loc.hasPoint ? LucideIcons.mapPinned : LucideIcons.mapPin, size: 18, color: light ? Colors.white : AppColors.blueDeep),
            const SizedBox(width: 6),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Shops near', style: t.labelSmall?.copyWith(color: sub, fontSize: 10.5)),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Flexible(child: Text(loc.displayLabel, style: t.titleSmall?.copyWith(color: fg, fontSize: 14.5), maxLines: 1, overflow: TextOverflow.ellipsis)),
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
          border: true,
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
                    LocationStatus.granted => 'Using your current location',
                    LocationStatus.deniedForever => 'Permission was turned off for YanoClub',
                    LocationStatus.serviceOff => 'Location services are switched off',
                    LocationStatus.asking => 'Finding you…',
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
        decoration: BoxDecoration(gradient: AppColors.brandGradientSoft, borderRadius: BorderRadius.circular(Radii.lg), border: Border.all(color: AppColors.blue.withValues(alpha: 0.15))),
        child: Row(children: [
          const IconBox(LucideIcons.navigation, color: AppColors.blueDeep, background: Colors.white),
          const SizedBox(width: Space.md),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('See shops closest to you', style: t.titleSmall),
            Text('Turn on location to sort by distance.', style: t.bodySmall?.copyWith(color: AppColors.slate600)),
          ])),
          const SizedBox(width: Space.sm),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 38), padding: const EdgeInsets.symmetric(horizontal: 14)),
            onPressed: () => ref.read(locationProvider.notifier).request(),
            child: const Text('Turn on'),
          ),
        ]),
      ),
    );
  }
}

class SearchField extends StatelessWidget {
  const SearchField({super.key, this.controller, this.hint = 'Search shops, cafes, salons…', this.onChanged, this.onTap, this.readOnly = false, this.autofocus = false, this.onClear});
  final TextEditingController? controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onTap;
  final bool readOnly;
  final bool autofocus;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(Radii.md), boxShadow: Shadows.card),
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
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        ),
      ),
    );
  }
}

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
            border: Border.all(color: active ? AppColors.slate900 : AppColors.slate200),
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
