import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../network/api_exception.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    this.message,
    this.icon = LucideIcons.packageOpen,
    this.action,
    this.actionLabel,
    this.compact = false,
  });

  final String title;
  final String? message;
  final IconData icon;
  final VoidCallback? action;
  final String? actionLabel;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: Space.xxl, vertical: compact ? Space.xl : 48),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(gradient: AppColors.brandGradientSoft, borderRadius: BorderRadius.circular(Radii.xl)),
            child: Icon(icon, color: AppColors.blueDeep, size: 30),
          ),
          const SizedBox(height: Space.lg),
          Text(title, style: t.titleMedium, textAlign: TextAlign.center),
          if (message != null) ...[
            const SizedBox(height: Space.sm),
            Text(message!, style: t.bodyMedium?.copyWith(color: AppColors.slate500), textAlign: TextAlign.center),
          ],
          if (action != null) ...[
            const SizedBox(height: Space.xl),
            FilledButton(onPressed: action, style: FilledButton.styleFrom(minimumSize: const Size(160, 46)), child: Text(actionLabel ?? 'Try again')),
          ],
        ],
      ),
    );
  }
}

class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.error, this.onRetry, this.compact = false});

  final Object error;
  final VoidCallback? onRetry;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final e = error;
    final network = e is ApiException && e.isNetwork;
    return EmptyState(
      icon: network ? LucideIcons.wifiOff : LucideIcons.circleAlert,
      title: network ? 'You seem to be offline' : 'Something went wrong',
      message: e is ApiException ? e.message : 'Please try again in a moment.',
      action: onRetry,
      actionLabel: 'Retry',
      compact: compact,
    );
  }
}

/// Inline, one-line error for sections inside a page (never a full-screen takeover).
class InlineError extends StatelessWidget {
  const InlineError({super.key, required this.error, this.onRetry});
  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final msg = error is ApiException ? (error as ApiException).message : 'Could not load this section.';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
      decoration: BoxDecoration(color: AppColors.dangerSoft, borderRadius: BorderRadius.circular(Radii.md)),
      child: Row(
        children: [
          const Icon(LucideIcons.circleAlert, color: AppColors.danger, size: 18),
          const SizedBox(width: Space.sm),
          Expanded(child: Text(msg, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.slate700))),
          if (onRetry != null) TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}
