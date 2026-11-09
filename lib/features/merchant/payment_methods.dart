import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../shared/models/payment.dart';

/// Colours for a payment method's tone hint.
({Color fg, Color bg}) paymentColors(String tone) => switch (tone) {
      'green' => (fg: AppColors.success, bg: AppColors.successSoft),
      'blue' => (fg: AppColors.blueDeep, bg: AppColors.infoSoft),
      'purple' => (fg: AppColors.purple, bg: const Color(0xFFF5EDFF)),
      'amber' => (fg: AppColors.warning, bg: AppColors.warningSoft),
      'teal' => (fg: AppColors.teal, bg: const Color(0xFFE6FAF6)),
      _ => (fg: AppColors.slate600, bg: AppColors.slate100),
    };

IconData paymentIcon(PaymentOption o) => o.pending
    ? LucideIcons.clock
    : switch (o.key) {
        'cash' => LucideIcons.banknote,
        'upi' => LucideIcons.qrCode,
        'card' => LucideIcons.creditCard,
        'online' => LucideIcons.globe,
        _ => LucideIcons.wallet,
      };

/// The choice on the sale screen: one tap, always exactly one selected.
class PaymentMethodPicker extends StatelessWidget {
  const PaymentMethodPicker({super.key, required this.options, required this.selected, required this.onChanged, this.showLabel = true});
  final List<PaymentOption> options;
  final String? selected;
  final ValueChanged<String> onChanged;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    if (options.isEmpty) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      if (showLabel) ...[
        Text('PAYMENT', style: t.labelSmall?.copyWith(color: AppColors.slate500, letterSpacing: 1.2, fontSize: 10)),
        const SizedBox(height: 6),
      ],
      Semantics(
        container: true,
        label: 'Payment method',
        child: Row(children: [
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(child: _Choice(option: options[i], selected: options[i].key == selected, onTap: () => onChanged(options[i].key))),
          ],
        ]),
      ),
    ]);
  }
}

class _Choice extends StatelessWidget {
  const _Choice({required this.option, required this.selected, required this.onTap});
  final PaymentOption option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = paymentColors(option.tone);
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: option.label,
      onTap: onTap, // screen readers activate it here; the visuals below are excluded
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          Haptics.select();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: selected ? c.bg : Colors.white,
            borderRadius: BorderRadius.circular(Radii.sm),
            border: Border.all(color: selected ? c.fg : AppColors.slate200, width: selected ? 1.6 : 1),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(paymentIcon(option), size: 15, color: selected ? c.fg : AppColors.slate500),
            const SizedBox(width: 5),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(option.short, maxLines: 1, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: selected ? c.fg : AppColors.slate600)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// How one sale was paid, as a small badge. Null when the sale has nothing recorded.
class PaymentPill extends StatelessWidget {
  const PaymentPill({super.key, required this.option, this.onTap});
  final PaymentOption option;

  /// When set the badge is a button (mark paid / change method) and shows a chevron.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = paymentColors(option.tone);
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(Radii.pill)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(paymentIcon(option), size: 11, color: c.fg),
        const SizedBox(width: 4),
        Text(option.short, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: c.fg, letterSpacing: 0.1)),
        if (onTap != null) Icon(LucideIcons.chevronDown, size: 11, color: c.fg),
      ]),
    );
    if (onTap == null) return pill;
    return Semantics(
      container: true,
      button: true,
      label: option.pending ? 'Payment pending, mark as paid' : 'Paid by ${option.short}, change',
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: pill)),
    );
  }
}

/// Asks how a sale was (or will be) paid. Returns the chosen method's key, or null when dismissed.
/// For a pending sale only the "paid" methods are offered; otherwise all of them, to correct a mistake.
Future<String?> showPaymentSheet(
  BuildContext context, {
  required List<PaymentOption> options,
  required PaymentOption? current,
  required String customerName,
  required double amount,
  required String currency,
}) {
  final settling = current?.pending ?? false;
  final choices = settling ? options.where((o) => !o.pending).toList() : options;
  return showAppSheet<String>(
    context,
    child: Builder(builder: (ctx) {
      final t = Theme.of(ctx).textTheme;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(height: Space.sm),
        Text(settling ? 'Payment received?' : 'How was this paid?', style: t.headlineSmall),
        const SizedBox(height: 4),
        Text(
          settling ? '${Fmt.money(amount, currency: currency)} from $customerName. Pick how they paid.' : '${Fmt.money(amount, currency: currency)} · $customerName',
          style: t.bodyMedium?.copyWith(color: AppColors.slate500),
        ),
        const SizedBox(height: Space.lg),
        for (final o in choices)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: SurfaceCard(
              onTap: o.key == current?.key ? null : () => Navigator.pop(ctx, o.key),
              padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
              shadow: false,
              color: o.key == current?.key ? AppColors.slate50 : Colors.white,
              child: Row(children: [
                IconBox(paymentIcon(o), size: 40, color: paymentColors(o.tone).fg, background: paymentColors(o.tone).bg),
                const SizedBox(width: Space.md),
                Expanded(child: Text(o.label, style: t.titleSmall)),
                if (o.key == current?.key) const Pill('Current', small: true) else const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.slate400),
              ]),
            ),
          ),
        const SizedBox(height: Space.xs),
        Text('Only the payment changes. The amount and the customer\'s points stay as they are.', textAlign: TextAlign.center, style: t.bodySmall?.copyWith(color: AppColors.slate500)),
      ]);
    }),
  );
}
