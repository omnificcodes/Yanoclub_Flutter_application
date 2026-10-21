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
import 'merchant_providers.dart';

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
            const SizedBox(height: Space.lg),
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
                    child: Column(children: [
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
                          (toDouble(s['tax']) ?? 0) > 0 ? '${toDouble(s['tax'])! % 1 == 0 ? toDouble(s['tax'])!.toInt() : toDouble(s['tax'])}% added on itemised bills at the counter' : 'Off · bills are recorded as entered',
                          style: const TextStyle(color: AppColors.slate500, fontSize: 12),
                        ),
                        trailing: const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.slate400),
                        onTap: () => _editTax(context, ref, toDouble(s['tax'])),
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
                        subtitle: const Text('Earning rules, location, logo, campaigns, WhatsApp', style: TextStyle(color: AppColors.slate500, fontSize: 12)),
                        trailing: const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.slate400),
                        onTap: () => launchUrl(Uri.parse('${AppConfig.webBaseUrl}/owner/dashboard'), mode: LaunchMode.externalApplication),
                      ),
                    ]),
                  );
                },
              ),
            ],
            const SectionHeader(title: 'Account', padding: EdgeInsets.only(top: Space.xxl, bottom: Space.md)),
            SurfaceCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: [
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
              ]),
            ),
          ],
        ),
      ),
    );
  }
  Future<void> _editTax(BuildContext context, WidgetRef ref, double? current) async {
    final ctrl = TextEditingController(text: current == null || current == 0 ? '' : (current % 1 == 0 ? current.toInt().toString() : current.toString()));
    var enabled = (current ?? 0) > 0;
    final result = await showAppSheet<double?>(
      context,
      child: StatefulBuilder(builder: (ctx, setS) {
        final value = double.tryParse(ctrl.text);
        final valid = !enabled || (value != null && value > 0 && value <= 100);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.only(top: Space.sm, bottom: Space.xs), child: Text('Tax on bills', style: Theme.of(ctx).textTheme.headlineSmall)),
          const Text('When on, the counter adds this percentage to itemised bills and shows it as a separate line. Points are earned on the final amount, exactly like the web POS.', style: TextStyle(color: AppColors.slate500)),
          const SizedBox(height: Space.lg),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: enabled, title: const Text('Add tax at the counter', style: TextStyle(fontWeight: FontWeight.w600)), onChanged: (v) => setS(() => enabled = v)),
          if (enabled) ...[
            const SizedBox(height: Space.sm),
            TextField(controller: ctrl, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Tax rate (%)', hintText: 'e.g. 18', suffixText: '%'), onChanged: (_) => setS(() {})),
          ],
          const SizedBox(height: Space.xl),
          GradientButton(label: 'Save', onPressed: valid ? () => Navigator.pop(ctx, enabled ? value : 0.0) : null),
        ]);
      }),
    );
    if (result == null) return;
    try {
      await ref.read(merchantRepositoryProvider)!.setTax(result > 0 ? result : null);
      ref.invalidate(merchantSettingsProvider);
      ref.invalidate(merchantCatalogProvider);
      if (context.mounted) showToast(context, result > 0 ? 'Tax set to $result%' : 'Tax turned off');
    } on ApiException catch (e) {
      if (context.mounted) showToast(context, e.message, error: true);
    }
  }
}
