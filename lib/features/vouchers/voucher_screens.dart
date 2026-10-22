import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/states.dart';
import '../../shared/models/loyalty.dart';
import '../../shared/repositories/customer_repository.dart';
import '../auth/session_controller.dart';
import '../customer/customer_providers.dart';

class VouchersScreen extends ConsumerStatefulWidget {
  const VouchersScreen({super.key});
  @override
  ConsumerState<VouchersScreen> createState() => _VouchersScreenState();
}

class _VouchersScreenState extends ConsumerState<VouchersScreen> {
  int _tab = 0; // 0 active, 1 used/expired

  @override
  Widget build(BuildContext context) {
    registerCustomerPrivateProviders();
    final v = ref.watch(customerVouchersProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Vouchers & scratch cards')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.md),
            child: SegmentedButton<int>(
              segments: const [ButtonSegment(value: 0, label: Text('Active')), ButtonSegment(value: 1, label: Text('Used & expired'))],
              selected: {_tab},
              onSelectionChanged: (s) => setState(() => _tab = s.first),
              style: SegmentedButton.styleFrom(selectedBackgroundColor: AppColors.slate900, selectedForegroundColor: Colors.white, side: const BorderSide(color: AppColors.slate200)),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: AppColors.blue,
              onRefresh: () => ref.refresh(customerVouchersProvider.future).catchError((_) => <VoucherAssignment>[]),
              child: v.when(
                loading: () => const SkeletonList(count: 3, height: 150),
                error: (e, _) => ListView(children: [ErrorState(error: e, onRetry: () => ref.invalidate(customerVouchersProvider))]),
                data: (all) {
                  final list = all.where((x) => _tab == 0 ? x.isPending : !x.isPending).toList();
                  if (list.isEmpty) {
                    return ListView(children: [
                      EmptyState(icon: _tab == 0 ? LucideIcons.ticket : LucideIcons.history, title: _tab == 0 ? 'No active vouchers' : 'Nothing here yet', message: _tab == 0 ? 'Shops send vouchers and scratch cards to their members. Keep visiting!' : 'Used and expired vouchers show up here.'),
                    ]);
                  }
                  return ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.xxl),
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const SizedBox(height: Space.md),
                    itemBuilder: (_, i) => VoucherCard(v: list[i]),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class VoucherCard extends StatelessWidget {
  const VoucherCard({super.key, required this.v});
  final VoucherAssignment v;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final dim = !v.isPending;
    final gradient = v.isScratch
        ? const LinearGradient(colors: [Color(0xFF7C3AED), Color(0xFFDB2777)], begin: Alignment.topLeft, end: Alignment.bottomRight)
        : const LinearGradient(colors: [Color(0xFFE11D48), Color(0xFFF97316)], begin: Alignment.topLeft, end: Alignment.bottomRight);
    return Opacity(
      opacity: dim ? 0.6 : 1,
      child: SurfaceCard(
        padding: EdgeInsets.zero,
        onTap: () => context.push('/me/vouchers/${v.id}'),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Radii.lg),
          child: Row(
            children: [
              Container(
                width: 104,
                height: 128,
                decoration: BoxDecoration(gradient: dim ? null : gradient, color: dim ? AppColors.slate300 : null),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(v.isScratch ? LucideIcons.sparkles : LucideIcons.ticket, color: Colors.white, size: 26),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(v.isScratch && v.isPending ? 'Scratch\nto reveal' : v.headline('₹'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13, height: 1.2), maxLines: 2, overflow: TextOverflow.ellipsis),
                  ),
                ]),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(Space.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(children: [
                        Avatar(url: v.businessLogo, name: v.businessName, size: 20, radius: 6),
                        const SizedBox(width: 6),
                        Expanded(child: Text(v.businessName ?? 'YanoClub shop', style: t.bodySmall?.copyWith(color: AppColors.slate500), maxLines: 1, overflow: TextOverflow.ellipsis)),
                      ]),
                      const SizedBox(height: 4),
                      Text(v.isScratch && v.isPending ? 'Scratch card' : v.title, style: t.titleSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 6),
                      Pill(
                        v.isClaimed ? 'Used ${v.claimedAt ?? ''}' : (v.isExpired ? 'Expired' : (v.expiryDate != null ? 'Valid till ${v.expiryDate}' : 'No expiry')),
                        color: v.isPending ? AppColors.successSoft : AppColors.slate100,
                        textColor: v.isPending ? AppColors.success : AppColors.slate500,
                        icon: v.isPending ? LucideIcons.clock : LucideIcons.circleX,
                        small: true,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Detail with scratch-to-reveal ───────────────────────────────────────────

class VoucherDetailScreen extends ConsumerStatefulWidget {
  const VoucherDetailScreen({super.key, required this.assignmentId});
  final int assignmentId;
  @override
  ConsumerState<VoucherDetailScreen> createState() => _VoucherDetailScreenState();
}

class _VoucherDetailScreenState extends ConsumerState<VoucherDetailScreen> {
  RevealedVoucher? _revealed;
  bool _revealing = false;
  String? _error;
  bool _scratchDone = false;

  Future<void> _reveal() async {
    if (_revealing || _revealed != null) return;
    setState(() { _revealing = true; _error = null; });
    try {
      final r = await ref.read(customerRepositoryProvider).reveal(widget.assignmentId);
      Haptics.success();
      // Revealed by the server: for a scratch card reached through "Try again"
      // the foil is gone too, so the code must show.
      setState(() { _revealed = r; _scratchDone = true; });
      // The server has now marked it claimed: refresh the cached list so the
      // wallet, counts and a return to this screen all show the real state.
      ref.invalidate(customerVouchersProvider);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
      // State changed server-side (claimed/expired): refresh the list.
      ref.invalidate(customerVouchersProvider);
    } finally {
      if (mounted) setState(() => _revealing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    registerCustomerPrivateProviders();
    final vouchers = ref.watch(customerVouchersProvider);
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Voucher')),
      body: vouchers.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(customerVouchersProvider)),
        data: (all) {
          final v = all.where((x) => x.id == widget.assignmentId).firstOrNull;
          if (v == null) return const EmptyState(icon: LucideIcons.ticket, title: 'Voucher not found');
          final code = _revealed?.code ?? v.code; // claimed vouchers already carry the code
          final canReveal = v.isPending;
          final showScratch = v.isScratch && canReveal && !_scratchDone;

          return ListView(
            padding: const EdgeInsets.all(Space.page),
            children: [
              Row(children: [
                Avatar(url: v.businessLogo, name: v.businessName, size: 40),
                const SizedBox(width: Space.md),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(v.businessName ?? 'YanoClub shop', style: t.titleSmall),
                  Text(v.isScratch ? 'Scratch card' : 'Gift voucher', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
                ])),
                if (v.businessId != null) TextButton(onPressed: () => context.push('/shops/${v.businessId}'), child: const Text('Shop')),
              ]),
              const SizedBox(height: Space.lg),

              // The card
              AspectRatio(
                aspectRatio: 1.55,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _RewardFace(v: v, revealed: _revealed, muted: !v.isPending),
                    if (showScratch)
                      ScratchOverlay(
                        onThresholdReached: () async {
                          await _reveal();
                          if (mounted && _revealed != null) setState(() => _scratchDone = true);
                        },
                        revealing: _revealing,
                      ),
                  ],
                ),
              ),
              if (_error != null) Padding(padding: const EdgeInsets.only(top: Space.md), child: InlineError(error: ApiException(_error!))),
              const SizedBox(height: Space.lg),

              if (!v.isScratch && canReveal && _revealed == null)
                GradientButton(label: 'Show voucher code', icon: LucideIcons.eye, loading: _revealing, onPressed: _reveal),
              // A scratch that reached the threshold but whose request failed
              // (timeout, server error) can be retried without re-scratching.
              if (v.isScratch && canReveal && _revealed == null && _error != null)
                GradientButton(label: 'Try again', icon: LucideIcons.refreshCw, loading: _revealing, onPressed: _reveal),

              if (code != null && (!v.isScratch || _scratchDone || v.isClaimed)) ...[
                SurfaceCard(
                  child: Column(children: [
                    Text('Voucher code', style: t.labelMedium?.copyWith(color: AppColors.slate500)),
                    const SizedBox(height: 4),
                    InkWell(
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: code));
                        showToast(context, 'Code copied');
                      },
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Text(code, style: t.headlineSmall?.copyWith(letterSpacing: 2, color: AppColors.blueDeep)),
                        const SizedBox(width: 8),
                        const Icon(LucideIcons.copy, size: 18, color: AppColors.slate400),
                      ]),
                    ),
                    const SizedBox(height: Space.md),
                    QrImageView(data: v.uniqueId, size: 150, backgroundColor: Colors.white),
                    const SizedBox(height: 6),
                    Text(v.uniqueId, style: t.labelMedium?.copyWith(color: AppColors.slate500, letterSpacing: 1)),
                    const SizedBox(height: 4),
                    Text('Show this ID at the counter to redeem', style: t.bodySmall?.copyWith(color: AppColors.slate400)),
                  ]),
                ),
                const SizedBox(height: Space.lg),
              ],

              if (v.description != null && v.description!.isNotEmpty) ...[
                Text('Details', style: t.titleMedium),
                const SizedBox(height: Space.sm),
                Text(v.description!, style: t.bodyMedium?.copyWith(color: AppColors.slate600)),
                const SizedBox(height: Space.lg),
              ],
              Text('Validity', style: t.titleMedium),
              const SizedBox(height: Space.sm),
              Text(v.isClaimed ? 'Used on ${v.claimedAt ?? '—'}' : (v.isExpired ? 'Expired on ${v.expiryDate ?? '—'}' : (v.expiryDate != null ? 'Valid until ${v.expiryDate}' : 'No expiry date')), style: t.bodyMedium?.copyWith(color: AppColors.slate600)),
              if (v.terms.isNotEmpty) ...[
                const SizedBox(height: Space.lg),
                Text('Terms', style: t.titleMedium),
                const SizedBox(height: Space.sm),
                for (final term in v.terms) Padding(padding: const EdgeInsets.only(bottom: 4), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('•  ', style: TextStyle(color: AppColors.slate400)), Expanded(child: Text(term, style: t.bodySmall?.copyWith(color: AppColors.slate600)))])),
              ],
              const SizedBox(height: Space.xxl),
            ],
          );
        },
      ),
    );
  }
}

class _RewardFace extends StatelessWidget {
  const _RewardFace({required this.v, required this.revealed, required this.muted});
  final VoucherAssignment v;
  final RevealedVoucher? revealed;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final headline = v.headline('₹');
    return Container(
      decoration: BoxDecoration(
        gradient: muted ? null : (v.isScratch ? const LinearGradient(colors: [Color(0xFF7C3AED), Color(0xFFDB2777)], begin: Alignment.topLeft, end: Alignment.bottomRight) : const LinearGradient(colors: [Color(0xFFE11D48), Color(0xFFF97316)], begin: Alignment.topLeft, end: Alignment.bottomRight)),
        color: muted ? AppColors.slate300 : null,
        borderRadius: BorderRadius.circular(Radii.xl),
      ),
      padding: const EdgeInsets.all(Space.xl),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const YanoLogo(height: 18, white: true),
            const Spacer(),
            Icon(v.isScratch ? LucideIcons.sparkles : LucideIcons.ticket, color: Colors.white70, size: 20),
          ]),
          const Spacer(),
          Text(headline, style: t.displaySmall?.copyWith(color: Colors.white, fontSize: 36)),
          const SizedBox(height: 4),
          Text(v.offerText2 ?? v.title, style: t.titleSmall?.copyWith(color: Colors.white.withValues(alpha: 0.9)), maxLines: 2, overflow: TextOverflow.ellipsis),
          const Spacer(),
          Text(v.businessName ?? '', style: t.bodySmall?.copyWith(color: Colors.white70)),
        ],
      ),
    );
  }
}

/// Finger-scratchable foil. Reveal is only confirmed by the server call made
/// once enough has been scratched; the reward underneath is the real one.
class ScratchOverlay extends StatefulWidget {
  const ScratchOverlay({super.key, required this.onThresholdReached, this.revealing = false, this.threshold = 0.45});
  final Future<void> Function() onThresholdReached;
  final bool revealing;
  final double threshold;

  @override
  State<ScratchOverlay> createState() => _ScratchOverlayState();
}

class _ScratchOverlayState extends State<ScratchOverlay> with SingleTickerProviderStateMixin {
  final List<Offset?> _points = [];
  Size _size = Size.zero;
  bool _fired = false;
  late final AnimationController _fade = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
  static const _grid = 14;
  final Set<int> _cells = {};

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  void _add(Offset p) {
    _points.add(p);
    if (_size != Size.zero) {
      final cx = (p.dx / _size.width * _grid).floor().clamp(0, _grid - 1);
      final cy = (p.dy / _size.height * _grid).floor().clamp(0, _grid - 1);
      _cells.add(cy * _grid + cx);
    }
    setState(() {});
    final fraction = _cells.length / (_grid * _grid);
    if (!_fired && fraction >= widget.threshold) {
      _fired = true;
      Haptics.medium();
      widget.onThresholdReached().then((_) {
        if (mounted) _fade.forward();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (_, c) {
      _size = Size(c.maxWidth, c.maxHeight);
      return FadeTransition(
        opacity: Tween(begin: 1.0, end: 0.0).animate(_fade),
        child: GestureDetector(
          onPanStart: (d) => _add(d.localPosition),
          onPanUpdate: (d) => _add(d.localPosition),
          onPanEnd: (_) => setState(() => _points.add(null)),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Radii.xl),
            child: CustomPaint(
              painter: _FoilPainter(points: List.of(_points), stroke: _size.shortestSide * 0.16),
              child: Center(
                child: widget.revealing
                    ? const CircularProgressIndicator(color: Colors.white)
                    : Column(mainAxisSize: MainAxisSize.min, children: const [
                        Icon(LucideIcons.hash, color: Colors.white70, size: 28),
                        SizedBox(height: 6),
                        Text('Scratch to reveal', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16, letterSpacing: 0.5)),
                      ]),
              ),
            ),
          ),
        ),
      );
    });
  }
}

class _FoilPainter extends CustomPainter {
  _FoilPainter({required this.points, required this.stroke});
  final List<Offset?> points;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.saveLayer(rect, Paint());
    canvas.drawRect(rect, Paint()..shader = const LinearGradient(colors: [Color(0xFF94A3B8), Color(0xFFCBD5E1), Color(0xFF64748B)], begin: Alignment.topLeft, end: Alignment.bottomRight).createShader(rect));
    // subtle sparkle texture
    final dot = Paint()..color = Colors.white.withValues(alpha: 0.18);
    for (var x = 8.0; x < size.width; x += 22) {
      for (var y = 8.0; y < size.height; y += 22) {
        canvas.drawCircle(Offset(x + (y % 44 == 0 ? 6 : 0), y), 1.6, dot);
      }
    }
    final eraser = Paint()
      ..blendMode = BlendMode.clear
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = stroke
      ..style = PaintingStyle.stroke;
    final path = ui.Path();
    Offset? prev;
    for (final p in points) {
      if (p == null) {
        prev = null;
        continue;
      }
      if (prev == null) {
        path.moveTo(p.dx, p.dy);
        canvas.drawCircle(p, stroke / 2, Paint()..blendMode = BlendMode.clear);
      } else {
        path.lineTo(p.dx, p.dy);
      }
      prev = p;
    }
    canvas.drawPath(path, eraser);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _FoilPainter old) => old.points.length != points.length;
}
