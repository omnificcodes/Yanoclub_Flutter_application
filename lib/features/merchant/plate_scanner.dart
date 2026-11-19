import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';

/// Camera reading of a vehicle registration plate for the "Vehicle number" sale
/// field (car wash / automotive shops). Text recognition runs on the phone
/// (Google ML Kit); no photo leaves the device.
///
/// Not offered on the web build: ML Kit has no web implementation.
bool get plateScannerSupported => !kIsWeb;

/// Opens the live scanner and returns the plate the cashier accepted
/// ("KL 07 AB 1234"), or null when they closed it.
Future<String?> showPlateScanner(BuildContext context) {
  return Navigator.of(context, rootNavigator: true).push<String>(
    MaterialPageRoute(fullscreenDialog: true, builder: (_) => const PlateScanPage()),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Reading a plate out of OCR text
// ─────────────────────────────────────────────────────────────────────────────

/// Finds Indian registration numbers in recognised text.
///
/// Handles the usual OCR slips by position: a plate's structure says which
/// characters must be letters and which digits, so an "O" read where a digit
/// belongs becomes "0", an "8" where a letter belongs becomes "B", and so on.
/// A state code that does not exist, or more than two repairs, is rejected so
/// that random words never pass as plates.
class PlateReader {
  PlateReader._();

  /// Two-letter codes of Indian states and union territories, old and new.
  static const states = {
    'AN', 'AP', 'AR', 'AS', 'BR', 'CG', 'CH', 'DD', 'DL', 'DN', 'GA', 'GJ', 'HP', 'HR', 'JH', 'JK', 'KA', 'KL', 'LA', 'LD', //
    'MH', 'ML', 'MN', 'MP', 'MZ', 'NL', 'OD', 'OR', 'PB', 'PY', 'RJ', 'SK', 'TN', 'TR', 'TS', 'TG', 'UK', 'UA', 'UP', 'WB',
  };

  static const _toLetter = {'0': 'O', '1': 'I', '2': 'Z', '5': 'S', '6': 'G', '8': 'B', '4': 'A'};
  static const _toDigit = {'O': '0', 'D': '0', 'Q': '0', 'I': '1', 'L': '1', 'Z': '2', 'S': '5', 'B': '8', 'G': '6', 'T': '7'};

  // Loose Bharat-series shape (letters and digits may be swapped by OCR); groups are repaired afterwards.
  // The standard shape is split by hand in [_parse], since its group lengths vary.
  static final _bharat = RegExp(r'^([A-Z0-9]{2})(BH)([A-Z0-9]{4})([A-Z0-9]{1,2})$');

  /// The best plate in [text] ("KL 07 AB 1234"), or null when none reads cleanly.
  static String? read(String text) => candidates(text).firstOrNull?.plate;

  /// Every plate found in [text], best first.
  static List<PlateCandidate> candidates(String text) {
    final lines = text.split(RegExp(r'[\r\n]+')).map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    final chunks = <String>[
      ...lines,
      // Two-row plates: "KL 07" over "AB 1234".
      for (var i = 0; i + 1 < lines.length; i++) '${lines[i]} ${lines[i + 1]}',
    ];
    final best = <String, PlateCandidate>{};
    void keep(PlateCandidate c) {
      final prev = best[c.plate];
      if (prev == null || c.repairs < prev.repairs) best[c.plate] = c;
    }
    for (final chunk in chunks) {
      final whole = _compact(chunk);
      if (whole == null) continue;
      // The whole chunk first: "KL 07 A8 1234" is one plate with a slip, not "KL 07 A 8123" plus noise.
      final full = _parse(whole);
      if (full != null) {
        keep(full);
        continue;
      }
      // Otherwise the plate sits inside other text ("POPULAR MOTORS KL 58 R 9900"): slide a window over it.
      for (var len = 10; len >= 7; len--) {
        if (whole.length <= len) continue;
        for (var i = 0; i + len <= whole.length; i++) {
          final c = _parse(whole.substring(i, i + len));
          if (c != null) keep(c);
        }
      }
    }
    final out = best.values.toList()..sort((a, b) => a.repairs != b.repairs ? a.repairs.compareTo(b.repairs) : b.plate.length.compareTo(a.plate.length));
    return out;
  }

  /// The chunk as plate characters only, minus the "IND" strip printed on the left of a plate.
  static String? _compact(String chunk) {
    var s = chunk.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]+'), '');
    if (s.startsWith('IND') && s.length > 11) s = s.substring(3);
    return s.length < 7 ? null : s;
  }

  static PlateCandidate? _parse(String s) {
    if (s.length < 7 || s.length > 11) return null;
    PlateCandidate? best;
    void consider(PlateCandidate? c) {
      if (c != null && (best == null || c.repairs < best!.repairs)) best = c;
    }
    final bh = _bharat.firstMatch(s);
    if (bh != null) consider(_repair([bh[1]!, bh[2]!, bh[3]!, bh[4]!], const ['d', 'l', 'd', 'l'], bharat: true));
    // The standard shape can split the same string several ways (e.g. "KL7A1234" vs
    // "KL7AI234"); try each series length and keep the cleanest.
    for (var digits = 1; digits <= 2; digits++) {
      for (var series = 1; series <= 3; series++) {
        if (2 + digits + series + 4 != s.length) continue;
        final g = [s.substring(0, 2), s.substring(2, 2 + digits), s.substring(2 + digits, 2 + digits + series), s.substring(2 + digits + series)];
        consider(_repair(g, const ['l', 'd', 'l', 'd']));
      }
    }
    return best;
  }

  /// Repairs each group to its expected class ('l' letters, 'd' digits); null when
  /// a character cannot be repaired, the state code is unknown or too much was changed.
  static PlateCandidate? _repair(List<String> groups, List<String> classes, {bool bharat = false}) {
    var repairs = 0;
    final fixed = <String>[];
    for (var i = 0; i < groups.length; i++) {
      final buf = StringBuffer();
      for (final ch in groups[i].split('')) {
        final isDigit = ch.codeUnitAt(0) >= 48 && ch.codeUnitAt(0) <= 57;
        if (classes[i] == 'd') {
          if (isDigit) {
            buf.write(ch);
          } else if (_toDigit.containsKey(ch)) {
            buf.write(_toDigit[ch]);
            repairs++;
          } else {
            return null;
          }
        } else {
          if (!isDigit) {
            buf.write(ch);
          } else if (_toLetter.containsKey(ch)) {
            buf.write(_toLetter[ch]);
            repairs++;
          } else {
            return null;
          }
        }
      }
      fixed.add(buf.toString());
    }
    if (repairs > 2) return null;
    if (bharat) {
      if (fixed[1] != 'BH') return null;
    } else {
      if (!states.contains(fixed[0])) return null;
      // "00" is never a district code.
      if (int.tryParse(fixed[1]) == 0) return null;
    }
    return PlateCandidate(plate: fixed.join(' '), repairs: repairs);
  }
}

class PlateCandidate {
  const PlateCandidate({required this.plate, required this.repairs});

  /// Spaced form: "KL 07 AB 1234".
  final String plate;

  /// How many OCR slips were corrected to reach it (0 = read exactly as printed).
  final int repairs;

  @override
  String toString() => '$plate ($repairs)';
}

// ─────────────────────────────────────────────────────────────────────────────
// Live camera page
// ─────────────────────────────────────────────────────────────────────────────

class PlateScanPage extends StatefulWidget {
  const PlateScanPage({super.key});

  @override
  State<PlateScanPage> createState() => _PlateScanPageState();
}

class _PlateScanPageState extends State<PlateScanPage> with WidgetsBindingObserver {
  CameraController? _camera;
  CameraDescription? _lens;
  final _recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  bool _recognising = false;
  bool _torch = false;
  bool _capturing = false;
  bool _closing = false;
  String? _error;
  DateTime _lastFrame = DateTime.fromMillisecondsSinceEpoch(0);

  /// How many recent frames agreed on each plate.
  final Map<String, int> _seen = {};
  String? _candidate;

  /// Frames in a row a plate must be read before it is accepted by itself.
  static const _autoAcceptAfter = 3;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stop();
    _recognizer.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      _stop();
    } else if (state == AppLifecycleState.resumed && _camera == null) {
      _start();
    }
  }

  Future<void> _start() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) throw CameraException('noCamera', 'This device has no camera.');
      final lens = cameras.where((c) => c.lensDirection == CameraLensDirection.back).firstOrNull ?? cameras.first;
      final camera = CameraController(
        lens,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: defaultTargetPlatform == TargetPlatform.android ? ImageFormatGroup.nv21 : ImageFormatGroup.bgra8888,
      );
      await camera.initialize();
      if (!mounted) {
        await camera.dispose();
        return;
      }
      _lens = lens;
      _camera = camera;
      await camera.startImageStream(_onFrame);
      setState(() => _error = null);
    } on CameraException catch (e) {
      if (!mounted) return;
      setState(() => _error = _describe(e));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Camera unavailable: $e');
    }
  }

  Future<void> _stop() async {
    final camera = _camera;
    _camera = null;
    if (camera == null) return;
    try {
      if (camera.value.isStreamingImages) await camera.stopImageStream();
    } catch (_) {}
    await camera.dispose();
  }

  String _describe(CameraException e) => switch (e.code) {
        'CameraAccessDenied' || 'CameraAccessDeniedWithoutPrompt' || 'CameraAccessRestricted' => 'Camera permission is needed to read number plates. Allow it in your phone\'s Settings for YanoClub.',
        'noCamera' => 'This device has no camera.',
        _ => 'Camera unavailable: ${e.description ?? e.code}',
      };

  // ── Recognition ───────────────────────────────────────────────────────────

  Future<void> _onFrame(CameraImage image) async {
    if (_recognising || _closing || _capturing) return;
    final now = DateTime.now();
    if (now.difference(_lastFrame) < const Duration(milliseconds: 350)) return;
    _lastFrame = now;
    final input = _inputImage(image);
    if (input == null) return;
    _recognising = true;
    try {
      final result = await _recognizer.processImage(input);
      _tally(PlateReader.candidates(result.text));
    } catch (_) {
      // A bad frame is simply skipped.
    } finally {
      _recognising = false;
    }
  }

  /// A stream frame as ML Kit wants it, rotated to how the phone is held.
  InputImage? _inputImage(CameraImage image) {
    final camera = _camera;
    final lens = _lens;
    if (camera == null || lens == null) return null;
    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (format == null || image.planes.length != 1) return null;
    InputImageRotation? rotation;
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      rotation = InputImageRotationValue.fromRawValue(lens.sensorOrientation);
    } else {
      final device = switch (camera.value.deviceOrientation) {
        DeviceOrientation.portraitUp => 0,
        DeviceOrientation.landscapeLeft => 90,
        DeviceOrientation.portraitDown => 180,
        DeviceOrientation.landscapeRight => 270,
      };
      final compensated = lens.lensDirection == CameraLensDirection.front ? (lens.sensorOrientation + device) % 360 : (lens.sensorOrientation - device + 360) % 360;
      rotation = InputImageRotationValue.fromRawValue(compensated);
    }
    if (rotation == null) return null;
    final plane = image.planes.first;
    return InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(size: Size(image.width.toDouble(), image.height.toDouble()), rotation: rotation, format: format, bytesPerRow: plane.bytesPerRow),
    );
  }

  void _tally(List<PlateCandidate> found) {
    if (!mounted || _closing) return;
    if (found.isEmpty) {
      // Nothing this frame: let a stale reading fade after a few empty frames.
      for (final k in _seen.keys.toList()) {
        _seen[k] = _seen[k]! - 1;
        if (_seen[k]! <= 0) _seen.remove(k);
      }
      if (_candidate != null && !_seen.containsKey(_candidate)) setState(() => _candidate = null);
      return;
    }
    final top = found.first.plate;
    _seen[top] = (_seen[top] ?? 0) + 2;
    final leader = _seen.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    if (leader != _candidate) {
      Haptics.select();
      setState(() => _candidate = leader);
    }
    if (_seen[leader]! >= _autoAcceptAfter * 2 && found.first.repairs == 0) _accept(leader);
  }

  Future<void> _accept(String plate) async {
    if (_closing || !mounted) return;
    _closing = true;
    Haptics.success();
    setState(() {});
    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (mounted) Navigator.of(context).pop(plate);
  }

  /// Shutter: a full-resolution still read once, for plates too small or dim for the live stream.
  Future<void> _capture() async {
    final camera = _camera;
    if (camera == null || _capturing || _closing) return;
    setState(() => _capturing = true);
    try {
      if (camera.value.isStreamingImages) await camera.stopImageStream();
      final file = await camera.takePicture();
      final result = await _recognizer.processImage(InputImage.fromFilePath(file.path));
      final found = PlateReader.candidates(result.text);
      if (found.isEmpty) {
        Haptics.medium();
        if (mounted) showToast(context, 'No number plate found. Move closer and try again.', error: true);
      } else {
        _seen[found.first.plate] = _autoAcceptAfter * 2;
        if (mounted) setState(() => _candidate = found.first.plate);
      }
    } catch (e) {
      if (mounted) showToast(context, 'Could not take the photo. Try again.', error: true);
    } finally {
      if (mounted && _camera != null && !_camera!.value.isStreamingImages && !_closing) {
        try {
          await _camera!.startImageStream(_onFrame);
        } catch (_) {}
      }
      if (mounted) setState(() => _capturing = false);
    }
  }

  Future<void> _toggleTorch() async {
    final camera = _camera;
    if (camera == null) return;
    try {
      await camera.setFlashMode(_torch ? FlashMode.off : FlashMode.torch);
      setState(() => _torch = !_torch);
    } on CameraException {
      if (mounted) showToast(context, 'This camera has no torch.', error: true);
    }
  }

  // ── UI ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final camera = _camera;
    final candidate = _candidate;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (camera != null && camera.value.isInitialized) _Preview(camera: camera),
          if (_error != null)
            Align(
              alignment: const Alignment(0, -0.2),
              child: Padding(
                padding: const EdgeInsets.all(Space.xxl),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(LucideIcons.cameraOff, color: Colors.white54, size: 40),
                  const SizedBox(height: Space.md),
                  Text(_error!, textAlign: TextAlign.center, style: t.bodyMedium?.copyWith(color: Colors.white)),
                  const SizedBox(height: Space.lg),
                  OutlinedButton(
                    onPressed: () { setState(() => _error = null); _start(); },
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white54), shape: const StadiumBorder()),
                    child: const Text('Try again'),
                  ),
                ]),
              ),
            )
          else if (camera == null)
            const Center(child: CircularProgressIndicator(color: Colors.white)),
          if (_error == null) IgnorePointer(child: CustomPaint(painter: _PlateWindowPainter(locked: _closing, found: candidate != null))),
          SafeArea(
            child: Column(children: [
              Row(children: [
                IconButton(icon: const Icon(LucideIcons.x, color: Colors.white), tooltip: 'Close', onPressed: () => Navigator.of(context).pop()),
                const Spacer(),
                if (camera != null)
                  IconButton(
                    icon: Icon(_torch ? LucideIcons.flashlightOff : LucideIcons.flashlight, color: Colors.white),
                    tooltip: _torch ? 'Torch off' : 'Torch on',
                    onPressed: _toggleTorch,
                  ),
              ]),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.xxl, 0, Space.xxl, Space.lg),
                child: Column(children: [
                  if (_error == null) ...[
                    Text(
                      _closing ? 'Got it' : (candidate == null ? 'Point at the number plate' : 'Is this right?'),
                      style: t.titleMedium?.copyWith(color: Colors.white),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      candidate == null ? 'It reads by itself. Keep the plate inside the frame, or tap the button to take a photo.' : 'Hold still a moment to confirm, or tap Use.',
                      style: t.bodySmall?.copyWith(color: Colors.white60),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: Space.lg),
                  ],
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: candidate == null
                        ? const SizedBox(height: 56)
                        : _PlateChip(key: ValueKey(candidate), plate: candidate, locked: _closing),
                  ),
                  const SizedBox(height: Space.lg),
                  if (_error == null)
                    Row(children: [
                      Expanded(
                        child: candidate == null
                            ? Center(child: _Shutter(busy: _capturing, onTap: _capture))
                            : GradientButton(
                                key: const ValueKey('plate-use'),
                                label: 'Use $candidate',
                                icon: LucideIcons.check,
                                gradient: AppColors.greenGradient,
                                onPressed: _closing ? null : () => _accept(candidate),
                              ),
                      ),
                    ]),
                  if (candidate != null && !_closing)
                    TextButton(
                      onPressed: () => setState(() { _seen.clear(); _candidate = null; }),
                      style: TextButton.styleFrom(foregroundColor: Colors.white70),
                      child: const Text('Not this one, read again'),
                    ),
                ]),
              ),
            ]),
          ),
        ],
      ),
    );
  }
}

/// The preview cropped to fill the screen without stretching.
class _Preview extends StatelessWidget {
  const _Preview({required this.camera});
  final CameraController camera;

  @override
  Widget build(BuildContext context) {
    final size = camera.value.previewSize;
    if (size == null) return CameraPreview(camera);
    // previewSize is reported landscape; swap for a portrait screen.
    final portrait = MediaQuery.orientationOf(context) == Orientation.portrait;
    final w = portrait ? size.height : size.width;
    final h = portrait ? size.width : size.height;
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(width: w, height: h, child: CameraPreview(camera)),
      ),
    );
  }
}

/// The recognised plate, drawn like a plate.
class _PlateChip extends StatelessWidget {
  const _PlateChip({super.key, required this.plate, required this.locked});
  final String plate;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Number plate $plate',
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        decoration: BoxDecoration(
          color: locked ? AppColors.successSoft : Colors.white,
          borderRadius: BorderRadius.circular(Radii.sm),
          border: Border.all(color: locked ? AppColors.success : AppColors.slate900, width: 2),
          boxShadow: Shadows.floating,
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (locked) ...[const Icon(LucideIcons.circleCheck, color: AppColors.success, size: 22), const SizedBox(width: 10)],
          Text(plate, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 2, color: AppColors.slate900, fontFeatures: [FontFeature.tabularFigures()])),
        ]),
      ),
    );
  }
}

class _Shutter extends StatelessWidget {
  const _Shutter({required this.busy, required this.onTap});
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Take a photo of the plate',
      child: GestureDetector(
        onTap: busy ? null : onTap,
        child: Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 4)),
          padding: const EdgeInsets.all(5),
          child: Container(
            decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
            child: busy
                ? const Padding(padding: EdgeInsets.all(18), child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.slate900))
                : const Icon(LucideIcons.camera, color: AppColors.slate900, size: 26),
          ),
        ),
      ),
    );
  }
}

/// Dims everything but a wide, plate-shaped window; corners turn green on a read.
class _PlateWindowPainter extends CustomPainter {
  const _PlateWindowPainter({required this.locked, required this.found});
  final bool locked;
  final bool found;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width * 0.86;
    final h = w / 3.1;
    final rect = Rect.fromCenter(center: Offset(size.width / 2, size.height * 0.4), width: w, height: h);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(18));
    final path = Path()..addRect(Offset.zero & size)..addRRect(rrect)..fillType = PathFillType.evenOdd;
    canvas.drawPath(path, Paint()..color = Colors.black.withValues(alpha: 0.55));
    final color = locked ? AppColors.success : (found ? AppColors.mint : Colors.white);
    final corner = Paint()..color = color..strokeWidth = 4..style = PaintingStyle.stroke..strokeCap = StrokeCap.round;
    const l = 26.0;
    for (final (dx, dy) in [(1, 1), (-1, 1), (1, -1), (-1, -1)]) {
      final x = dx == 1 ? rect.left : rect.right;
      final y = dy == 1 ? rect.top : rect.bottom;
      canvas.drawLine(Offset(x, y + dy * 18), Offset(x, y + dy * (18 + l)), corner);
      canvas.drawLine(Offset(x + dx * 18, y), Offset(x + dx * (18 + l), y), corner);
    }
  }

  @override
  bool shouldRepaint(covariant _PlateWindowPainter old) => old.locked != locked || old.found != found;
}
