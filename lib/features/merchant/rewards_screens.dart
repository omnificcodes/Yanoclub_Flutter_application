import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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
import '../stamp_cards/stamp_card_widgets.dart';
import 'industry.dart';
import 'merchant_providers.dart';
import 'points_cashback.dart';

class MerchantRewardsScreen extends ConsumerStatefulWidget {
  const MerchantRewardsScreen({super.key});
  @override
  ConsumerState<MerchantRewardsScreen> createState() => _MerchantRewardsScreenState();
}

class _MerchantRewardsScreenState extends ConsumerState<MerchantRewardsScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final m = ref.watch(sessionProvider).value?.merchant;
    final canManage = m?.can('manage_rewards') ?? false;
    final industry = IndustryTheme.of(m?.category);
    final stamps = ref.watch(merchantStampTemplatesProvider);
    final vouchers = ref.watch(merchantVouchersProvider);
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        // Opened from the Shop tab: back returns there.
        leading: IconButton(tooltip: 'Back to Shop', icon: const Icon(LucideIcons.arrowLeft), onPressed: () => context.go('/merchant/shop')),
        title: const Text('Rewards'),
      ),
      floatingActionButton: canManage
          ? Padding(padding: const EdgeInsets.only(bottom: 84), child: FloatingActionButton.extended(
              backgroundColor: AppColors.slate900,
              foregroundColor: Colors.white,
              onPressed: () => switch (_tab) {
                0 => context.push('/merchant/rewards/new-stamp-card'),
                1 => _pickVoucherType(context),
                2 => showAddCashbackSheet(context, ref),
                _ => showAddRuleSheet(context, ref),
              },
              icon: const Icon(LucideIcons.plus),
              label: Text(const ['Stamp card', 'Voucher', 'Cashback', 'Earning rule'][_tab]),
            ))
          : null,
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.md),
          child: SizedBox(
            height: 40,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final s in const [(0, LucideIcons.stamp, 'Stamps'), (1, LucideIcons.ticket, 'Vouchers'), (2, LucideIcons.banknote, 'Cashback'), (3, LucideIcons.coins, 'Points')])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    avatar: Icon(s.$2, size: 15, color: _tab == s.$1 ? Colors.white : AppColors.slate600),
                    label: Text(s.$3),
                    selected: _tab == s.$1,
                    showCheckmark: false,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    labelPadding: const EdgeInsets.only(left: 2, right: 2),
                    selectedColor: AppColors.slate900,
                    labelStyle: TextStyle(color: _tab == s.$1 ? Colors.white : AppColors.slate700, fontWeight: FontWeight.w700, fontSize: 13),
                    side: BorderSide(color: _tab == s.$1 ? AppColors.slate900 : AppColors.slate200),
                    onSelected: (_) => setState(() => _tab = s.$1),
                  ),
                ),
            ]),
          ),
        ),
        if (!canManage)
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.md),
            child: Container(padding: const EdgeInsets.all(Space.md), decoration: BoxDecoration(color: AppColors.infoSoft, borderRadius: BorderRadius.circular(Radii.md)), child: Row(children: [const Icon(LucideIcons.info, size: 18, color: AppColors.blueDeep), const SizedBox(width: 8), Expanded(child: Text('Staff can stamp and redeem at the counter. The owner manages campaigns.', style: t.bodySmall?.copyWith(color: AppColors.slate700)))])),
          ),
        Expanded(
          child: _tab == 2
              ? CashbackPanel(canManage: canManage)
              : _tab == 3
              ? PointsPanel(canManage: canManage)
              : _tab == 0
              ? RefreshIndicator(
                  color: AppColors.blue,
                  onRefresh: () => ref.refresh(merchantStampTemplatesProvider.future).then((_) {}).catchError((_) {}),
                  child: stamps.when(
                    loading: () => const SkeletonList(count: 3, height: 160),
                    error: (e, _) => ListView(children: [ErrorState(error: e, onRetry: () => ref.invalidate(merchantStampTemplatesProvider))]),
                    data: (list) => list.isEmpty
                        ? ListView(children: [EmptyState(icon: industry.stampIcon, title: 'No stamp cards', message: canManage ? 'Create one: "${industry.presets.first.name}: ${industry.presets.first.reward}". Customers see it on your shop page.' : 'The owner has not created a stamp card yet.')])
                        : ListView.separated(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, 120),
                            itemCount: list.length,
                            separatorBuilder: (_, __) => const SizedBox(height: Space.md),
                            itemBuilder: (_, i) {
                              final c = list[i];
                              return StampCardTile(
                                name: toStr(c['name']) ?? '',
                                total: toInt(c['total_stamps']),
                                filled: 0,
                                preview: true,
                                stampIcon: industry.stampIcon,
                                finalReward: toStr(c['final_reward']),
                                milestones: listOfMaps(c['milestones']).map((m) => (count: toInt(m['count']), reward: toStr(m['reward_text'] ?? m['reward']) ?? '')).toList(),
                                trailing: canManage
                                    ? IconButton(
                                        icon: const Icon(LucideIcons.trash2, color: Colors.white, size: 18),
                                        onPressed: () async {
                                          final ok = await showDialog<bool>(context: context, builder: (d) => AlertDialog(title: const Text('Delete stamp card?'), content: const Text('Customers\' progress on this card will be removed.'), actions: [TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')), FilledButton(style: FilledButton.styleFrom(backgroundColor: AppColors.danger), onPressed: () => Navigator.pop(d, true), child: const Text('Delete'))]));
                                          if (ok != true) return;
                                          try {
                                            await ref.read(merchantRepositoryProvider)!.deleteStampCard(toInt(c['id']));
                                            ref.invalidate(merchantStampTemplatesProvider);
                                          } on ApiException catch (e) {
                                            if (context.mounted) showToast(context, e.message, error: true);
                                          }
                                        },
                                      )
                                    : null,
                              );
                            },
                          ),
                  ),
                )
              : RefreshIndicator(
                  color: AppColors.blue,
                  onRefresh: () => ref.refresh(merchantVouchersProvider.future).then((_) {}).catchError((_) {}),
                  child: vouchers.when(
                    loading: () => const SkeletonList(count: 4, height: 90),
                    error: (e, _) => ListView(children: [ErrorState(error: e, onRetry: () => ref.invalidate(merchantVouchersProvider))]),
                    data: (list) => list.isEmpty
                        ? ListView(children: [EmptyState(icon: LucideIcons.ticket, title: 'No vouchers yet', message: canManage ? 'Create a gift voucher or a scratch card, then assign it to customers.' : 'The owner has not created vouchers yet.')])
                        : ListView.separated(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, 120),
                            itemCount: list.length,
                            separatorBuilder: (_, __) => const SizedBox(height: Space.sm),
                            itemBuilder: (_, i) => _VoucherTemplateRow(v: list[i], currency: m?.currency ?? '₹', canManage: canManage),
                          ),
                  ),
                ),
        ),
      ]),
    );
  }

  Future<void> _pickVoucherType(BuildContext context) async {
    final type = await showAppSheet<String>(
      context,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.symmetric(vertical: Space.md), child: Text('What do you want to create?', style: Theme.of(context).textTheme.headlineSmall)),
        ListTile(leading: const IconBox(LucideIcons.ticket, color: AppColors.voucherRed), title: const Text('Gift voucher'), subtitle: const Text('A discount the customer can see right away'), onTap: () => closeAppSheet(context, 'normal')),
        ListTile(leading: const IconBox(LucideIcons.sparkles, color: AppColors.purple), title: const Text('Scratch card'), subtitle: const Text('Hidden until the customer scratches it'), onTap: () => closeAppSheet(context, 'scratch')),
      ]),
    );
    if (type != null && context.mounted) context.push('/merchant/rewards/new-voucher?type=$type');
  }
}

class _VoucherTemplateRow extends ConsumerWidget {
  const _VoucherTemplateRow({required this.v, required this.currency, required this.canManage});
  final Map<String, dynamic> v;
  final String currency;
  final bool canManage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final scratch = v['type'] == 'scratch';
    final active = toBool(v['active']);
    final value = v['reward_type'] == 'percent' ? '${toDouble(v['reward_value'])?.toStringAsFixed(0)}% off' : (v['reward_type'] == 'fixed' ? '${Fmt.money(toDouble(v['reward_value']), currency: currency)} off' : 'Special');
    return SurfaceCard(
      padding: const EdgeInsets.all(Space.md),
      child: Row(children: [
        IconBox(scratch ? LucideIcons.sparkles : LucideIcons.ticket, color: scratch ? AppColors.purple : AppColors.voucherRed),
        const SizedBox(width: Space.md),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(toStr(v['title']) ?? 'Voucher', style: t.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
          Text('$value · ${v['code']} · ${toInt(v['assignments_count'])} assigned${v['expiry_date'] != null ? ' · till ${Fmt.date(Fmt.parseDate(v['expiry_date']))}' : ''}', style: t.bodySmall?.copyWith(color: AppColors.slate500), maxLines: 1, overflow: TextOverflow.ellipsis),
        ])),
        if (canManage)
          Switch(
            value: active,
            onChanged: (_) async {
              try {
                await ref.read(merchantRepositoryProvider)!.toggleVoucher(toInt(v['id']));
                ref.invalidate(merchantVouchersProvider);
              } on ApiException catch (e) {
                if (context.mounted) showToast(context, e.message, error: true);
              }
            },
          )
        else
          Pill(active ? 'Active' : 'Off', color: active ? AppColors.successSoft : AppColors.slate100, textColor: active ? AppColors.success : AppColors.slate500, small: true),
      ]),
    );
  }
}

// ── Create stamp card ───────────────────────────────────────────────────────

class CreateStampCardScreen extends ConsumerStatefulWidget {
  const CreateStampCardScreen({super.key});
  @override
  ConsumerState<CreateStampCardScreen> createState() => _CreateStampCardScreenState();
}

class _CreateStampCardScreenState extends ConsumerState<CreateStampCardScreen> {
  final _name = TextEditingController();
  final _reward = TextEditingController();
  int _total = 8;
  final List<({TextEditingController count, TextEditingController reward})> _milestones = [];
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _reward.dispose();
    for (final m in _milestones) {
      m.count.dispose();
      m.reward.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() { _busy = true; _error = null; });
    try {
      final ms = _milestones.where((m) => m.count.text.isNotEmpty && m.reward.text.trim().isNotEmpty).map((m) => {'count': int.parse(m.count.text), 'reward': m.reward.text.trim()}).toList();
      await ref.read(merchantRepositoryProvider)!.createStampCard(name: _name.text.trim(), totalStamps: _total, finalReward: _reward.text.trim(), milestones: ms);
      ref.invalidate(merchantStampTemplatesProvider);
      Haptics.success();
      if (mounted) {
        showToast(context, 'Stamp card created');
        context.pop();
      }
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final ok = _name.text.trim().isNotEmpty && _reward.text.trim().isNotEmpty;
    final industry = IndustryTheme.of(ref.watch(sessionProvider).value?.merchant?.category);
    return Scaffold(
      appBar: AppBar(title: const Text('New stamp card')),
      body: ListView(
        padding: const EdgeInsets.all(Space.page),
        children: [
          if (_name.text.isEmpty && _reward.text.isEmpty) ...[
            Text('Quick start for ${industry.label.toLowerCase()}', style: t.labelLarge?.copyWith(color: AppColors.slate600)),
            const SizedBox(height: Space.sm),
            SizedBox(
              height: 92,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: industry.presets.length,
                separatorBuilder: (_, __) => const SizedBox(width: Space.sm),
                itemBuilder: (_, i) {
                  final p = industry.presets[i];
                  return PressScale(
                    onTap: () => setState(() { _name.text = p.name; _reward.text = p.reward; _total = p.total; }),
                    child: Container(
                      width: 170,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: industry.accentSoft, borderRadius: BorderRadius.circular(Radii.md), border: Border.all(color: industry.accent.withValues(alpha: 0.25))),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                        Row(children: [Icon(industry.stampIcon, size: 15, color: industry.accent), const SizedBox(width: 6), Expanded(child: Text(p.name, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: industry.accent), maxLines: 1, overflow: TextOverflow.ellipsis))]),
                        const SizedBox(height: 4),
                        Text('${p.total} stamps · ${p.reward}', style: t.bodySmall?.copyWith(color: AppColors.slate600), maxLines: 2, overflow: TextOverflow.ellipsis),
                      ]),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: Space.lg),
          ],
          StampCardTile(stampIcon: industry.stampIcon, name: _name.text.isEmpty ? 'Card name' : _name.text, total: _total, filled: 3, finalReward: _reward.text.isEmpty ? null : _reward.text, preview: true, milestones: _milestones.where((m) => m.count.text.isNotEmpty).map((m) => (count: int.tryParse(m.count.text) ?? 0, reward: m.reward.text)).toList()),
          const SizedBox(height: Space.xl),
          if (_error != null) Padding(padding: const EdgeInsets.only(bottom: Space.md), child: InlineError(error: ApiException(_error!))),
          TextField(controller: _name, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Campaign name', hintText: 'e.g. Coffee Club'), onChanged: (_) => setState(() {})),
          const SizedBox(height: Space.md),
          Text('Stamps to complete', style: t.labelLarge?.copyWith(color: AppColors.slate600)),
          Row(children: [
            Expanded(child: Slider(value: _total.toDouble(), min: 2, max: 20, divisions: 18, label: '$_total', onChanged: (v) => setState(() => _total = v.round()))),
            Container(width: 44, alignment: Alignment.center, child: Text('$_total', style: t.titleMedium)),
          ]),
          TextField(controller: _reward, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Final reward', hintText: 'e.g. Free large coffee'), onChanged: (_) => setState(() {})),
          const SizedBox(height: Space.xl),
          Row(children: [
            Expanded(child: Text('Milestone rewards (optional)', style: t.labelLarge?.copyWith(color: AppColors.slate600))),
            TextButton.icon(onPressed: () => setState(() => _milestones.add((count: TextEditingController(), reward: TextEditingController()))), icon: const Icon(LucideIcons.plus, size: 16), label: const Text('Add')),
          ]),
          for (var i = 0; i < _milestones.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.sm),
              child: Row(children: [
                SizedBox(width: 90, child: TextField(controller: _milestones[i].count, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly], decoration: const InputDecoration(hintText: 'At #', isDense: true), onChanged: (_) => setState(() {}))),
                const SizedBox(width: Space.sm),
                Expanded(child: TextField(controller: _milestones[i].reward, decoration: const InputDecoration(hintText: 'Reward', isDense: true), onChanged: (_) => setState(() {}))),
                IconButton(icon: const Icon(LucideIcons.x, size: 18), onPressed: () => setState(() => _milestones.removeAt(i))),
              ]),
            ),
          const SizedBox(height: Space.xl),
          GradientButton(label: 'Create stamp card', loading: _busy, onPressed: ok ? _save : null),
          const SizedBox(height: Space.md),
          Text('Advanced options (scan settings, editing) are in the web dashboard.', textAlign: TextAlign.center, style: t.bodySmall?.copyWith(color: AppColors.slate400)),
        ],
      ),
    );
  }
}

// ── Create voucher / scratch card ───────────────────────────────────────────

class CreateVoucherScreen extends ConsumerStatefulWidget {
  const CreateVoucherScreen({super.key, this.scratch = false});
  final bool scratch;
  @override
  ConsumerState<CreateVoucherScreen> createState() => _CreateVoucherScreenState();
}

class _CreateVoucherScreenState extends ConsumerState<CreateVoucherScreen> {
  final _title = TextEditingController();
  final _desc = TextEditingController();
  final _value = TextEditingController();
  final _min = TextEditingController();
  final _limit = TextEditingController();
  final _terms = TextEditingController();
  String _rewardType = 'percent';
  DateTime? _expiry;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_title, _desc, _value, _min, _limit, _terms]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() { _busy = true; _error = null; });
    try {
      await ref.read(merchantRepositoryProvider)!.createVoucher(
        type: widget.scratch ? 'scratch' : 'normal',
        title: _title.text.trim(),
        description: _desc.text.trim(),
        rewardType: _rewardType,
        rewardValue: _rewardType == 'plain' ? null : double.tryParse(_value.text),
        minPurchase: double.tryParse(_min.text),
        expiryDate: _expiry == null ? null : '${_expiry!.year}-${_expiry!.month.toString().padLeft(2, '0')}-${_expiry!.day.toString().padLeft(2, '0')}',
        usageLimit: int.tryParse(_limit.text),
        terms: _terms.text.split('\n').map((s) => s.trim()).where((s) => s.isNotEmpty).toList(),
      );
      ref.invalidate(merchantVouchersProvider);
      Haptics.success();
      if (mounted) {
        showToast(context, widget.scratch ? 'Scratch card created' : 'Voucher created');
        context.pop();
      }
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final currency = ref.watch(sessionProvider).value?.merchant?.currency ?? '₹';
    final ok = _rewardType == 'plain' ? _title.text.trim().isNotEmpty : (double.tryParse(_value.text) ?? 0) > 0;
    return Scaffold(
      appBar: AppBar(title: Text(widget.scratch ? 'New scratch card' : 'New voucher')),
      body: ListView(
        padding: const EdgeInsets.all(Space.page),
        children: [
          if (_error != null) Padding(padding: const EdgeInsets.only(bottom: Space.md), child: InlineError(error: ApiException(_error!))),
          _VoucherPreview(scratch: widget.scratch, title: _title.text, rewardType: _rewardType, value: _value.text, currency: currency, expiry: _expiry),
          const SizedBox(height: Space.xl),
          SegmentedButton<String>(
            segments: const [ButtonSegment(value: 'percent', label: Text('% off')), ButtonSegment(value: 'fixed', label: Text('Amount off')), ButtonSegment(value: 'plain', label: Text('Custom'))],
            selected: {_rewardType},
            onSelectionChanged: (s) => setState(() => _rewardType = s.first),
          ),
          const SizedBox(height: Space.md),
          if (_rewardType != 'plain')
            TextField(controller: _value, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: _rewardType == 'percent' ? 'Discount %' : 'Discount amount ($currency)'), onChanged: (_) => setState(() {})),
          const SizedBox(height: Space.md),
          TextField(controller: _title, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(labelText: _rewardType == 'plain' ? 'Offer (shown on the card)' : 'Title (optional)', hintText: 'e.g. Weekend treat'), onChanged: (_) => setState(() {})),
          const SizedBox(height: Space.md),
          TextField(controller: _desc, maxLines: 2, decoration: const InputDecoration(labelText: 'Description (optional)')),
          const SizedBox(height: Space.md),
          Row(children: [
            Expanded(child: TextField(controller: _min, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'Min bill ($currency)'))),
            const SizedBox(width: Space.sm),
            Expanded(child: TextField(controller: _limit, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Usage limit'))),
          ]),
          const SizedBox(height: Space.md),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(LucideIcons.calendar),
            title: Text(_expiry == null ? 'No expiry' : 'Expires ${Fmt.date(_expiry)}'),
            trailing: _expiry != null ? IconButton(icon: const Icon(LucideIcons.x, size: 18), onPressed: () => setState(() => _expiry = null)) : const Icon(LucideIcons.chevronRight, size: 18),
            onTap: () async {
              final d = await showDatePicker(context: context, firstDate: DateTime.now().add(const Duration(days: 1)), lastDate: DateTime.now().add(const Duration(days: 730)), initialDate: _expiry ?? DateTime.now().add(const Duration(days: 30)));
              if (d != null) setState(() => _expiry = d);
            },
          ),
          TextField(controller: _terms, maxLines: 3, decoration: const InputDecoration(labelText: 'Terms (one per line)')),
          const SizedBox(height: Space.xl),
          GradientButton(label: widget.scratch ? 'Create scratch card' : 'Create voucher', loading: _busy, onPressed: ok ? _save : null),
          const SizedBox(height: Space.md),
          Text('Assign it to customers from the web dashboard or through smart automations.', textAlign: TextAlign.center, style: t.bodySmall?.copyWith(color: AppColors.slate400)),
        ],
      ),
    );
  }
}

/// Live preview of the card the customer will receive.
class _VoucherPreview extends StatelessWidget {
  const _VoucherPreview({required this.scratch, required this.title, required this.rewardType, required this.value, required this.currency, required this.expiry});
  final bool scratch;
  final String title;
  final String rewardType;
  final String value;
  final String currency;
  final DateTime? expiry;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final v = double.tryParse(value);
    final headline = switch (rewardType) {
      'percent' => v == null ? '— % OFF' : '${v % 1 == 0 ? v.toInt() : v}% OFF',
      'fixed' => v == null ? '$currency— OFF' : '${Fmt.money(v, currency: currency)} OFF',
      _ => title.isEmpty ? 'Your offer' : title,
    };
    return AspectRatio(
      aspectRatio: 1.9,
      child: Container(
        padding: const EdgeInsets.all(Space.xl),
        decoration: BoxDecoration(
          gradient: scratch
              ? const LinearGradient(colors: [Color(0xFF7C3AED), Color(0xFFDB2777)], begin: Alignment.topLeft, end: Alignment.bottomRight)
              : const LinearGradient(colors: [Color(0xFFE11D48), Color(0xFFF97316)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(Radii.xl),
          boxShadow: Shadows.card,
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const YanoLogo(height: 16, white: true),
            const Spacer(),
            Pill(scratch ? 'Scratch card' : 'Gift voucher', color: Colors.white.withValues(alpha: 0.2), textColor: Colors.white, icon: scratch ? LucideIcons.sparkles : LucideIcons.ticket, small: true),
          ]),
          const Spacer(),
          Text(headline, style: t.headlineMedium?.copyWith(color: Colors.white, fontSize: 30)),
          const SizedBox(height: 2),
          Text(title.isEmpty ? (rewardType == 'plain' ? 'Describe the offer above' : (scratch ? 'Scratch & win' : 'Gift voucher')) : title, style: t.bodySmall?.copyWith(color: Colors.white.withValues(alpha: 0.9)), maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 6),
          Text(expiry == null ? 'No expiry' : 'Valid till ${Fmt.date(expiry)}', style: t.labelSmall?.copyWith(color: Colors.white60)),
        ]),
      ),
    );
  }
}
