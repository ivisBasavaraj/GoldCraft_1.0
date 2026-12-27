import 'dart:io';
import 'dart:ui' as ui;
import 'package:camera/camera.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:permission_handler/permission_handler.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/theme/colors.dart';

class OcrResult {
  final double valueGrams;
  final String reading;
  final double confidence;
  final String imagePath;
  const OcrResult({
    required this.valueGrams,
    required this.reading,
    required this.confidence,
    required this.imagePath,
  });
}

/// Single source of truth for the scan frame so the blur cut-out
/// and the border painter always line up.
Rect _targetRectFor(Size size) => Rect.fromCenter(
      center: Offset(size.width / 2, size.height * 0.42),
      width: size.width * 0.75,
      height: size.height * 0.18,
    );

const double _frameRadius = 10;

class ScaleCameraScreen extends ConsumerStatefulWidget {
  const ScaleCameraScreen({super.key});

  @override
  ConsumerState<ScaleCameraScreen> createState() => _ScaleCameraScreenState();
}

class _ScaleCameraScreenState extends ConsumerState<ScaleCameraScreen> {
  CameraController? _ctrl;
  bool _initialising = true;
  bool _scanning = false;
  bool _wakingUp = false;
  String? _error;
  OcrResult? _result;

  bool get _cameraReady => _ctrl != null && _ctrl!.value.isInitialized;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    setState(() {
      _initialising = true;
      _error = null;
    });
    try {
      final permission = await Permission.camera.request();
      if (!permission.isGranted) {
        setState(() {
          _error = permission.isPermanentlyDenied
              ? 'Camera permission is denied. Enable it in app settings.'
              : 'Camera permission is required to scan the scale.';
          _initialising = false;
        });
        return;
      }
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        setState(() {
          _error = 'No camera found on this device.';
          _initialising = false;
        });
        return;
      }
      final cam = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      _ctrl = CameraController(cam, ResolutionPreset.high, enableAudio: false);
      await _ctrl!.initialize();
      if (mounted) setState(() => _initialising = false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _initialising = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  Future<void> _capture() async {
    if (!_cameraReady || _scanning) return;
    setState(() {
      _scanning = true;
      _result = null;
      _error = null;
      _wakingUp = false;
    });

    try {
      final xFile = await _ctrl!.takePicture();

      final dio = ref.read(dioProvider);
      final ocrDio = Dio(dio.options.copyWith(
        connectTimeout: const Duration(seconds: 60),
        receiveTimeout: const Duration(seconds: 90),
        sendTimeout: const Duration(seconds: 60),
      ));
      ocrDio.interceptors.addAll(dio.interceptors);

      Future.delayed(const Duration(seconds: 5), () {
        if (mounted && _scanning) setState(() => _wakingUp = true);
      });

      final formData = FormData.fromMap({
        'image': await MultipartFile.fromFile(
          xFile.path,
          filename: xFile.name,
        ),
      });

      final res = await ocrDio.post('/ocr/read-scale', data: formData);
      final data = (res.data['data'] ?? res.data) as Map<String, dynamic>;
      final valueGrams = (data['valueGrams'] as num).toDouble();
      final evidencePath = await _stampEvidenceImage(
        xFile.path,
        valueGrams: valueGrams,
        capturedAt: DateTime.now(),
      );

      if (mounted) {
        setState(() {
          _result = OcrResult(
            valueGrams: valueGrams,
            reading: data['reading'] as String,
            confidence: (data['confidence'] as num).toDouble(),
            imagePath: evidencePath,
          );
          _scanning = false;
          _wakingUp = false;
        });
      }
    } on DioException catch (e) {
      if (mounted) {
        setState(() {
          final responseData = e.response?.data;
          final message =
              responseData is Map ? responseData['message'] as String? : null;
          _error = e.response?.statusCode == 422
              ? 'Could not read digits — try better lighting or angle'
              : message ?? 'OCR service is unavailable — tap Retry to try again';
          _scanning = false;
          _wakingUp = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Error: ${e.toString()}';
          _scanning = false;
          _wakingUp = false;
        });
      }
    }
  }

  /// Embeds the recognised live reading and local capture time in the evidence
  /// image. The backend separately records its own received-at timestamp.
  Future<String> _stampEvidenceImage(
    String imagePath, {
    required double valueGrams,
    required DateTime capturedAt,
  }) async {
    try {
      final bytes = await File(imagePath).readAsBytes();
      final image = img.decodeImage(bytes);
      if (image == null) return imagePath;

      String two(int value) => value.toString().padLeft(2, '0');
      final stamp =
          '${capturedAt.year}-${two(capturedAt.month)}-${two(capturedAt.day)} '
          '${two(capturedAt.hour)}:${two(capturedAt.minute)}:${two(capturedAt.second)}';
      final label = 'LIVE SCALE: ${valueGrams.toStringAsFixed(3)} g  |  $stamp';
      final barHeight = image.height < 800 ? 52 : 86;
      img.fillRect(
        image,
        x1: 0,
        y1: image.height - barHeight,
        x2: image.width - 1,
        y2: image.height - 1,
        color: img.ColorRgba8(0, 0, 0, 220),
      );
      img.drawString(
        image,
        label,
        font: image.height < 800 ? img.arial14 : img.arial24,
        x: 16,
        y: image.height - barHeight + (barHeight ~/ 3),
        color: img.ColorRgba8(255, 215, 90, 255),
      );
      await File(imagePath).writeAsBytes(img.encodeJpg(image, quality: 92));
    } catch (_) {
      // A valid original capture is still stronger evidence than losing it
      // because a device could not apply the visual stamp.
    }
    return imagePath;
  }

  void _confirm() {
    if (_result != null) Navigator.of(context).pop(_result);
  }

  void _retake() => setState(() {
        _result = null;
        _error = null;
      });

  /// Full-screen camera preview, cropped (not stretched) to fill the area.
  Widget _buildPreview() {
    final size = _ctrl!.value.previewSize!;
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          // previewSize is reported in landscape; swap for portrait.
          width: size.height,
          height: size.width,
          child: CameraPreview(_ctrl!),
        ),
      ),
    );
  }

  Widget _buildScanArea() {
    return LayoutBuilder(builder: (context, constraints) {
      final size = Size(constraints.maxWidth, constraints.maxHeight);
      final rect = _targetRectFor(size);

      return Stack(
        fit: StackFit.expand,
        children: [
          _buildPreview(),

          // Blur + dim everywhere EXCEPT inside the scan frame.
          ClipPath(
            clipper: _OutsideTargetClipper(rect),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: Container(color: Colors.black.withValues(alpha: 0.30)),
            ),
          ),

          // Frame border + corner brackets (no fill, box stays clear).
          IgnorePointer(
            child: CustomPaint(painter: _FramePainter(rect)),
          ),

          // Hint above the frame.
          Positioned(
            left: 0,
            right: 0,
            top: rect.top - 40,
            child: const IgnorePointer(
              child: Text(
                'Place the scale display inside the frame',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  shadows: [Shadow(color: Colors.black54, blurRadius: 6)],
                ),
              ),
            ),
          ),

          if (_scanning)
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(
                      color: GoldCraftColors.jewelryGold),
                  if (_wakingUp) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'Processing image...\nThis may take a few seconds',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Scan Weight Scale'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: _initialising
          ? const Center(
              child:
                  CircularProgressIndicator(color: GoldCraftColors.jewelryGold))
          : (!_cameraReady)
              ? _ErrorView(
                  message: _error ?? 'Camera is not available.',
                  onRetry: _initCamera,
                )
              : Column(
                  children: [
                    Expanded(child: _buildScanArea()),
                    Container(
                      color: const Color(0xFF1A1A1A),
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                      child: _result != null
                          ? _ResultPanel(
                              result: _result!,
                              onConfirm: _confirm,
                              onRetake: _retake,
                            )
                          : _CapturePanel(
                              onCapture: _scanning ? null : _capture,
                              error: _error,
                              onRetry: _error != null ? _retake : null,
                            ),
                    ),
                  ],
                ),
    );
  }
}

/// Clips to the whole area minus the scan frame, so the blur
/// is applied only outside the frame.
class _OutsideTargetClipper extends CustomClipper<Path> {
  final Rect target;
  const _OutsideTargetClipper(this.target);

  @override
  Path getClip(Size size) {
    final outer = Path()..addRect(Offset.zero & size);
    final hole = Path()
      ..addRRect(
          RRect.fromRectAndRadius(target, const Radius.circular(_frameRadius)));
    return Path.combine(PathOperation.difference, outer, hole);
  }

  @override
  bool shouldReclip(_OutsideTargetClipper old) => old.target != target;
}

class _FramePainter extends CustomPainter {
  final Rect target;
  const _FramePainter(this.target);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(target, const Radius.circular(_frameRadius)),
      Paint()
        ..color = GoldCraftColors.jewelryGold.withValues(alpha: 0.8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    const len = 22.0;
    final corners = [
      [target.topLeft, const Offset(len, 0), const Offset(0, len)],
      [target.topRight, const Offset(-len, 0), const Offset(0, len)],
      [target.bottomLeft, const Offset(len, 0), const Offset(0, -len)],
      [target.bottomRight, const Offset(-len, 0), const Offset(0, -len)],
    ];
    final cornerPaint = Paint()
      ..color = GoldCraftColors.jewelryGold
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;

    for (final c in corners) {
      final origin = c[0];
      canvas.drawLine(origin, origin + c[1], cornerPaint);
      canvas.drawLine(origin, origin + c[2], cornerPaint);
    }
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.target != target;
}

class _CapturePanel extends StatelessWidget {
  final VoidCallback? onCapture;
  final VoidCallback? onRetry;
  final String? error;
  const _CapturePanel({this.onCapture, this.error, this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Text(
          'Align the scale display inside the frame\nthen tap Capture',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white70, fontSize: 13),
        ),
        if (error != null) ...[
          const SizedBox(height: 8),
          Text(error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
        ],
        const SizedBox(height: 16),
        if (error != null && onRetry != null)
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: onRetry,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white70,
                  side: const BorderSide(color: Colors.white24),
                ),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: _captureButton(onCapture)),
          ])
        else
          _captureButton(onCapture),
      ],
    );
  }

  Widget _captureButton(VoidCallback? onCapture) => SizedBox(
        width: double.infinity,
        height: 52,
        child: ElevatedButton.icon(
          onPressed: onCapture,
          style: ElevatedButton.styleFrom(
            backgroundColor: onCapture != null
                ? GoldCraftColors.jewelryGold
                : Colors.grey.shade700,
            foregroundColor: Colors.black,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          icon: const Icon(Icons.camera_alt_rounded, size: 22),
          label: const Text('Capture',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        ),
      );
}

class _ResultPanel extends StatelessWidget {
  final OcrResult result;
  final VoidCallback onConfirm;
  final VoidCallback onRetake;
  const _ResultPanel({
    required this.result,
    required this.onConfirm,
    required this.onRetake,
  });

  @override
  Widget build(BuildContext context) {
    final confPct = (result.confidence * 100).toStringAsFixed(0);
    final confColor = result.confidence >= 0.80
        ? const Color(0xFF81C784)
        : result.confidence >= 0.60
            ? GoldCraftColors.softAmberText
            : Colors.redAccent;

    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
          decoration: BoxDecoration(
            color: const Color(0xFF2A2A2A),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: GoldCraftColors.jewelryGold.withValues(alpha: 0.4),
            ),
          ),
          child: Column(children: [
            const Text('Scale Reading',
                style: TextStyle(fontSize: 12, color: Colors.white54)),
            const SizedBox(height: 6),
            Text(
              '${result.valueGrams.toStringAsFixed(3)} g',
              style: const TextStyle(
                fontSize: 36,
                fontWeight: FontWeight.w700,
                color: GoldCraftColors.jewelryGold,
                letterSpacing: -1,
              ),
            ),
            const SizedBox(height: 4),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Icon(Icons.verified_outlined,
                  size: 13, color: Colors.white38),
              const SizedBox(width: 4),
              Text('Confidence: $confPct%',
                  style: TextStyle(fontSize: 12, color: confColor)),
            ]),
          ]),
        ),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: onRetake,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white70,
                side: const BorderSide(color: Colors.white24),
              ),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Retake'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ElevatedButton.icon(
              onPressed: onConfirm,
              style: ElevatedButton.styleFrom(
                backgroundColor: GoldCraftColors.jewelryGold,
                foregroundColor: Colors.black,
              ),
              icon: const Icon(Icons.check_rounded, size: 18),
              label: const Text('Use This'),
            ),
          ),
        ]),
      ],
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorView({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.camera_alt_outlined,
              color: Colors.white38, size: 48),
          const SizedBox(height: 16),
          Text(message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70)),
          const SizedBox(height: 20),
          ElevatedButton(onPressed: onRetry, child: const Text('Retry')),
        ]),
      ),
    );
  }
}