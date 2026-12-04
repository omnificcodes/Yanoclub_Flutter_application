import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/states.dart';
import '../../shared/models/credits.dart';
import '../auth/session_controller.dart';
import 'merchant_providers.dart';
import 'order_settings_screen.dart' show InlineNote;

/// Shop > Message credits: what is left of SMS, email and WhatsApp, and buying more.
///
/// Paying happens on a YanoClub page the app opens in the browser (the app has no payment
/// screen of its own, and it also runs on the web). When the owner comes back, the balance is
/// read again.
class CreditsScreen extends ConsumerStatefulWidget {
  const CreditsScreen({super.key});
  @override
  ConsumerState<CreditsScreen> createState() => _CreditsScreenState();
}

class _CreditsScreenState extends ConsumerState<CreditsScreen> with WidgetsBindingObserver {
  final Map<CreditKind, TextEditingController> _qty = {for (final k in CreditKind.values) k: TextEditingController()};
  bool _starting = false;

  /// A payment page was opened: keep looking for the new balance.
  bool _awaitingPayment = false;
  int _totalWhenOpened = 0;
  Timer? _poll;
  int _polls = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    for (final c in _qty.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from the browser: the payment may have gone through.
    if (state == AppLifecycleState.resumed && _awaitingPayment) _refresh();
  }

  Map<CreditKind, int> get _chosen => {for (final k in CreditKind.values) k: int.tryParse(_qty[k]!.text.trim()) ?? 0};

  static int _sum(MessageCredits c) => CreditKind.values.fold(0, (a, k) => a + c.balance(k));

  Future<void> _refresh() async {
    ref.invalidate(merchantCreditsProvider);
    try {
      final next = await ref.read(merchantCreditsProvider.future);
      if (!mounted || !_awaitingPayment) return;
      if (_sum(next) > _totalWhenOpened) {
        _stopWaiting();
        for (final c in _qty.values) {
          c.clear();
        }
        Haptics.success();
        showToast(context, 'Payment received. Your credits have been added.');
      }
    } catch (_) {
      // The screen shows the error itself.
    }
  }

  void _stopWaiting() {
    _poll?.cancel();
    _poll = null;
    if (mounted) setState(() => _awaitingPayment = false);
  }

  void _add(CreditKind k, int amount) {
    final next = (int.tryParse(_qty[k]!.text.trim()) ?? 0) + amount;
    setState(() => _qty[k]!.text = next.toString());
  }

  /// Open the payment page in the browser. False when the device could not open it.
  static Future<bool> _open(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  Future<void> _pay(MessageCredits credits) async {
    final problem = credits.problem(_chosen);
    if (problem != null) {
      showToast(context, problem, error: true);
      return;
    }
    setState(() => _starting = true);
    try {
      final chosen = _chosen;
      final checkout = await ref.read(merchantRepositoryProvider)!.creditCheckout(
            sms: chosen[CreditKind.sms] ?? 0,
            email: chosen[CreditKind.email] ?? 0,
            whatsapp: chosen[CreditKind.whatsapp] ?? 0,
          );
      final uri = Uri.tryParse(checkout.url);
      if (uri == null || !await _open(uri)) {
        if (mounted) showToast(context, 'The payment page could not be opened. Please try again.', error: true);
        return;
      }
      if (!mounted) return;
      setState(() {
        _awaitingPayment = true;
        _totalWhenOpened = _sum(credits);
        _polls = 0;
      });
      // On the web the app keeps running next to the payment tab: look for the new balance by itself.
      _poll?.cancel();
      _poll = Timer.periodic(const Duration(seconds: 6), (_) {
        if (!mounted || !_awaitingPayment || ++_polls > 50) {
          _poll?.cancel();
          return;
        }
        _refresh();
      });
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final credits = ref.watch(merchantCreditsProvider);
    final c = credits.value;
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Message credits'),
        actions: [
          IconButton(tooltip: 'Refresh', icon: const Icon(LucideIcons.refreshCw, size: 20), onPressed: _refresh),
        ],
      ),
      body: c == null
          ? (credits.hasError
              ? ErrorState(error: credits.error!, onRetry: () => ref.invalidate(merchantCreditsProvider))
              : const SkeletonList(count: 4, height: 96))
          : RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.xxxl),
                children: [
                  Text('Every SMS, email and WhatsApp message YanoClub sends to your customers uses one credit of that kind.', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
                  const SizedBox(height: Space.md),
                  for (final k in CreditKind.values) ...[
                    _BalanceCard(kind: k, balance: c.balance(k), used: c.used(k)),
                    const SizedBox(height: Space.sm),
                  ],

                  if (_awaitingPayment) ...[
                    const SizedBox(height: Space.sm),
                    SurfaceCard(
                      color: AppColors.infoSoft,
                      shadow: false,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('Finish the payment in your browser', style: TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        const Text('Your credits appear here as soon as the payment goes through.', style: TextStyle(color: AppColors.slate600, fontSize: 13)),
                        const SizedBox(height: Space.md),
                        Row(children: [
                          FilledButton.tonal(onPressed: _refresh, child: const Text('I have paid: check now')),
                          const SizedBox(width: Space.sm),
                          TextButton(onPressed: _stopWaiting, child: const Text('Cancel')),
                        ]),
                      ]),
                    ),
                  ],

                  const SectionHeader(title: 'Buy credits', padding: EdgeInsets.only(top: Space.xxl, bottom: Space.sm)),
                  if (!c.canBuy)
                    InlineNote(icon: LucideIcons.lock, text: c.buyNote ?? 'Credits cannot be bought here right now. Please try again later.')
                  else ...[
                    for (final k in CreditKind.values)
                      if (c.prices[k] != null) ...[
                        _BuyRow(
                          kind: k,
                          price: c.prices[k]!,
                          symbol: c.currencySymbol,
                          controller: _qty[k]!,
                          onAdd: (n) => _add(k, n),
                          onChanged: () => setState(() {}),
                        ),
                        const SizedBox(height: Space.sm),
                      ],
                    const SizedBox(height: Space.sm),
                    _Total(amount: c.total(_chosen), symbol: c.currencySymbol),
                    const SizedBox(height: Space.md),
                    GradientButton(
                      label: 'Continue to payment',
                      icon: LucideIcons.creditCard,
                      loading: _starting,
                      onPressed: c.total(_chosen) > 0 ? () => _pay(c) : null,
                    ),
                    const SizedBox(height: Space.sm),
                    Text('You pay on a secure YanoClub page in your browser, by card, UPI or net banking. Credits are added as soon as the payment goes through.',
                        textAlign: TextAlign.center, style: t.bodySmall?.copyWith(color: AppColors.slate500)),
                  ],

                  if (c.purchases.isNotEmpty) ...[
                    const SectionHeader(title: 'Past purchases', padding: EdgeInsets.only(top: Space.xxl, bottom: Space.sm)),
                    SurfaceCard(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Material(type: MaterialType.transparency, child: Column(children: [
                        for (final p in c.purchases)
                          ListTile(
                            dense: true,
                            leading: const Icon(LucideIcons.receipt, size: 18, color: AppColors.slate500),
                            title: Text(p.summary, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                            subtitle: Text(Fmt.date(p.at), style: const TextStyle(color: AppColors.slate500, fontSize: 12)),
                            trailing: Text(Fmt.money(p.amount, currency: p.currency.toUpperCase() == 'INR' ? '₹' : p.currency, compactDecimals: false), style: const TextStyle(fontWeight: FontWeight.w700)),
                          ),
                      ])),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}

IconData _icon(CreditKind k) => switch (k) {
      CreditKind.sms => LucideIcons.smartphone,
      CreditKind.email => LucideIcons.mail,
      CreditKind.whatsapp => LucideIcons.messageCircle,
    };

Color _tint(CreditKind k) => switch (k) {
      CreditKind.sms => AppColors.blue,
      CreditKind.email => AppColors.purple,
      CreditKind.whatsapp => AppColors.green,
    };

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.kind, required this.balance, required this.used});
  final CreditKind kind;
  final int balance;
  final int used;

  @override
  Widget build(BuildContext context) {
    final empty = balance <= 0;
    final low = !empty && balance < 50;
    return SurfaceCard(
      child: Row(children: [
        IconBox(_icon(kind), color: _tint(kind), background: _tint(kind).withValues(alpha: 0.12)),
        const SizedBox(width: Space.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${kind.label} credits', style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(used > 0 ? '${Fmt.group(used)} used this month' : 'None used this month', style: const TextStyle(color: AppColors.slate500, fontSize: 12)),
          ]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(Fmt.group(balance), style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: empty ? AppColors.danger : AppColors.slate900, fontFeatures: const [FontFeature.tabularFigures()])),
          if (empty || low)
            Text(empty ? 'Empty' : 'Running low', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: empty ? AppColors.danger : AppColors.warning)),
        ]),
      ]),
    );
  }
}

class _BuyRow extends StatelessWidget {
  const _BuyRow({required this.kind, required this.price, required this.symbol, required this.controller, required this.onAdd, required this.onChanged});
  final CreditKind kind;
  final CreditPrice price;
  final String symbol;
  final TextEditingController controller;
  final ValueChanged<int> onAdd;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    // The smallest pack first, then round packs above it.
    final packs = <int>{price.min, for (final n in const [500, 1000, 5000]) if (n > price.min) n}.take(3).toList();
    return SurfaceCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(_icon(kind), size: 18, color: _tint(kind)),
          const SizedBox(width: Space.sm),
          Expanded(child: Text(kind.label, style: const TextStyle(fontWeight: FontWeight.w700))),
          Text('$symbol${symbol.length > 1 ? ' ' : ''}${price.shown} each', style: const TextStyle(color: AppColors.slate500, fontSize: 12)),
        ]),
        const SizedBox(height: Space.md),
        Row(children: [
          SizedBox(
            width: 112,
            child: TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
              onChanged: (_) => onChanged(),
              decoration: InputDecoration(hintText: '0', isDense: true, labelText: 'How many', semanticCounterText: '${kind.label} credits to buy'),
            ),
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Wrap(spacing: 6, runSpacing: 6, alignment: WrapAlignment.end, children: [
              for (final n in packs) ActionChip(label: Text('+${Fmt.group(n)}'), onPressed: () => onAdd(n), visualDensity: VisualDensity.compact),
            ]),
          ),
        ]),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('Smallest pack: ${Fmt.group(price.min)}', style: const TextStyle(color: AppColors.slate400, fontSize: 11)),
        ),
      ]),
    );
  }
}

class _Total extends StatelessWidget {
  const _Total({required this.amount, required this.symbol});
  final double amount;
  final String symbol;

  @override
  Widget build(BuildContext context) => Row(children: [
        const Expanded(child: Text('To pay', style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.slate600))),
        Text(Fmt.money(amount, currency: symbol, compactDecimals: false), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
      ]);
}
