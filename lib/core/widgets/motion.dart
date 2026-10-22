import 'package:flutter/material.dart';

/// Entrance: fade + rise, staggered by [index]. Cheap, one controller each,
/// only runs once when the widget first appears.
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({super.key, required this.child, this.index = 0, this.delayPerItem = 45, this.offset = 18});
  final Widget child;
  final int index;
  final int delayPerItem;
  final double offset;

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn> with SingleTickerProviderStateMixin {
  // Stagger via an Interval on one controller: no timers, test-friendly.
  late final int _delay = (widget.index.clamp(0, 12)) * widget.delayPerItem;
  late final AnimationController _c = AnimationController(vsync: this, duration: Duration(milliseconds: 420 + _delay));
  late final Animation<double> _a = CurvedAnimation(parent: _c, curve: Interval(_delay / (420 + _delay), 1, curve: Curves.easeOutCubic));

  @override
  void initState() {
    super.initState();
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return widget.child;
    return AnimatedBuilder(
      animation: _a,
      builder: (_, child) => Opacity(
        opacity: _a.value,
        child: Transform.translate(offset: Offset(0, (1 - _a.value) * widget.offset), child: child),
      ),
      child: widget.child,
    );
  }
}

/// Tap feedback: scales down to 0.97 while pressed. Wrap anything tappable.
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child, this.onTap, this.scale = 0.97});
  final Widget child;
  final VoidCallback? onTap;
  final double scale;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    if (widget.onTap == null) return widget.child;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: MediaQuery.of(context).disableAnimations ? Duration.zero : const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Counts a number up on first build; the real value comes from the server.
class CountUp extends StatelessWidget {
  const CountUp({super.key, required this.value, required this.style, this.format});
  final num value;
  final TextStyle? style;
  final String Function(num)? format;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return Text(format?.call(value) ?? value.round().toString(), style: style);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.toDouble()),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutExpo,
      builder: (_, v, __) => Text(format?.call(v) ?? v.round().toString(), style: style),
    );
  }
}

/// Soft decorative glow blobs for hero backgrounds.
class GlowBlobs extends StatelessWidget {
  const GlowBlobs({super.key, this.color = Colors.white});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Stack(children: [
        Positioned(top: -60, right: -40, child: _blob(220, color.withValues(alpha: 0.18))),
        Positioned(top: 80, left: -70, child: _blob(180, color.withValues(alpha: 0.10))),
        Positioned(bottom: -90, right: 60, child: _blob(200, color.withValues(alpha: 0.12))),
      ]),
    );
  }

  Widget _blob(double size, Color c) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [c, c.withValues(alpha: 0)])),
      );
}
