import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:uuid/uuid.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/debouncer.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../shared/repositories/merchant_repository.dart';
import '../auth/session_controller.dart';
import 'customers_screens.dart';
import 'merchant_providers.dart';

/// New sale: amount → customer → confirm → server result.
///
/// Integrity rules:
///  - One idempotency key per sale attempt, generated BEFORE the first submit
///    and reused on every retry, so a timeout can never double-credit.
///  - The preview is display-only; the points shown on the result screen are
///    whatever /api/store-purchase returned.
///  - "Sale recorded" is only shown after a confirmed 2xx. A network failure
///    says the outcome is unknown and offers Retry with the same key.
class NewSaleScreen extends ConsumerStatefulWidget {
  const NewSaleScreen({super.key, this.customerId});
  final int? customerId;
  @override
  ConsumerState<NewSaleScreen> createState() => _NewSaleScreenState();
}

enum _Stage { amount, customer, confirm, done }

class _NewSaleScreenState extends ConsumerState<NewSaleScreen> {
  _Stage _stage = _Stage.amount;
  String _amountText = '';
  PosCustomer? _customer;
  RewardPreview? _preview;
  bool _previewLoading = false;
  final _previewDebounce = Debouncer(delay: const Duration(milliseconds: 250));
  String? _idempotencyKey;
  bool _submitting = false;
  SaleResult? _result;
  ApiException? _error;
  int? _staffId;

  double get _amount => double.tryParse(_amountText) ?? 0;
  bool get _amountOk => _amount >= 1;

  @override
  void initState() {
    super.initState();
    if (widget.customerId != null) {
      // Pre-selected from the customer page: look it up once via recent list.
      final recent = ref.read(recentCustomersProvider).where((c) => c.id == widget.customerId).firstOrNull;
      if (recent != null) _customer = recent;
    }
  }

  @override
  void dispose() {
    _previewDebounce.dispose();
    super.dispose();
  }

  void _onAmountChanged(String v) {
    setState(() {
      _amountText = v;
      _preview = null;
    });
    if (_amountOk) {
      setState(() => _previewLoading = true);
      _previewDebounce(() async {
        try {
          final p = await ref.read(merchantRepositoryProvider)!.preview(_amount);
          if (mounted && p.amount == _amount) setState(() => _preview = p);
        } catch (_) {
        } finally {
          if (mounted) setState(() => _previewLoading = false);
        }
      });
    } else {
      _previewDebounce.cancel();
      _previewLoading = false;
    }
  }

  void _next() {
    if (_stage == _Stage.amount) {
      setState(() => _stage = _customer == null ? _Stage.customer : _Stage.confirm);
    }
  }

  Future<void> _pickCustomer() async {
    final c = await showAppSheet<PosCustomer>(context, child: const CustomerLookupSheet());
    if (c != null) {
      ref.read(recentCustomersProvider.notifier).push(c);
      setState(() {
        _customer = c;
        _stage = _Stage.confirm;
      });
    }
  }

  Future<void> _submit() async {
    if (_submitting || _customer == null || !_amountOk) return;
    _idempotencyKey ??= const Uuid().v4();
    setState(() { _submitting = true; _error = null; });
    try {
      final r = await ref.read(merchantRepositoryProvider)!.recordSale(customerId: _customer!.id, amount: _amount, idempotencyKey: _idempotencyKey!, staffId: _staffId);
      Haptics.success();
      refreshAfterSale(ref, _customer!.id);
      setState(() {
        _result = r;
        _stage = _Stage.done;
      });
    } on ApiException catch (e) {
      Haptics.medium();
      setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = ref.watch(sessionProvider).value?.merchant;
    final currency = m?.currency ?? '₹';
    return PopScope(
      canPop: _stage == _Stage.amount || _stage == _Stage.done,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        setState(() => _stage = _stage == _Stage.confirm ? (_customer == null ? _Stage.customer : _Stage.amount) : _Stage.amount);
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          title: Text(switch (_stage) { _Stage.amount => 'New sale', _Stage.customer => 'Who is paying?', _Stage.confirm => 'Confirm sale', _Stage.done => 'Sale recorded' }),
          leading: IconButton(
            icon: Icon(_stage == _Stage.amount || _stage == _Stage.done ? LucideIcons.x : LucideIcons.arrowLeft),
            onPressed: () => _stage == _Stage.amount || _stage == _Stage.done ? context.pop() : setState(() => _stage = _Stage.amount),
          ),
        ),
        body: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: KeyedSubtree(
            key: ValueKey(_stage),
            child: switch (_stage) {
              _Stage.amount => _AmountStage(currency: currency, text: _amountText, preview: _preview, loading: _previewLoading, customer: _customer, onChanged: _onAmountChanged, onNext: _amountOk ? _next : null, onChangeCustomer: _pickCustomer),
              _Stage.customer => _CustomerStage(onPick: _pickCustomer, onScan: () async {
                  final c = await context.push<PosCustomer>('/merchant/scan?return=1');
                  if (c != null) {
                    ref.read(recentCustomersProvider.notifier).push(c);
                    setState(() { _customer = c; _stage = _Stage.confirm; });
                  }
                }),
              _Stage.confirm => _ConfirmStage(currency: currency, amount: _amount, customer: _customer!, preview: _preview, error: _error, submitting: _submitting, onSubmit: _submit, onChangeCustomer: _pickCustomer, staffId: _staffId, onStaff: (id) => setState(() => _staffId = id)),
              _Stage.done => _DoneStage(currency: currency, amount: _amount, customer: _customer!, result: _result!, onAnother: () => setState(() {
                    _stage = _Stage.amount;
                    _amountText = '';
                    _preview = null;
                    _customer = null;
                    _result = null;
                    _idempotencyKey = null;
                    _error = null;
                  })),
            },
          ),
        ),
      ),
    );
  }
}

class _AmountStage extends StatelessWidget {
  const _AmountStage({required this.currency, required this.text, required this.preview, required this.loading, required this.customer, required this.onChanged, required this.onNext, required this.onChangeCustomer});
  final String currency;
  final String text;
  final RewardPreview? preview;
  final bool loading;
  final PosCustomer? customer;
  final ValueChanged<String> onChanged;
  final VoidCallback? onNext;
  final VoidCallback onChangeCustomer;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Space.page),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (customer != null)
                  _CustomerStrip(customer: customer!, onChange: onChangeCustomer),
                const SizedBox(height: Space.xl),
                Text('Bill amount', style: t.labelLarge?.copyWith(color: AppColors.slate500)),
                const SizedBox(height: Space.xs),
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(currency, style: t.headlineMedium?.copyWith(color: AppColors.slate400))),
                  const SizedBox(width: 6),
                  Expanded(
                    child: TextField(
                      autofocus: true,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,7}(\.\d{0,2})?$'))],
                      style: t.displayMedium?.copyWith(fontSize: 48),
                      decoration: const InputDecoration(hintText: '0', filled: false, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, contentPadding: EdgeInsets.zero),
                      onChanged: onChanged,
                      onSubmitted: (_) => onNext?.call(),
                    ),
                  ),
                ]),
                const Divider(),
                const SizedBox(height: Space.lg),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: preview == null
                      ? (loading ? const Padding(key: ValueKey('l'), padding: EdgeInsets.all(8), child: LinearProgressIndicator(minHeight: 2)) : const SizedBox.shrink())
                      : _PreviewCard(key: const ValueKey('p'), preview: preview!, currency: currency),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.page),
          child: GradientButton(label: customer == null ? 'Next: customer' : 'Review sale', icon: LucideIcons.arrowRight, onPressed: onNext),
        ),
      ],
    );
  }
}

class _PreviewCard extends StatelessWidget {
  const _PreviewCard({super.key, required this.preview, required this.currency});
  final RewardPreview preview;
  final String currency;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(color: AppColors.successSoft, borderRadius: BorderRadius.circular(Radii.lg)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(LucideIcons.coins, color: AppColors.success, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text('Customer earns about ${Fmt.points(preview.points)} points', style: t.titleSmall?.copyWith(color: AppColors.success))),
        ]),
        if (preview.valuePerPoint > 0) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Worth ${Fmt.money(preview.pointsValue, currency: currency)} · final amount decided by the server', style: t.bodySmall?.copyWith(color: AppColors.slate600))),
        for (final r in preview.rules) Padding(padding: const EdgeInsets.only(top: 4), child: Text('• ${r['name']}: ${r['reward_type'] == 'percentage' ? '${r['reward_value']}%' : '${r['reward_value']} pts'}${(toDouble(r['min_purchase_amount']) ?? 0) > 0 ? ' over ${Fmt.money(toDouble(r['min_purchase_amount']), currency: currency)}' : ''}', style: t.bodySmall?.copyWith(color: AppColors.slate500))),
        if (preview.rules.isEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('No earning rule applies to this amount.', style: t.bodySmall?.copyWith(color: AppColors.slate500))),
      ]),
    );
  }
}

class _CustomerStrip extends StatelessWidget {
  const _CustomerStrip({required this.customer, required this.onChange});
  final PosCustomer customer;
  final VoidCallback onChange;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SurfaceCard(
      border: true, shadow: false,
      padding: const EdgeInsets.all(Space.md),
      child: Row(children: [
        Avatar(name: customer.name, size: 40, radius: 12),
        const SizedBox(width: Space.md),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(customer.name, style: t.titleSmall),
          Text('${Fmt.maskPhone(customer.phone)} · ${Fmt.points(customer.points)} pts · ${customer.visitsText}', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
        ])),
        TextButton(onPressed: onChange, child: const Text('Change')),
      ]),
    );
  }
}

class _CustomerStage extends StatelessWidget {
  const _CustomerStage({required this.onPick, required this.onScan});
  final VoidCallback onPick;
  final VoidCallback onScan;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.all(Space.page),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: Space.lg),
        _BigChoice(icon: LucideIcons.scanLine, title: 'Scan customer QR', subtitle: 'From the customer\'s YanoClub app', onTap: onScan),
        const SizedBox(height: Space.md),
        _BigChoice(icon: LucideIcons.smartphone, title: 'Mobile number', subtitle: 'Find or register a customer', onTap: onPick),
        const Spacer(),
        Text('Points are added to the customer\'s account at this shop only.', textAlign: TextAlign.center, style: t.bodySmall?.copyWith(color: AppColors.slate400)),
      ]),
    );
  }
}

class _BigChoice extends StatelessWidget {
  const _BigChoice({required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SurfaceCard(
      onTap: onTap,
      border: true,
      padding: const EdgeInsets.all(Space.xl),
      child: Row(children: [
        IconBox(icon, size: 52, color: AppColors.blueDeep),
        const SizedBox(width: Space.lg),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: t.titleMedium), Text(subtitle, style: t.bodySmall?.copyWith(color: AppColors.slate500))])),
        const Icon(LucideIcons.chevronRight, color: AppColors.slate400),
      ]),
    );
  }
}

class _ConfirmStage extends ConsumerWidget {
  const _ConfirmStage({required this.currency, required this.amount, required this.customer, required this.preview, required this.error, required this.submitting, required this.onSubmit, required this.onChangeCustomer, required this.staffId, required this.onStaff});
  final String currency;
  final double amount;
  final PosCustomer customer;
  final RewardPreview? preview;
  final ApiException? error;
  final bool submitting;
  final VoidCallback onSubmit;
  final VoidCallback onChangeCustomer;
  final int? staffId;
  final ValueChanged<int?> onStaff;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final staff = ref.watch(merchantStaffProvider).value ?? const [];
    return Column(children: [
      Expanded(
        child: ListView(
          padding: const EdgeInsets.all(Space.page),
          children: [
            _CustomerStrip(customer: customer, onChange: onChangeCustomer),
            const SizedBox(height: Space.xl),
            Center(child: Column(children: [
              Text('Bill amount', style: t.labelLarge?.copyWith(color: AppColors.slate500)),
              Text(Fmt.money(amount, currency: currency), style: t.displayMedium?.copyWith(fontSize: 44)),
            ])),
            const SizedBox(height: Space.xl),
            if (preview != null) _PreviewCard(preview: preview!, currency: currency),
            if (staff.isNotEmpty) ...[
              const SizedBox(height: Space.lg),
              DropdownButtonFormField<int?>(
                value: staffId,
                decoration: const InputDecoration(labelText: 'Served by (optional)', prefixIcon: Icon(LucideIcons.userRound, size: 20)),
                items: [const DropdownMenuItem<int?>(value: null, child: Text('—')), for (final s in staff) DropdownMenuItem<int?>(value: toInt(s['id']), child: Text(toStr(s['name']) ?? ''))],
                onChanged: onStaff,
              ),
            ],
            if (error != null) ...[
              const SizedBox(height: Space.lg),
              Container(
                padding: const EdgeInsets.all(Space.md),
                decoration: BoxDecoration(color: error!.isNetwork ? AppColors.warningSoft : AppColors.dangerSoft, borderRadius: BorderRadius.circular(Radii.md)),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(error!.isNetwork ? LucideIcons.wifiOff : LucideIcons.circleAlert, color: error!.isNetwork ? AppColors.warning : AppColors.danger, size: 20),
                  const SizedBox(width: Space.sm),
                  Expanded(child: Text(
                    error!.isNetwork
                        ? 'We could not confirm whether this sale was saved. Tap Retry — it is safe, the same sale will never be recorded twice.'
                        : error!.message,
                    style: t.bodySmall?.copyWith(color: AppColors.slate800, fontWeight: FontWeight.w600),
                  )),
                ]),
              ),
            ],
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.page),
        child: GradientButton(label: error == null ? 'Confirm & add points' : 'Retry', icon: LucideIcons.check, loading: submitting, onPressed: onSubmit, gradient: AppColors.greenGradient),
      ),
    ]);
  }
}

class _DoneStage extends StatelessWidget {
  const _DoneStage({required this.currency, required this.amount, required this.customer, required this.result, required this.onAnother});
  final String currency;
  final double amount;
  final PosCustomer customer;
  final SaleResult result;
  final VoidCallback onAnother;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(children: [
      Expanded(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Space.xxl),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 92, height: 92, decoration: const BoxDecoration(gradient: AppColors.greenGradient, shape: BoxShape.circle), child: const Icon(LucideIcons.check, color: Colors.white, size: 46)),
              const SizedBox(height: Space.xl),
              Text(result.duplicate ? 'Already recorded' : 'Sale recorded', style: t.headlineMedium),
              const SizedBox(height: Space.sm),
              Text(result.duplicate ? 'This sale was saved earlier. No duplicate points were added.' : 'Confirmed by YanoClub.', style: t.bodyMedium?.copyWith(color: AppColors.slate500), textAlign: TextAlign.center),
              const SizedBox(height: Space.xxl),
              SurfaceCard(
                child: Column(children: [
                  _kv('Customer', customer.name, t),
                  _kv('Bill', Fmt.money(result.amount ?? amount, currency: currency), t),
                  _kv('Points added', '+${Fmt.points(result.pointsEarned)}', t, highlight: true),
                  _kv('Reference', '#${result.purchaseId}', t),
                ]),
              ),
            ]),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.page),
        child: Column(children: [
          GradientButton(label: 'New sale', icon: LucideIcons.plus, onPressed: onAnother),
          const SizedBox(height: Space.sm),
          OutlinedButton(onPressed: () => context.pushReplacement('/merchant/customers/${customer.id}'), child: const Text('Open customer · redeem rewards')),
        ]),
      ),
    ]);
  }

  Widget _kv(String k, String v, TextTheme t, {bool highlight = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [Text(k, style: t.bodyMedium?.copyWith(color: AppColors.slate500)), const Spacer(), Text(v, style: t.titleSmall?.copyWith(color: highlight ? AppColors.success : null))]),
      );
}
