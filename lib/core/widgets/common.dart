import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'desktop.dart';
import '../utils/format.dart';
import 'motion.dart';

/// Haptics that never throw on platforms without a vibrator.
class Haptics {
  Haptics._();
  static void light() => HapticFeedback.lightImpact().catchError((_) {});
  static void medium() => HapticFeedback.mediumImpact().catchError((_) {});
  static void success() => HapticFeedback.heavyImpact().catchError((_) {});
  static void select() => HapticFeedback.selectionClick().catchError((_) {});
}

class YanoLogo extends StatelessWidget {
  const YanoLogo({super.key, this.height = 28, this.white = false});
  final double height;
  final bool white;

  @override
  Widget build(BuildContext context) {
    return Image.asset(white ? 'assets/images/logo_white.png' : 'assets/images/logo.png', height: height, fit: BoxFit.contain);
  }
}

/// Network image with cache, placeholder and a brand-coloured fallback.
class NetImage extends StatelessWidget {
  const NetImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.radius = Radii.md,
    this.fit = BoxFit.cover,
    this.fallbackText,
    this.fallbackIcon,
  });

  final String? url;
  final double? width;
  final double? height;
  final double radius;
  final BoxFit fit;
  final String? fallbackText;
  final IconData? fallbackIcon;

  @override
  Widget build(BuildContext context) {
    final fallback = _Fallback(width: width, height: height, radius: radius, text: fallbackText, icon: fallbackIcon);
    if (url == null || url!.isEmpty) return fallback;
    final placeholder = Container(width: width, height: height, color: AppColors.slate100);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      // Web: the cache package never finished loading (placeholder stayed on
      // screen, no request sent). The browser caches images itself, so fetch
      // directly; the API serves them through /media/... with CORS headers.
      child: kIsWeb
          ? Image.network(
              url!,
              width: width,
              height: height,
              fit: fit,
              gaplessPlayback: true,
              loadingBuilder: (_, child, progress) => progress == null ? child : placeholder,
              errorBuilder: (_, __, ___) => fallback,
            )
          : CachedNetworkImage(
              imageUrl: url!,
              width: width,
              height: height,
              fit: fit,
              fadeInDuration: const Duration(milliseconds: 220),
              placeholder: (_, __) => placeholder,
              errorWidget: (_, __, ___) => fallback,
            ),
    );
  }
}

class _Fallback extends StatelessWidget {
  const _Fallback({this.width, this.height, required this.radius, this.text, this.icon});
  final double? width;
  final double? height;
  final double radius;
  final String? text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final size = height ?? width ?? 48;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(radius)),
      alignment: Alignment.center,
      child: icon != null
          ? Icon(icon, color: Colors.white, size: size * 0.42)
          : Text(
              Fmt.initials(text),
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: (size * 0.36).clamp(12, 40)),
            ),
    );
  }
}

class Avatar extends StatelessWidget {
  const Avatar({super.key, this.url, this.name, this.size = 44, this.radius});
  final String? url;
  final String? name;
  final double size;
  final double? radius;

  @override
  Widget build(BuildContext context) => NetImage(url: url, width: size, height: size, radius: radius ?? size / 2.8, fallbackText: name);
}

class SurfaceCard extends StatelessWidget {
  const SurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Space.lg),
    this.onTap,
    this.color = Colors.white,
    this.radius = Radii.lg,
    this.border = true,
    this.shadow = true,
  });

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Color color;
  final double radius;
  final bool border;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final box = Container(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: shadow ? Shadows.card : null,
        border: border ? Border.all(color: AppColors.hairline) : null,
      ),
      child: Padding(padding: padding, child: child),
    );
    if (onTap == null) return box;
    return PressScale(
      onTap: () {
        Haptics.select();
        onTap!();
      },
      child: box,
    );
  }
}

class Pill extends StatelessWidget {
  const Pill(this.label, {super.key, this.color = AppColors.slate100, this.textColor = AppColors.slate700, this.icon, this.small = false});
  final String label;
  final Color color;
  final Color textColor;
  final IconData? icon;
  final bool small;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: small ? 8 : 10, vertical: small ? 3 : 5),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(Radii.pill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: small ? 11 : 13, color: textColor), const SizedBox(width: 4)],
          Text(label, style: TextStyle(fontSize: small ? 10.5 : 12, fontWeight: FontWeight.w700, color: textColor, letterSpacing: 0.1)),
        ],
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.subtitle, this.actionLabel, this.onAction, this.padding = const EdgeInsets.fromLTRB(Space.page, Space.xxl, Space.page, Space.md)});
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.titleLarge?.copyWith(fontSize: 19)),
                if (subtitle != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(subtitle!, style: t.bodySmall?.copyWith(color: AppColors.slate500))),
              ],
            ),
          ),
          if (actionLabel != null)
            GestureDetector(
              onTap: onAction,
              behavior: HitTestBehavior.opaque,
              child: Row(
                children: [
                  Text(actionLabel!, style: t.labelLarge?.copyWith(color: AppColors.blueDeep)),
                  const Icon(LucideIcons.chevronRight, size: 16, color: AppColors.blueDeep),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class GradientButton extends StatelessWidget {
  const GradientButton({super.key, required this.label, this.onPressed, this.icon, this.loading = false, this.height = 54, this.gradient = AppColors.brandGradient});
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final double height;
  final Gradient gradient;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      opacity: enabled ? 1 : 0.55,
      child: Container(
        height: height,
        decoration: BoxDecoration(gradient: gradient, borderRadius: BorderRadius.circular(Radii.md), boxShadow: enabled ? Shadows.raised : null),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(Radii.md),
            onTap: enabled
                ? () {
                    Haptics.light();
                    onPressed!();
                  }
                : null,
            child: Center(
              child: loading
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (icon != null) ...[Icon(icon, color: Colors.white, size: 19), const SizedBox(width: 8)],
                        Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15.5, letterSpacing: 0.1))),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class IconBox extends StatelessWidget {
  const IconBox(this.icon, {super.key, this.size = 40, this.color = AppColors.blueDeep, this.background, this.radius});
  final IconData icon;
  final double size;
  final Color color;
  final Color? background;
  final double? radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: background ?? color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(radius ?? size * 0.3)),
      child: Icon(icon, size: size * 0.48, color: color),
    );
  }
}

class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.label, required this.value, this.icon, this.color = AppColors.blueDeep, this.onTap});
  final String label;
  final String value;
  final IconData? icon;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SurfaceCard(
      onTap: onTap,
      padding: const EdgeInsets.all(Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[IconBox(icon!, size: 34, color: color), const SizedBox(height: Space.md)],
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: t.headlineSmall?.copyWith(fontSize: 22), maxLines: 1)),
          const SizedBox(height: 2),
          Text(label, style: t.bodySmall?.copyWith(color: AppColors.slate500)),
        ],
      ),
    );
  }
}

/// Modal bottom sheet with the app's shape, padding and keyboard safety.
///
/// On a desktop-sized window the same content opens as a centred dialog instead:
/// a sheet sliding up from the bottom of a 1400px window, drag handle and all, is a
/// phone gesture that means nothing with a mouse.
Future<T?> showAppSheet<T>(BuildContext context, {required Widget child, bool scrollable = true}) {
  if (MediaQuery.sizeOf(context).width >= kDesktopBreakpoint) {
    return showDialog<T>(
      context: context,
      useRootNavigator: true,
      barrierColor: const Color(0xFF0F172A).withValues(alpha: 0.45),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.xl)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 520, maxHeight: (MediaQuery.sizeOf(ctx).height - 80).clamp(360.0, 820.0)),
          child: scrollable ? SingleChildScrollView(padding: const EdgeInsets.fromLTRB(28, 16, 28, 28), child: child) : child,
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true, // above the tab shell, so the floating nav never overlaps a sheet
    constraints: const BoxConstraints(maxWidth: 560), // centred, not edge to edge, on a desktop window
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: scrollable ? SingleChildScrollView(padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.xxl), child: child) : child,
    ),
  );
}

/// Closes a sheet opened with [showAppSheet], handing [result] back to its caller.
///
/// Use this, not `Navigator.pop(context)`, in closures built with the context of
/// a tab screen inside a shell: that context's nearest navigator is the tab's
/// branch navigator (a single page), while the sheet sits on the root navigator.
/// Popping the branch instead silently drops the choice and leaves the sheet open.
void closeAppSheet<T extends Object?>(BuildContext context, [T? result]) {
  Navigator.of(context, rootNavigator: true).pop<T>(result);
}

void showToast(BuildContext context, String message, {bool error = false, IconData? icon}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(
    backgroundColor: error ? AppColors.danger : AppColors.slate900,
    content: Row(
      children: [
        Icon(icon ?? (error ? LucideIcons.circleAlert : LucideIcons.circleCheck), color: Colors.white, size: 18),
        const SizedBox(width: 10),
        Expanded(child: Text(message)),
      ],
    ),
  ));
}
