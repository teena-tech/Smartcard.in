import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';

/// Smooth 24-bar animated acoustic waveform driven by a normalized RMS audio stream (`0.0..1.0`).
/// Matches SmartCard's crimson palette across Light, Dark, and Pure Black themes.
class AcousticWaveformBar extends StatefulWidget {
  final Stream<double> rmsStream;
  final double fallbackLevel;
  final double height;
  final int barCount;
  final Color primaryColor;
  final Color secondaryColor;

  const AcousticWaveformBar({
    super.key,
    required this.rmsStream,
    this.fallbackLevel = 0.15,
    this.height = 36,
    this.barCount = 24,
    this.primaryColor = AppColors.primaryRed,
    this.secondaryColor = AppColors.primaryLight,
  });

  @override
  State<AcousticWaveformBar> createState() => _AcousticWaveformBarState();
}

class _AcousticWaveformBarState extends State<AcousticWaveformBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _phaseController;
  StreamSubscription<double>? _rmsSub;
  double _targetRms = 0.18;
  double _smoothedRms = 0.18;

  @override
  void initState() {
    super.initState();
    _targetRms = widget.fallbackLevel.clamp(0.08, 1.0);
    _smoothedRms = _targetRms;
    _phaseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();

    _phaseController.addListener(() {
      _smoothedRms = _smoothedRms + (_targetRms - _smoothedRms) * 0.22;
    });

    _rmsSub = widget.rmsStream.listen((lvl) {
      _targetRms = lvl.clamp(0.08, 1.0);
    });
  }

  @override
  void didUpdateWidget(covariant AcousticWaveformBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fallbackLevel != widget.fallbackLevel) {
      _targetRms = widget.fallbackLevel.clamp(0.08, 1.0);
    }
  }

  @override
  void dispose() {
    _rmsSub?.cancel();
    _phaseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: widget.height,
      child: AnimatedBuilder(
        animation: _phaseController,
        builder: (context, _) {
          return CustomPaint(
            painter: _AcousticWaveformPainter(
              rmsLevel: _smoothedRms,
              phase: _phaseController.value * math.pi * 2.0,
              barCount: widget.barCount,
              primaryColor: widget.primaryColor,
              secondaryColor: widget.secondaryColor,
            ),
          );
        },
      ),
    );
  }
}

class _AcousticWaveformPainter extends CustomPainter {
  final double rmsLevel;
  final double phase;
  final int barCount;
  final Color primaryColor;
  final Color secondaryColor;

  _AcousticWaveformPainter({
    required this.rmsLevel,
    required this.phase,
    required this.barCount,
    required this.primaryColor,
    required this.secondaryColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0 || barCount <= 0) return;

    const double gap = 4.5;
    final double barWidth = math.max(
      3.0,
      (size.width - gap * (barCount - 1)) / barCount,
    );
    final double totalWidth = barCount * barWidth + (barCount - 1) * gap;
    final double startX = (size.width - totalWidth) / 2.0;
    final double centerY = size.height / 2.0;

    final shader = LinearGradient(
      colors: [primaryColor, secondaryColor, primaryColor],
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
    ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    final paint = Paint()
      ..shader = shader
      ..style = PaintingStyle.fill;

    for (int i = 0; i < barCount; i++) {
      // Gentle bell-curve envelope so center bars feel lively and edges taper smoothly.
      final double normIdx = (i / (barCount - 1)) * 2.0 - 1.0; // -1..1
      final double envelope = 0.55 + 0.45 * (1.0 - normIdx * normIdx);
      final double wave = (math.sin(i * 0.65 + phase + rmsLevel * 8.0) + 1.0) / 2.0;
      final double heightFrac =
          ((0.18 + wave * (0.24 + rmsLevel * 0.66)) * envelope).clamp(0.15, 1.0);
      final double barH = size.height * heightFrac;
      final double left = startX + i * (barWidth + gap);

      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(left, centerY - barH / 2.0, barWidth, barH),
        Radius.circular(barWidth / 2.0),
      );
      canvas.drawRRect(rect, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _AcousticWaveformPainter oldDelegate) {
    return oldDelegate.rmsLevel != rmsLevel ||
        oldDelegate.phase != phase ||
        oldDelegate.barCount != barCount;
  }
}
