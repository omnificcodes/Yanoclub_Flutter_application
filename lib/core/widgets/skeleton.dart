import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Shimmering placeholder. One animation controller per [SkeletonTheme] subtree.
class Skeleton extends StatelessWidget {
  const Skeleton({super.key, this.width, this.height = 14, this.radius = 8, this.circle = false});

  const Skeleton.circle({super.key, double size = 44})
      : width = size,
        height = size,
        radius = size,
        circle = true;

  final double? width;
  final double height;
  final double radius;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    return _ShimmerBox(width: width, height: height, radius: circle ? height : radius);
  }
}

class _ShimmerBox extends StatefulWidget {
  const _ShimmerBox({this.width, required this.height, required this.radius});
  final double? width;
  final double height;
  final double radius;

  @override
  State<_ShimmerBox> createState() => _ShimmerBoxState();
}

class _ShimmerBoxState extends State<_ShimmerBox> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        final t = _c.value;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            gradient: LinearGradient(
              begin: Alignment(-1 + 3 * t - 1, 0),
              end: Alignment(-1 + 3 * t + 1, 0),
              colors: const [AppColors.slate100, Color(0xFFE9EEF5), AppColors.slate100],
            ),
          ),
        );
      },
    );
  }
}

class SkeletonCard extends StatelessWidget {
  const SkeletonCard({super.key, this.height = 110});
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(Radii.lg), boxShadow: Shadows.card),
      child: Row(
        children: [
          Skeleton(width: (height - 24).clamp(40, 84), height: height - 24, radius: Radii.md),
          const SizedBox(width: Space.md),
          Expanded(
            child: ClipRect(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const FractionallySizedBox(widthFactor: 0.8, child: Skeleton(height: 14)),
                  const SizedBox(height: 8),
                  const FractionallySizedBox(widthFactor: 0.5, child: Skeleton(height: 11)),
                  if (height >= 100) ...const [SizedBox(height: 8), FractionallySizedBox(widthFactor: 0.95, child: Skeleton(height: 11))],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class SkeletonList extends StatelessWidget {
  const SkeletonList({super.key, this.count = 4, this.height = 110, this.padding = const EdgeInsets.all(Space.page)});
  final int count;
  final double height;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: padding,
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      itemCount: count,
      separatorBuilder: (_, __) => const SizedBox(height: Space.md),
      itemBuilder: (_, __) => SkeletonCard(height: height),
    );
  }
}
