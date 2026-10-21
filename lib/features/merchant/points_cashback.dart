import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/states.dart';
import '../auth/session_controller.dart';
import 'merchant_providers.dart';

// ── Reward points ───────────────────────────────────────────────────────────

/// Point value + earning rules, using the same owner endpoints as the web dashboard.
class PointsPanel extends ConsumerWidget {
  const PointsPanel({super.key, required this.canManage});
  final bool canManage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref.watch(sessionProvider).value?.merchant;
    final currency = m?.currency ?? '₹';
    final rules = ref.watch(merchantRewardRulesProvider);
    final settings = ref.watch(merchantSettingsProvider);
    final t = Theme.of(context).textTheme;

    return RefreshIndicator(
      color: AppColors.blue,
      onRefresh: () async {
        ref.invalidate(merchantRewardRulesProvider);
        ref.invalidate(merchantSettingsProvider);
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, 120),
        children: [
          settings.when(
            loading: () => const SkeletonCard(height: 90),
            error: (e, _) => InlineError(error: e, onRetry: () => ref.invalidate(merchantSettingsProvider)),
            data: (s) {
              final reward = mapOf(s['reward']);
              final pv = toInt(reward['point_value'], 1);
              final vpp = toDouble(reward['value_per_point']) ?? 0;
              return Container(
                padding: const EdgeInsets.all(Space.lg),
                decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(Radii.xl)),
                child: Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('POINT VALUE', style: t.labelSmall?.copyWith(color: Colors.white70, letterSpacing: 1.2, fontSize: 10)),
                    const SizedBox(height: 4),
                    Text('$pv point${pv == 1 ? '' : 's'} = ${Fmt.money(vpp * pv, currency: currency, compactDecimals: false)}', style: t.titleLarge?.copyWith(color: Colors.white)),
                    Text('What customers get back when they redeem', style: t.bodySmall?.copyWith(color: Colors.white70)),
                  ])),
                  if (canManage)
                    FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.blueDeep, minimumSize: const Size(0, 38), padding: const EdgeInsets.symmetric(horizontal: 14)),
                      onPressed: () => _editPointValue(context, ref, pv, vpp, currency),
                      child: const Text('Edit'),
                    ),
                ]),
              );
            },
          ),
          const SectionHeader(title: 'Earning rules', subtitle: 'How points are given on a bill', padding: EdgeInsets.only(top: Space.xl, bottom: Space.md)),
          rules.when(
            loading: () => const SkeletonList(count: 2, height: 72, padding: EdgeInsets.zero),
            error: (e, _) => InlineError(error: e, onRetry: () => ref.invalidate(merchantRewardRulesProvider)),
            data: (list) => list.isEmpty
                ? EmptyState(icon: LucideIcons.coins, title: 'No earning rule yet', message: canManage ? 'Add one, e.g. "10% back in points on every bill".' : 'The owner has not set up points yet.', compact: true)
                : Column(children: [
                    for (var i = 0; i < list.length; i++) Padding(padding: const EdgeInsets.only(bottom: Space.sm), child: FadeSlideIn(index: i, child: _RuleRow(r: list[i], currency: currency, canManage: canManage))),
                  ]),
          ),
        ],
      ),
    );
  }

  Future<void> _editPointValue(BuildContext context, WidgetRef ref, int pv, double vpp, String currency) async {
    final points = TextEditingController(text: '$pv');
    final value = TextEditingController(text: (vpp * pv) % 1 == 0 ? (vpp * pv).toInt().toString() : (vpp * pv).toString());
    final ok = await showAppSheet<bool>(
      context,
      child: StatefulBuilder(builder: (ctx, setS) {
        final p = int.tryParse(points.text) ?? 0;
        final v = double.tryParse(value.text) ?? 0;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.only(top: Space.sm, bottom: Space.xs), child: Text('Point value', style: Theme.of(ctx).textTheme.headlineSmall)),
          const Text('How much a customer gets when they redeem. Example: 100 points = ₹10.', style: TextStyle(color: AppColors.slate500)),
          const SizedBox(height: Space.lg),
          Row(children: [
            Expanded(child: TextField(controller: points, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly], decoration: const InputDecoration(labelText: 'Points'), onChanged: (_) => setS(() {}))),
            const Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: Text('=', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
            Expanded(child: TextField(controller: value, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: 'Worth ($currency)'), onChanged: (_) => setS(() {}))),
          ]),
          if (p > 0 && v > 0) Padding(padding: const EdgeInsets.only(top: Space.sm), child: Text('1 point = ${Fmt.money(v / p, currency: currency, compactDecimals: false)}', style: const TextStyle(color: AppColors.success, fontWeight: FontWeight.w700))),
          const SizedBox(height: Space.xl),
          GradientButton(label: 'Save', onPressed: p > 0 && v > 0 ? () => Navigator.pop(ctx, true) : null),
        ]);
      }),
    );
    if (ok != true) return;
    final p = int.parse(points.text);
    final v = double.parse(value.text);
    try {
      await ref.read(merchantRepositoryProvider)!.updateRewardSettings(pointValue: p, valuePerPoint: v);
      ref.invalidate(merchantSettingsProvider);
      await ref.read(sessionProvider.notifier).refresh();
      if (context.mounted) showToast(context, 'Point value updated');
    } on ApiException catch (e) {
      if (context.mounted) showToast(context, e.message, error: true);
    }
  }
}

class _RuleRow extends ConsumerWidget {
  const _RuleRow({required this.r, required this.currency, required this.canManage});
  final Map<String, dynamic> r;
  final String currency;
  final bool canManage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final active = toBool(r['active']);
    final pct = r['reward_type'] == 'percentage';
    final value = toDouble(r['reward_value']) ?? 0;
    final min = toDouble(r['min_purchase_amount']) ?? 0;
    final name = toStr(r['name']) ?? '';
    final isBonus = name == 'Register Bonus';
    final headline = isBonus ? '${Fmt.points(value)} welcome points' : (pct ? '${value % 1 == 0 ? value.toInt() : value}% back in points' : '${Fmt.points(value)} points');
    final sub = isBonus ? 'When a customer joins' : (min > 0 ? 'On bills over ${Fmt.money(min, currency: currency)}' : 'On every bill') + (r['points_validity'] != null ? ' · expire in ${r['points_validity']} days' : '');
    return SurfaceCard(
      padding: const EdgeInsets.all(12),
      child: Row(children: [
        IconBox(isBonus ? LucideIcons.partyPopper : LucideIcons.coins, color: isBonus ? AppColors.purple : AppColors.success),
        const SizedBox(width: Space.md),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(headline, style: t.titleSmall), Text(sub, style: t.bodySmall?.copyWith(color: AppColors.slate500))])),
        if (canManage) ...[
          Switch(
            value: active,
            onChanged: (_) async {
              try {
                await ref.read(merchantRepositoryProvider)!.toggleRewardRule(toInt(r['id']));
                ref.invalidate(merchantRewardRulesProvider);
              } on ApiException catch (e) {
                if (context.mounted) showToast(context, e.message, error: true);
              }
            },
          ),
          IconButton(
            icon: const Icon(LucideIcons.trash2, size: 18, color: AppColors.slate400),
            onPressed: () async {
              final ok = await showDialog<bool>(context: context, builder: (d) => AlertDialog(title: const Text('Delete this rule?'), content: const Text('Points already given stay with customers.'), actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')), FilledButton(style: FilledButton.styleFrom(backgroundColor: AppColors.danger), onPressed: () => Navigator.pop(d, true), child: const Text('Delete'))]));
              if (ok != true) return;
              try {
                await ref.read(merchantRepositoryProvider)!.deleteRewardRule(toInt(r['id']));
                ref.invalidate(merchantRewardRulesProvider);
              } on ApiException catch (e) {
                if (context.mounted) showToast(context, e.message, error: true);
              }
            },
          ),
        ] else
          Pill(active ? 'Active' : 'Off', color: active ? AppColors.successSoft : AppColors.slate100, textColor: active ? AppColors.success : AppColors.slate500, small: true),
      ]),
    );
  }
}

/// Create an earning rule. Rule names are the ones PurchaseService understands.
Future<void> showAddRuleSheet(BuildContext context, WidgetRef ref) async {
  final currency = ref.read(sessionProvider).value?.merchant?.currency ?? '₹';
  var kind = 'Any Amount'; // Any Amount | Above This Amount | Register Bonus
  var rewardType = 'percentage';
  final value = TextEditingController();
  final min = TextEditingController();
  final validity = TextEditingController();
  final ok = await showAppSheet<bool>(
    context,
    child: StatefulBuilder(builder: (ctx, setS) {
      final v = double.tryParse(value.text) ?? 0;
      final valid = v > 0 && (kind != 'Above This Amount' || (double.tryParse(min.text) ?? 0) > 0);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.only(top: Space.sm, bottom: Space.md), child: Text('New earning rule', style: Theme.of(ctx).textTheme.headlineSmall)),
        Wrap(spacing: 8, children: [
          for (final k in const [('Any Amount', 'Every bill'), ('Above This Amount', 'Bills over an amount'), ('Register Bonus', 'Welcome bonus')])
            ChoiceChip(label: Text(k.$2), selected: kind == k.$1, onSelected: (_) => setS(() { kind = k.$1; if (kind == 'Register Bonus') rewardType = 'fixed'; })),
        ]),
        const SizedBox(height: Space.md),
        if (kind != 'Register Bonus')
          SegmentedButton<String>(
            segments: const [ButtonSegment(value: 'percentage', label: Text('% of bill')), ButtonSegment(value: 'fixed', label: Text('Fixed points'))],
            selected: {rewardType},
            onSelectionChanged: (s) => setS(() => rewardType = s.first),
          ),
        const SizedBox(height: Space.md),
        TextField(controller: value, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: rewardType == 'percentage' ? 'Percent of bill as points' : 'Points'), onChanged: (_) => setS(() {})),
        if (kind == 'Above This Amount') ...[
          const SizedBox(height: Space.md),
          TextField(controller: min, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'Minimum bill ($currency)'), onChanged: (_) => setS(() {})),
        ],
        const SizedBox(height: Space.md),
        TextField(controller: validity, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly], decoration: const InputDecoration(labelText: 'Points expire after (days, optional)')),
        const SizedBox(height: Space.xl),
        GradientButton(label: 'Create rule', onPressed: valid ? () => Navigator.pop(ctx, true) : null),
      ]);
    }),
  );
  if (ok != true) return;
  try {
    await ref.read(merchantRepositoryProvider)!.createRewardRule(
      name: kind,
      rewardType: kind == 'Register Bonus' ? 'fixed' : rewardType,
      rewardValue: double.parse(value.text),
      minPurchase: kind == 'Above This Amount' ? double.parse(min.text) : 0,
      pointsValidity: int.tryParse(validity.text),
    );
    ref.invalidate(merchantRewardRulesProvider);
    if (context.mounted) showToast(context, 'Earning rule created');
  } on ApiException catch (e) {
    if (context.mounted) showToast(context, e.message, error: true);
  }
}

// ── Cashback templates ──────────────────────────────────────────────────────

class CashbackPanel extends ConsumerWidget {
  const CashbackPanel({super.key, required this.canManage});
  final bool canManage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currency = ref.watch(sessionProvider).value?.merchant?.currency ?? '₹';
    final list = ref.watch(merchantCashbackTemplatesProvider);
    final t = Theme.of(context).textTheme;
    return RefreshIndicator(
      color: AppColors.blue,
      onRefresh: () => ref.refresh(merchantCashbackTemplatesProvider.future).then((_) {}).catchError((_) {}),
      child: list.when(
        loading: () => const SkeletonList(count: 3, height: 76),
        error: (e, _) => ListView(children: [ErrorState(error: e, onRetry: () => ref.invalidate(merchantCashbackTemplatesProvider))]),
        data: (items) => items.isEmpty
            ? ListView(children: [EmptyState(icon: LucideIcons.banknote, title: 'No cashback yet', message: canManage ? 'Create a cashback, then hand it out with any sale or from a customer\'s page.' : 'The owner has not created cashback yet.')])
            : ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, 120),
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(height: Space.sm),
                itemBuilder: (_, i) {
                  final c = items[i];
                  final minP = toDouble(c['minimum_purchase_amount']);
                  final wait = toInt(c['waiting_days']);
                  return FadeSlideIn(
                    index: i,
                    child: SurfaceCard(
                      padding: const EdgeInsets.all(12),
                      child: Row(children: [
                        const IconBox(LucideIcons.banknote, color: AppColors.success),
                        const SizedBox(width: Space.md),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${Fmt.money(toDouble(c['value']), currency: currency)} · ${c['name']}', style: t.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                          Text([
                            'Valid ${c['validity']} days',
                            if (minP != null && minP > 0) 'min bill ${Fmt.money(minP, currency: currency)}',
                            if (wait > 0) 'usable after $wait days',
                          ].join(' · '), style: t.bodySmall?.copyWith(color: AppColors.slate500)),
                        ])),
                        if (canManage)
                          IconButton(
                            icon: const Icon(LucideIcons.trash2, size: 18, color: AppColors.slate400),
                            onPressed: () async {
                              final ok = await showDialog<bool>(context: context, builder: (d) => AlertDialog(title: const Text('Delete this cashback?'), content: const Text('Cashback already given to customers stays with them.'), actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')), FilledButton(style: FilledButton.styleFrom(backgroundColor: AppColors.danger), onPressed: () => Navigator.pop(d, true), child: const Text('Delete'))]));
                              if (ok != true) return;
                              try {
                                await ref.read(merchantRepositoryProvider)!.deleteCashback(toInt(c['id']));
                                ref.invalidate(merchantCashbackTemplatesProvider);
                                ref.invalidate(merchantRewardsMenuProvider);
                              } on ApiException catch (e) {
                                if (context.mounted) showToast(context, e.message, error: true);
                              }
                            },
                          ),
                      ]),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

Future<void> showAddCashbackSheet(BuildContext context, WidgetRef ref) async {
  final currency = ref.read(sessionProvider).value?.merchant?.currency ?? '₹';
  final name = TextEditingController();
  final value = TextEditingController();
  final validity = TextEditingController(text: '30');
  final min = TextEditingController();
  final wait = TextEditingController();
  final ok = await showAppSheet<bool>(
    context,
    child: StatefulBuilder(builder: (ctx, setS) {
      final valid = name.text.trim().isNotEmpty && (double.tryParse(value.text) ?? 0) > 0 && (int.tryParse(validity.text) ?? 0) > 0;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.only(top: Space.sm, bottom: Space.md), child: Text('New cashback', style: Theme.of(ctx).textTheme.headlineSmall)),
        TextField(controller: name, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Name', hintText: 'e.g. Welcome back'), onChanged: (_) => setS(() {})),
        const SizedBox(height: Space.md),
        Row(children: [
          Expanded(child: TextField(controller: value, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: 'Amount ($currency)'), onChanged: (_) => setS(() {}))),
          const SizedBox(width: Space.sm),
          Expanded(child: TextField(controller: validity, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly], decoration: const InputDecoration(labelText: 'Valid for (days)'), onChanged: (_) => setS(() {}))),
        ]),
        const SizedBox(height: Space.md),
        Row(children: [
          Expanded(child: TextField(controller: min, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'Min bill ($currency)', helperText: 'Optional'))),
          const SizedBox(width: Space.sm),
          Expanded(child: TextField(controller: wait, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly], decoration: const InputDecoration(labelText: 'Usable after (days)', helperText: 'Optional'))),
        ]),
        const SizedBox(height: Space.xl),
        GradientButton(label: 'Create cashback', onPressed: valid ? () => Navigator.pop(ctx, true) : null),
      ]);
    }),
  );
  if (ok != true) return;
  try {
    await ref.read(merchantRepositoryProvider)!.createCashback(
      name: name.text.trim(),
      value: double.parse(value.text),
      validityDays: int.parse(validity.text),
      minimumPurchase: double.tryParse(min.text),
      waitingDays: int.tryParse(wait.text),
    );
    ref.invalidate(merchantCashbackTemplatesProvider);
    ref.invalidate(merchantRewardsMenuProvider);
    if (context.mounted) showToast(context, 'Cashback created');
  } on ApiException catch (e) {
    if (context.mounted) showToast(context, e.message, error: true);
  }
}
