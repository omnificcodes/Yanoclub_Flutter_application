import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/states.dart';
import 'discovery_providers.dart';
import 'discovery_widgets.dart';

/// A business from the OpenStreetMap directory: not on YanoClub yet, so no rewards —
/// just where it is, how to reach it, and a way for its owner to bring it onto YanoClub.
class DirectoryListingScreen extends ConsumerWidget {
  const DirectoryListingScreen({super.key, required this.id});
  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(directoryListingProvider(id));
    final t = Theme.of(context).textTheme;

    return data.when(
      loading: () => Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(appBar: AppBar(), body: ErrorState(error: e, onRetry: () => ref.invalidate(directoryListingProvider(id)))),
      data: (d) {
        // Claimed since the list was loaded: this is a real shop now
        if (d.redirectToShopId != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) context.pushReplacement('/shops/${d.redirectToShopId}');
          });
          return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
        }

        final s = d.listing;
        final dist = Fmt.distance(s.distanceKm);

        return Scaffold(
          appBar: AppBar(title: const Text('Business')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(Space.page, Space.md, Space.page, 120),
            children: [
              if (s.cover != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(Radii.lg),
                  child: AspectRatio(aspectRatio: 1200 / 630, child: NetImage(url: s.cover, width: double.infinity, height: double.infinity, radius: 0, fallbackText: s.name)),
                ),
                const SizedBox(height: Space.lg),
              ],
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(color: categoryTint(s.category), borderRadius: BorderRadius.circular(20)),
                    child: Icon(categoryIcon(s.category), color: categoryInk(s.category), size: 30),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.name, style: t.titleLarge?.copyWith(letterSpacing: -0.4)),
                        const SizedBox(height: 4),
                        Text(
                          [
                            if (s.categoryLabel != null) s.categoryLabel!,
                            // Fmt.distance returns "Right here" for very small distances — no "away" after that
                            if (dist != null) RegExp(r'^\d').hasMatch(dist) ? '$dist away' : dist,
                          ].join(' · '),
                          style: t.bodyMedium?.copyWith(color: AppColors.slate500),
                        ),
                        const SizedBox(height: 10),
                        const Pill('Not on YanoClub yet', icon: LucideIcons.mapPin, color: AppColors.slate100, textColor: AppColors.slate600, small: true),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.lg),
              SurfaceCard(
                padding: const EdgeInsets.all(16),
                radius: Radii.lg,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (s.address != null && s.address!.isNotEmpty) _InfoRow(icon: LucideIcons.mapPin, text: s.address!),
                    if (s.phone != null) _InfoRow(icon: LucideIcons.phone, text: s.phone!),
                    if (s.openingHours != null) _InfoRow(icon: LucideIcons.clock, text: s.openingHours!),
                    if (s.website != null) _InfoRow(icon: LucideIcons.globe, text: s.website!),
                    if ((s.address ?? '').isEmpty && s.phone == null && s.openingHours == null && s.website == null)
                      Text('Only the location is known for this business.', style: t.bodyMedium?.copyWith(color: AppColors.slate500)),
                  ],
                ),
              ),
              const SizedBox(height: Space.md),
              Row(
                children: [
                  if (s.hasLocation)
                    Expanded(
                      child: _ActionButton(
                        icon: LucideIcons.navigation,
                        label: 'Directions',
                        onTap: () => _launch(context, 'https://www.google.com/maps/dir/?api=1&destination=${s.latitude},${s.longitude}'),
                      ),
                    ),
                  if (s.phone != null) ...[
                    const SizedBox(width: Space.sm),
                    Expanded(child: _ActionButton(icon: LucideIcons.phone, label: 'Call', onTap: () => _launch(context, 'tel:${s.phone}'))),
                  ],
                  if (s.website != null) ...[
                    const SizedBox(width: Space.sm),
                    Expanded(child: _ActionButton(icon: LucideIcons.globe, label: 'Website', onTap: () => _launch(context, s.website!))),
                  ],
                ],
              ),
              const SizedBox(height: Space.xl),
              SurfaceCard(
                padding: const EdgeInsets.all(18),
                radius: Radii.lg,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('No rewards here yet', style: t.titleMedium),
                    const SizedBox(height: 6),
                    Text(
                      'This business is listed from OpenStreetMap and has not joined YanoClub. Once it does, you can earn points, cashback and stamps on every visit.',
                      style: t.bodyMedium?.copyWith(color: AppColors.slate600, height: 1.45),
                    ),
                    const SizedBox(height: 14),
                    Text('Own this business?', style: t.titleSmall),
                    const SizedBox(height: 8),
                    GradientButton(
                      label: 'Bring it onto YanoClub',
                      icon: LucideIcons.store,
                      height: 48,
                      onPressed: s.registerUrl == null ? null : () => _launch(context, s.registerUrl!),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Space.lg),
              Text('Map data © OpenStreetMap contributors (ODbL)', style: t.bodySmall?.copyWith(color: AppColors.slate500), textAlign: TextAlign.center),
            ],
          ),
        );
      },
    );
  }

  Future<void> _launch(BuildContext context, String url) async {
    final uri = Uri.tryParse(url.startsWith('http') || url.startsWith('tel:') ? url : 'https://$url');
    if (uri == null || !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (context.mounted) showToast(context, 'Could not open that link.', error: true);
    }
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: AppColors.slate500),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.4))),
        ],
      ),
    );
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
