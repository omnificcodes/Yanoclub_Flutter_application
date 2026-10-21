import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../shared/repositories/merchant_repository.dart';
import '../auth/session_controller.dart';
import 'merchant_providers.dart';

/// Recognised payloads:
///  - `YC1.<id>.<exp>.<sig>`  customer identity QR (verified server-side)
///  - `VA-XXXXXXXX`           voucher assignment id (redeemed from the customer page)
/// Anything else is rejected without being trusted.
class ScanScreen extends ConsumerStatefulWidget {
  const ScanScreen({super.key, this.returnResult = false});

  /// When true, pops with the resolved [PosCustomer] instead of navigating.
  final bool returnResult;

  @override
  ConsumerState<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends ConsumerState<ScanScreen> {
  final _controller = MobileScannerController(formats: const [BarcodeFormat.qrCode], detectionSpeed: DetectionSpeed.noDuplicates);
  bool _busy = false;
  String? _message;
  bool _torch = false;
  String? _last;
  DateTime? _lastAt;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture cap) async {
    if (_busy) return;
    final raw = cap.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
    if (raw == null) return;
    final now = DateTime.now();
    if (raw == _last && _lastAt != null && now.difference(_lastAt!) < const Duration(seconds: 3)) return;
    _last = raw;
    _lastAt = now;

    final value = raw.trim();
    if (value.startsWith('YC1.')) {
      await _resolveCustomer(value);
    } else if (RegExp(r'^VA-[A-Z0-9]{6,}$', caseSensitive: false).hasMatch(value)) {
      setState(() => _message = 'That is a voucher ID. Open the customer first, then redeem it from their rewards.');
      Haptics.medium();
    } else {
      setState(() => _message = 'Not a YanoClub customer code.');
      Haptics.medium();
    }
  }

  Future<void> _resolveCustomer(String token) async {
    setState(() { _busy = true; _message = null; });
    try {
      final c = await ref.read(merchantRepositoryProvider)!.resolveQr(token);
      ref.read(recentCustomersProvider.notifier).push(c);
      Haptics.success();
      if (!mounted) return;
      if (widget.returnResult) {
        context.pop<PosCustomer>(c);
      } else {
        context.pushReplacement('/merchant/customers/${c.id}');
      }
    } on ApiException catch (e) {
      setState(() => _message = e.message);
      Haptics.medium();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
            errorBuilder: (_, error) => Align(
              alignment: const Alignment(0, 0.55),
              child: Padding(
                padding: const EdgeInsets.all(Space.xxl),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(LucideIcons.camera, color: Colors.white54, size: 40),
                  const SizedBox(height: Space.md),
                  Text(
                    error.errorCode == MobileScannerErrorCode.permissionDenied ? 'Camera permission is needed to scan customer codes. Enable it in Settings.' : 'Camera unavailable: ${error.errorDetails?.message ?? error.errorCode.name}',
                    textAlign: TextAlign.center,
                    style: t.bodyMedium?.copyWith(color: Colors.white),
                  ),
                ]),
              ),
            ),
          ),
          // Dim + window
          IgnorePointer(child: CustomPaint(painter: _WindowPainter())),
          SafeArea(
            child: Column(
              children: [
                Row(children: [
                  IconButton(icon: const Icon(LucideIcons.x, color: Colors.white), onPressed: () => context.pop()),
                  const Spacer(),
                  IconButton(
                    icon: Icon(_torch ? LucideIcons.flashlightOff : LucideIcons.flashlight, color: Colors.white),
                    onPressed: () async {
                      await _controller.toggleTorch();
                      setState(() => _torch = !_torch);
                    },
                  ),
                ]),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.all(Space.xxl),
                  child: Column(children: [
                    Text(_busy ? 'Checking…' : 'Scan the customer\'s YanoClub QR', style: t.titleMedium?.copyWith(color: Colors.white), textAlign: TextAlign.center),
                    const SizedBox(height: 6),
                    Text('Found in the Rewards tab of their app.', style: t.bodySmall?.copyWith(color: Colors.white60), textAlign: TextAlign.center),
                    if (_message != null) ...[
                      const SizedBox(height: Space.md),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm),
                        decoration: BoxDecoration(color: AppColors.danger.withValues(alpha: 0.9), borderRadius: BorderRadius.circular(Radii.md)),
                        child: Text(_message!, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600), textAlign: TextAlign.center),
                      ),
                    ],
                    if (_busy) const Padding(padding: EdgeInsets.only(top: Space.md), child: CircularProgressIndicator(color: Colors.white)),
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

class _WindowPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final side = size.width * 0.7;
    final rect = Rect.fromCenter(center: Offset(size.width / 2, size.height / 2 - 40), width: side, height: side);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(24));
    final path = Path()..addRect(Offset.zero & size)..addRRect(rrect)..fillType = PathFillType.evenOdd;
    canvas.drawPath(path, Paint()..color = Colors.black.withValues(alpha: 0.55));
    final corner = Paint()..color = Colors.white..strokeWidth = 4..style = PaintingStyle.stroke..strokeCap = StrokeCap.round;
    const l = 28.0;
    for (final (dx, dy) in [(1, 1), (-1, 1), (1, -1), (-1, -1)]) {
      final x = dx == 1 ? rect.left : rect.right;
      final y = dy == 1 ? rect.top : rect.bottom;
      canvas.drawLine(Offset(x, y + dy * 24), Offset(x, y + dy * (24 + l)), corner);
      canvas.drawLine(Offset(x + dx * 24, y), Offset(x + dx * (24 + l), y), corner);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
