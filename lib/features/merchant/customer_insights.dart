import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../shared/repositories/merchant_repository.dart';

/// Merchant customer page: sales, points, rewards and profile facts for one
/// customer at this shop, from /mobile/merchant/customers/{id}/summary.
class CustomerInsights extends StatelessWidget {
  const CustomerInsights({super.key, required this.summary});
  final CustomerSummary summary;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    final cur = s.currency;
    final p = s.points;
    final c = s.customer;
    final last = s.lastVisit;
    final last30 = toInt(s.sales['last_30_count']);
    final perMonth = toDouble(s.sales['visits_per_month']);
    final t = Theme.of(context).textTheme;

    final rewards = <_Fact>[
      _Fact(LucideIcons.banknote, AppColors.success, 'Cashback', _openUsed(s.cashback, valueKey: 'open_value', cur: cur)),
      _Fact(LucideIcons.ticket, AppColors.voucherRed, 'Vouchers', _openUsed(s.vouchers)),
      _Fact(LucideIcons.stamp, AppColors.purple, 'Stamp cards', '${toInt(s.stampCards['active'])} active · ${toInt(s.stampCards['completed'])} completed'),
      if (toInt(s.coupons['total']) > 0) _Fact(LucideIcons.ticketPercent, AppColors.pink, 'Coupons', _openUsed(s.coupons)),
      if (toInt(s.giftCards['total']) > 0) _Fact(LucideIcons.gift, AppColors.purple, 'Gift cards', _openUsed(s.giftCards)),
      if (toInt(s.catalog['total']) > 0) _Fact(LucideIcons.packageCheck, AppColors.blueDeep, 'Catalogue rewards', '${toInt(s.catalog['total'])} claimed'),
      if (s.wallet > 0) _Fact(LucideIcons.wallet, AppColors.success, 'Wallet', Fmt.money(s.wallet, currency: cur)),
      if (s.referrals > 0) _Fact(LucideIcons.users, AppColors.blueDeep, 'Friends referred', '${s.referrals}'),
      if (s.reviews > 0) _Fact(LucideIcons.star, AppColors.amber, 'Google reviews', '${s.reviews}'),
    ];

    final phone = toStr(c['phone']);
    final email = toStr(c['email']) ?? '';
    final about = <_Fact>[
      if (s.joinedAt != null) _Fact(LucideIcons.userPlus, AppColors.blueDeep, 'Member since', Fmt.date(s.joinedAt)),
      if (s.firstVisit != null) _Fact(LucideIcons.flag, AppColors.slate600, 'First purchase', Fmt.date(s.firstVisit)),
      if (phone != null && phone.isNotEmpty) _Fact(LucideIcons.phone, AppColors.slate600, 'Phone', '${toStr(c['country_code']) ?? ''} $phone'.trim()),
      if (email.isNotEmpty) _Fact(LucideIcons.mail, AppColors.slate600, 'Email', email),
      if (toStr(c['birthday']) != null) _Fact(LucideIcons.cake, AppColors.pink, 'Birthday', Fmt.date(Fmt.parseDate(c['birthday']))),
      if (toStr(c['anniversary']) != null) _Fact(LucideIcons.heart, AppColors.voucherRed, 'Anniversary', Fmt.date(Fmt.parseDate(c['anniversary']))),
      if (toStr(c['referred_by']) != null) _Fact(LucideIcons.handshake, AppColors.blueDeep, 'Referred by', toStr(c['referred_by'])!),
    ];

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionHeader(title: 'Customer overview', padding: EdgeInsets.only(top: Space.xl, bottom: Space.sm)),
      // What this customer still owes: sales recorded as "payment pending".
      if (s.pendingPayments.any)
        Container(
          margin: const EdgeInsets.only(bottom: Space.sm),
          padding: const EdgeInsets.all(Space.md),
          decoration: BoxDecoration(color: AppColors.warningSoft, borderRadius: BorderRadius.circular(Radii.md), border: Border.all(color: AppColors.warning.withValues(alpha: 0.35))),
          child: Row(children: [
            const Icon(LucideIcons.clock, size: 18, color: AppColors.warning),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Text(
                '${Fmt.money(s.pendingPayments.amount, currency: cur)} to collect · ${Fmt.plural(s.pendingPayments.count, 'sale')} with payment pending',
                style: const TextStyle(color: AppColors.slate800, fontWeight: FontWeight.w700, fontSize: 13),
              ),
            ),
          ]),
        ),
      Row(children: [
        Expanded(child: _Stat(icon: LucideIcons.receipt, color: AppColors.blueDeep, label: 'Total sales', value: '${s.salesCount}', note: last30 > 0 ? '$last30 in last 30 days' : 'All time')),
        const SizedBox(width: Space.sm),
        Expanded(child: _Stat(icon: LucideIcons.indianRupee, color: AppColors.success, label: 'Total spent', value: Fmt.money(s.salesTotal, currency: cur), note: 'All time')),
      ]),
      const SizedBox(height: Space.sm),
      Row(children: [
        Expanded(child: _Stat(icon: LucideIcons.calculator, color: AppColors.purple, label: 'Average bill', value: Fmt.money(s.averageBill, currency: cur), note: s.biggestBill > 0 ? 'Biggest ${Fmt.money(s.biggestBill, currency: cur)}' : '—')),
        const SizedBox(width: Space.sm),
        Expanded(child: _Stat(icon: LucideIcons.calendarClock, color: AppColors.warning, label: 'Last visit', value: last == null ? '—' : Fmt.relative(last), note: perMonth != null ? '${perMonth % 1 == 0 ? perMonth.toInt() : perMonth} visits / month' : '—')),
      ]),
      const SizedBox(height: Space.md),
      SurfaceCard(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const IconBox(LucideIcons.coins, size: 34, color: AppColors.blueDeep),
            const SizedBox(width: Space.md),
            Expanded(child: Text('Reward points', style: t.titleSmall)),
          ]),
          const SizedBox(height: Space.md),
          Row(children: [
            Expanded(child: _Mini(label: 'Earned', value: Fmt.points(p['total_earned']), color: AppColors.success)),
            Expanded(child: _Mini(label: 'Redeemed', value: Fmt.points(p['redeemed']), color: AppColors.voucherRed)),
            Expanded(child: _Mini(label: 'Expired', value: Fmt.points(p['expired']), color: AppColors.slate500)),
          ]),
          if (toInt(p['from_referrals']) > 0 || toInt(p['from_reviews']) > 0) ...[
            const SizedBox(height: Space.sm),
            Text(
              [
                '${Fmt.points(p['from_purchases'])} from purchases',
                if (toInt(p['from_referrals']) > 0) '${Fmt.points(p['from_referrals'])} from referrals',
                if (toInt(p['from_reviews']) > 0) '${Fmt.points(p['from_reviews'])} from reviews',
              ].join(' · '),
              style: t.bodySmall?.copyWith(color: AppColors.slate500),
            ),
          ],
        ]),
      ),
      const SizedBox(height: Space.md),
      _FactList(title: 'Rewards', facts: rewards),
      if (about.isNotEmpty) ...[
        const SizedBox(height: Space.md),
        _FactList(title: 'About', facts: about),
      ],
    ]);
  }

  static String _openUsed(Map<String, dynamic> m, {String? valueKey, String cur = '₹'}) {
    final total = toInt(m['total']);
    if (total == 0) return 'None yet';
    final open = toInt(m['open']);
    final used = toInt(m['used']);
    final v = valueKey == null ? 0.0 : (toDouble(m[valueKey]) ?? 0);
    final value = v > 0 ? ' (${Fmt.money(v, currency: cur)})' : '';
    return '$open available$value · $used used';
  }
}

class _Fact {
  const _Fact(this.icon, this.color, this.label, this.value);
  final IconData icon;
  final Color color;
  final String label;
  final String value;
}

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.color, required this.label, required this.value, required this.note});
  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final String note;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SurfaceCard(
      padding: const EdgeInsets.all(Space.md),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Expanded(child: Text(label, style: t.bodySmall?.copyWith(color: AppColors.slate500), maxLines: 1, overflow: TextOverflow.ellipsis)),
        ]),
        const SizedBox(height: 4),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800), maxLines: 1)),
        Text(note, style: t.bodySmall?.copyWith(color: AppColors.slate400, fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis),
      ]),
    );
  }
}

class _Mini extends StatelessWidget {
  const _Mini({required this.label, required this.value, required this.color});
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: color))),
      Text(label, style: t.bodySmall?.copyWith(color: AppColors.slate500)),
    ]);
  }
}

class _FactList extends StatelessWidget {
  const _FactList({required this.title, required this.facts});
  final String title;
  final List<_Fact> facts;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SurfaceCard(
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.sm),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: t.titleSmall),
        const SizedBox(height: Space.xs),
        for (final f in facts)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(children: [
              IconBox(f.icon, size: 30, color: f.color),
              const SizedBox(width: Space.md),
              Text(f.label, style: t.bodyMedium?.copyWith(color: AppColors.slate600)),
              const SizedBox(width: Space.sm),
              Expanded(child: Text(f.value, textAlign: TextAlign.right, style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w700), maxLines: 2, overflow: TextOverflow.ellipsis)),
            ]),
          ),
      ]),
    );
  }
}
