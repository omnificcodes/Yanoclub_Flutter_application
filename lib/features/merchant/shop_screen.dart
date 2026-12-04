import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/states.dart';
import '../auth/session_controller.dart';
import 'industry.dart';
import 'merchant_providers.dart';
import 'order_alerts.dart';
import 'tax_sheet.dart';
import '../../shared/repositories/merchant_repository.dart';

class MerchantShopScreen extends ConsumerWidget {
  const MerchantShopScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
    final m = session?.merchant;
    final dash = ref.watch(merchantDashboardProvider);
    final settings = ref.watch(merchantSettingsProvider);
    final t = Theme.of(context).textTheme;
    if (m == null) return const SizedBox.shrink();
    final industry = IndustryTheme.of(m.category);
    final newOrders = ref.watch(orderPulseProvider.select((s) => s.pending));

    return Scaffold(
      appBar: AppBar(title: const Text('Shop')),
      body: RefreshIndicator(
        color: AppColors.blue,
        onRefresh: () async {
          ref.invalidate(merchantDashboardProvider);
          ref.invalidate(merchantSettingsProvider);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, 120),
          children: [
            SurfaceCard(
              child: Row(children: [
                Avatar(url: m.logo, name: m.businessName, size: 60, radius: 18),
                const SizedBox(width: Space.md),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(m.businessName, style: t.titleMedium),
                  Text('${session!.name} · ${m.isOwner ? 'Owner' : 'Staff'}', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
                  const SizedBox(height: 6),
                  Pill('1 point = ${Fmt.money(m.valuePerPoint, currency: m.currency, compactDecimals: false)}', icon: LucideIcons.coins, color: AppColors.successSoft, textColor: AppColors.success, small: true),
                ])),
              ]),
            ),
            const SizedBox(height: Space.md),
            // Orders and Rewards: opened from here rather than from the bottom bar.
            Row(children: [
              Expanded(
                child: _ShopShortcut(
                  key: const ValueKey('shop-orders'),
                  icon: LucideIcons.shoppingBag,
                  color: AppColors.blueDeep,
                  title: 'Orders',
                  subtitle: newOrders > 0 ? '$newOrders new' : 'Online orders & bookings',
                  badge: newOrders,
                  onTap: () => context.go('/merchant/orders'),
                ),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: _ShopShortcut(
                  key: const ValueKey('shop-rewards'),
                  icon: LucideIcons.gift,
                  color: AppColors.purple,
                  title: 'Rewards',
                  subtitle: 'Stamp cards, vouchers, cashback',
                  onTap: () => context.go('/merchant/rewards'),
                ),
              ),
            ]),
            const SizedBox(height: Space.md),
            dash.when(
              loading: () => const SkeletonCard(height: 100),
              error: (e, _) => InlineError(error: e, onRetry: () => ref.invalidate(merchantDashboardProvider)),
              data: (d) => Row(children: [
                Expanded(child: StatTile(label: 'Customers', value: '${toInt(d['total_customers'])}', icon: LucideIcons.users)),
                const SizedBox(width: Space.sm),
                Expanded(child: StatTile(label: 'Revenue', value: Fmt.money(toDouble(d['total_revenue']), currency: m.currency), icon: LucideIcons.trendingUp, color: AppColors.success)),
                const SizedBox(width: Space.sm),
                Expanded(child: StatTile(label: 'Points out', value: Fmt.points(d['points_assigned']), icon: LucideIcons.coins, color: AppColors.purple)),
              ]),
            ),
            if (m.isOwner) ...[
              const SectionHeader(title: 'Settings', padding: EdgeInsets.only(top: Space.xxl, bottom: Space.md)),
              settings.when(
                loading: () => const SkeletonCard(height: 70),
                error: (e, _) => InlineError(error: e, onRetry: () => ref.invalidate(merchantSettingsProvider)),
                data: (s) {
                  final isPublic = toBool(mapOf(s['business'])['is_public'] ?? s['is_public'] ?? true);
                  return SurfaceCard(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Material(type: MaterialType.transparency, child: Column(children: [
                      ListTile(
                        leading: const Icon(LucideIcons.userPen, size: 20, color: AppColors.blue),
                        title: const Text('Profile settings', style: TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: const Text('Logo, cover, contact, location, hours, gallery, links', style: TextStyle(color: AppColors.slate500, fontSize: 12)),
                        trailing: const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.slate400),
                        onTap: () => context.push('/merchant/settings/profile'),
                      ),
                      ListTile(
                        leading: const Icon(LucideIcons.settings, size: 20, color: AppColors.blue),
                        title: const Text('System settings', style: TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: const Text('Currency, point value, redeem rules, tax, notifications', style: TextStyle(color: AppColors.slate500, fontSize: 12)),
                        trailing: const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.slate400),
                        onTap: () => context.push('/merchant/settings/system'),
                      ),
                      SwitchListTile(
                        value: isPublic,
                        title: const Text('Listed in the customer app', style: TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: const Text('Shoppers nearby can discover your shop', style: TextStyle(color: AppColors.slate500, fontSize: 12)),
                        onChanged: (v) async {
                          try {
                            await ref.read(merchantRepositoryProvider)!.setPublicListing(v);
                            ref.invalidate(merchantSettingsProvider);
                            if (context.mounted) showToast(context, v ? 'Your shop is now visible to customers.' : 'Your shop is hidden from discovery.');
                          } on ApiException catch (e) {
                            if (context.mounted) showToast(context, e.message, error: true);
                          }
                        },
                      ),
                      ListTile(
                        leading: const Icon(LucideIcons.percent, size: 20),
                        title: const Text('Tax on bills', style: TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(
                          _taxSummary(s),
                          style: const TextStyle(color: AppColors.slate500, fontSize: 12),
                        ),
                        trailing: const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.slate400),
                        onTap: () => _editTax(context, ref, s),
                      ),
                      ListTile(
                        leading: Icon(industry.icon, size: 20, color: industry.accent),
                        title: const Text('Industry', style: TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(m.category == null ? 'Not set · tap to personalise your POS' : industry.label, style: const TextStyle(color: AppColors.slate500, fontSize: 12)),
                        trailing: const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.slate400),
                        onTap: () => _pickIndustry(context, ref, industry),
                      ),
                      ListTile(
                        leading: const Icon(LucideIcons.package, size: 20),
                        title: Text(industry.itemsLabel, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: const Text('What you sell at the counter and the rewards customers can redeem', style: TextStyle(color: AppColors.slate500, fontSize: 12)),
                        trailing: const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.slate400),
                        onTap: () => context.push('/merchant/products'),
                      ),
                      ListTile(
                        leading: const Icon(LucideIcons.coins, size: 20),
                        title: const Text('Message credits', style: TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: const Text('Your SMS, email and WhatsApp balance, and buying more', style: TextStyle(color: AppColors.slate500, fontSize: 12)),
                        trailing: const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.slate400),
                        onTap: () => context.push('/merchant/credits'),
                      ),
                      ListTile(
                        leading: const Icon(LucideIcons.history, size: 20),
                        title: const Text('Activity log', style: TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: const Text('Every sale, edit, setting change and sign-in: who, when, from where', style: TextStyle(color: AppColors.slate500, fontSize: 12)),
                        trailing: const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.slate400),
                        onTap: () => context.push('/merchant/activity'),
                      ),
                      ListTile(
                        leading: const Icon(LucideIcons.store, size: 20),
                        title: const Text('Preview my shop page', style: TextStyle(fontWeight: FontWeight.w600)),
                        trailing: const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.slate400),
                        onTap: () => context.push('/shops/${m.businessId}'),
                      ),
                      ListTile(
                        leading: const Icon(LucideIcons.externalLink, size: 20),
                        title: const Text('Full dashboard on the web', style: TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: const Text('Campaigns, WhatsApp broadcasts, reports', style: TextStyle(color: AppColors.slate500, fontSize: 12)),
                        trailing: const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.slate400),
                        onTap: () => launchUrl(Uri.parse('${AppConfig.webBaseUrl}/owner/dashboard'), mode: LaunchMode.externalApplication),
                      ),
                    ])),
                  );
                },
              ),
            ],
            const SectionHeader(title: 'Account', padding: EdgeInsets.only(top: Space.xxl, bottom: Space.md)),
            SurfaceCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              // Its own Material, so the rows' tap effect is painted on the card.
              child: Material(type: MaterialType.transparency, child: Column(children: [
                ListTile(leading: const Icon(LucideIcons.compass, size: 20), title: const Text('Browse as a customer', style: TextStyle(fontWeight: FontWeight.w600)), trailing: const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.slate400), onTap: () => context.go('/')),
                ListTile(leading: const Icon(LucideIcons.circleHelp, size: 20), title: const Text('Help & support', style: TextStyle(fontWeight: FontWeight.w600)), trailing: const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.slate400), onTap: () => launchUrl(Uri.parse(AppConfig.supportUrl), mode: LaunchMode.externalApplication)),
                ListTile(
                  leading: const Icon(LucideIcons.logOut, size: 20, color: AppColors.danger),
                  title: const Text('Sign out', style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.danger)),
                  onTap: () async {
                    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: const Text('Sign out of the POS?'), actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sign out'))]));
                    if (ok != true) return;
                    await ref.read(sessionProvider.notifier).signOut();
                    if (context.mounted) context.go('/');
                  },
                ),
              ])),
            ),
          ],
        ),
      ),
    );
  }
  Future<void> _editTax(BuildContext context, WidgetRef ref, Map<String, dynamic> settings) {
    return showTaxSheet(
      context,
      ref,
      current: toDouble(settings['tax']),
      currentLines: listOfMaps(settings['tax_lines']).map(TaxLine.fromJson).toList(),
    );
  }
}

String _taxSummary(Map<String, dynamic> s) {
  final total = toDouble(s['tax']) ?? 0;
  if (total <= 0) return 'Off · bills are recorded as entered';
  final lines = listOfMaps(s['tax_lines']).map(TaxLine.fromJson).toList();
  if (lines.length > 1) return '${lines.map((l) => '${l.name} ${l.percentLabel}').join(' + ')} on itemised bills';
  return '${total % 1 == 0 ? total.toInt() : total}% added on itemised bills at the counter';
}

Future<void> _pickIndustry(BuildContext context, WidgetRef ref, IndustryTheme current) async {
  final picked = await showAppSheet<IndustryTheme>(
    context,
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.only(top: Space.sm, bottom: Space.xs), child: Text('Your industry', style: Theme.of(context).textTheme.headlineSmall)),
      const Text('Sets the stamp icon, quick-start campaigns and wording across the POS.', style: TextStyle(color: AppColors.slate500)),
      const SizedBox(height: Space.md),
      GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 10, crossAxisSpacing: 10, mainAxisExtent: 96),
        itemCount: IndustryTheme.all.length,
        itemBuilder: (_, i) {
          final th = IndustryTheme.all[i];
          final selected = th.slug == current.slug;
          return InkWell(
            borderRadius: BorderRadius.circular(Radii.lg),
            onTap: () => closeAppSheet(context, th),
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: selected ? th.accentSoft : Colors.white, borderRadius: BorderRadius.circular(Radii.lg), border: Border.all(color: selected ? th.accent : AppColors.hairline, width: selected ? 1.6 : 1)),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(th.icon, color: th.accent, size: 22),
                const SizedBox(height: 8),
                Text(th.label, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: selected ? th.accent : AppColors.slate700, height: 1.15)),
              ]),
            ),
          );
        },
      ),
      const SizedBox(height: Space.md),
    ]),
  );
  if (picked == null || picked.slug == current.slug) return;
  try {
    await ref.read(merchantRepositoryProvider)!.setIndustry(picked.slug);
    await ref.read(sessionProvider.notifier).refresh();
    if (context.mounted) showToast(context, 'Your POS is now set up for ${picked.label.toLowerCase()}.');
  } on ApiException catch (e) {
    if (context.mounted) showToast(context, e.message, error: true);
  }
}
/// A large tile on the Shop tab that opens a section (Orders, Rewards).
class _ShopShortcut extends StatelessWidget {
  const _ShopShortcut({super.key, required this.icon, required this.color, required this.title, required this.subtitle, required this.onTap, this.badge = 0});
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  /// A count on the icon (new orders); nothing when zero.
  final int badge;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: '$title, $subtitle',
      excludeSemantics: true,
      child: SurfaceCard(
        onTap: onTap,
        padding: const EdgeInsets.all(Space.md),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Stack(clipBehavior: Clip.none, children: [
              IconBox(icon, color: color, size: 40, radius: 12),
              if (badge > 0)
                Positioned(
                  right: -6,
                  top: -6,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 19, minHeight: 19),
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: AppColors.voucherRed, borderRadius: BorderRadius.circular(999), border: Border.all(color: Colors.white, width: 1.5)),
                    child: Text(badge > 99 ? '99+' : '$badge', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800, height: 1.1)),
                  ),
                ),
            ]),
            const Spacer(),
            const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.slate400),
          ]),
          const SizedBox(height: Space.md),
          Text(title, style: t.titleSmall?.copyWith(fontSize: 15)),
          const SizedBox(height: 2),
          Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.bodySmall?.copyWith(color: badge > 0 ? AppColors.voucherRed : AppColors.slate500, fontWeight: badge > 0 ? FontWeight.w700 : FontWeight.w500, height: 1.25)),
        ]),
      ),
    );
  }
}
