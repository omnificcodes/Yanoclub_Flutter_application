import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';

/// A stamp card: grid of stamps, milestone markers, final reward.
/// Values always come from the server; this widget never counts stamps itself.
class StampCardTile extends StatelessWidget {
  const StampCardTile({
    super.key,
    required this.name,
    required this.total,
    required this.filled,
    this.finalReward,
    this.milestones = const [],
    this.preview = false,
    this.businessName,
    this.businessLogo,
    this.status,
    this.onTap,
    this.trailing,
    this.animateLast = false,
    this.stampIcon,
  });

  final String name;
  final int total;
  final int filled;
  final String? finalReward;
  final List<({int count, String reward})> milestones;
  final bool preview;
  final String? businessName;
  final String? businessLogo;
  final String? status;
  final VoidCallback? onTap;
  final Widget? trailing;

  /// Pop the most recently earned stamp (after a successful server response).
  final bool animateLast;

  /// Glyph shown on earned stamps (a coffee cup for cafes, scissors for salons).
  final IconData? stampIcon;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final complete = total > 0 && filled >= total;
    final claimed = status == 'claimed';
    final perRow = total <= 6 ? total.clamp(1, 6) : (total <= 8 ? 4 : 5);

    return SurfaceCard(
      onTap: onTap,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.md),
            decoration: BoxDecoration(
              gradient: claimed ? null : (complete ? AppColors.greenGradient : AppColors.brandGradient),
              color: claimed ? AppColors.slate200 : null,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(Radii.lg)),
            ),
            child: Row(children: [
              if (businessLogo != null || businessName != null) ...[
                Avatar(url: businessLogo, name: businessName, size: 32, radius: 10),
                const SizedBox(width: Space.sm),
              ],
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: t.titleSmall?.copyWith(color: claimed ? AppColors.slate700 : Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis),
                if (businessName != null) Text(businessName!, style: t.bodySmall?.copyWith(color: claimed ? AppColors.slate500 : Colors.white70), maxLines: 1, overflow: TextOverflow.ellipsis),
              ])),
              trailing ??
                  Pill(
                    claimed ? 'Redeemed' : (complete ? 'Reward ready!' : (preview ? '$total stamps' : '$filled / $total')),
                    color: Colors.white.withValues(alpha: claimed ? 0.6 : 0.22),
                    textColor: claimed ? AppColors.slate600 : Colors.white,
                    icon: complete ? LucideIcons.partyPopper : LucideIcons.stamp,
                  ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(Space.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LayoutBuilder(builder: (_, c) {
                  final gap = 8.0;
                  final size = ((c.maxWidth - gap * (perRow - 1)) / perRow).clamp(28.0, 56.0);
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: List.generate(total, (i) {
                      final n = i + 1;
                      final isFilled = n <= filled;
                      final milestone = milestones.where((m) => m.count == n).firstOrNull;
                      final isFinal = n == total;
                      return _Stamp(size: size, filled: isFilled, isMilestone: milestone != null, isFinal: isFinal, number: n, pop: animateLast && n == filled, icon: stampIcon);
                    }),
                  );
                }),
                if (finalReward != null && finalReward!.isNotEmpty) ...[
                  const SizedBox(height: Space.md),
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(LucideIcons.gift, size: 16, color: AppColors.blueDeep),
                    const SizedBox(width: 6),
                    Expanded(child: Text(complete && !claimed ? 'Ready to redeem: $finalReward' : 'Complete the card: $finalReward', style: t.bodySmall?.copyWith(color: AppColors.slate700, fontWeight: FontWeight.w600))),
                  ]),
                ],
                for (final m in milestones)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Icon(LucideIcons.star, size: 15, color: AppColors.amber),
                      const SizedBox(width: 6),
                      Expanded(child: Text('At ${m.count} stamps: ${m.reward}', style: t.bodySmall?.copyWith(color: AppColors.slate500))),
                    ]),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Stamp extends StatefulWidget {
  const _Stamp({required this.size, required this.filled, required this.isMilestone, required this.isFinal, required this.number, required this.pop, this.icon});
  final IconData? icon;
  final double size;
  final bool filled;
  final bool isMilestone;
  final bool isFinal;
  final int number;
  final bool pop;

  @override
  State<_Stamp> createState() => _StampState();
}

class _StampState extends State<_Stamp> with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
    if (widget.pop) _c.forward();
  }

  @override
  void didUpdateWidget(covariant _Stamp old) {
    super.didUpdateWidget(old);
    if (widget.pop && !old.pop) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final icon = widget.isFinal ? LucideIcons.gift : (widget.isMilestone ? LucideIcons.star : (widget.icon ?? LucideIcons.check));
    final child = Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: widget.filled ? AppColors.brandGradient : null,
        color: widget.filled ? null : AppColors.slate50,
        border: Border.all(color: widget.filled ? Colors.transparent : (widget.isFinal || widget.isMilestone ? AppColors.amber.withValues(alpha: 0.6) : AppColors.slate200), width: 1.5),
        boxShadow: widget.filled ? [BoxShadow(color: AppColors.blue.withValues(alpha: 0.25), blurRadius: 8, offset: const Offset(0, 3))] : null,
      ),
      alignment: Alignment.center,
      child: widget.filled
          ? Icon(icon, size: widget.size * 0.46, color: Colors.white)
          : (widget.isFinal || widget.isMilestone
              ? Icon(icon, size: widget.size * 0.42, color: AppColors.amber)
              : Text('${widget.number}', style: TextStyle(fontSize: widget.size * 0.34, fontWeight: FontWeight.w700, color: AppColors.slate300))),
    );
    if (!widget.pop) return child;
    return ScaleTransition(
      scale: TweenSequence([
        TweenSequenceItem(tween: Tween(begin: 0.4, end: 1.25).chain(CurveTween(curve: Curves.easeOutBack)), weight: 60),
        TweenSequenceItem(tween: Tween(begin: 1.25, end: 1.0).chain(CurveTween(curve: Curves.easeOut)), weight: 40),
      ]).animate(_c),
      child: child,
    );
  }
}
