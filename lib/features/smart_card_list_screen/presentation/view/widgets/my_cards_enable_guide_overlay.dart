import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:lottie/lottie.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartcard_flutter/core/constants/app_fonts.dart';

/// First-time-only 10-second coach-mark overlay for the MY CARDS screen.
///
/// Anchors a pulsing red ripple directly on the target card's Enable switch,
/// positions the speech bubble directly below it, and animates the pointing
/// character Lottie sequence along the right edge of that single card.
class MyCardsEnableGuideOverlay extends StatefulWidget {
  static const String prefsKey = 'has_seen_my_cards_guide_v1';
  static const String defaultLottieAsset =
      'assets/lottie/Bussinesman Pointing Up.json';

  final GlobalKey targetCardKey;
  final GlobalKey targetToggleKey;
  final ScrollController? scrollController;
  final VoidCallback onDismissed;
  final VoidCallback? onTargetTap;
  final Duration displayDuration;
  final Duration exitDuration;
  final String message;
  final String lottieAsset;
  final bool flipCharacterHorizontally;
  final Widget? characterOverride;

  const MyCardsEnableGuideOverlay({
    super.key,
    required this.targetCardKey,
    required this.targetToggleKey,
    required this.onDismissed,
    this.scrollController,
    this.onTargetTap,
    this.displayDuration = const Duration(seconds: 10),
    this.exitDuration = const Duration(milliseconds: 420),
    this.message = 'Enable this so nearby users\ncan discover you! ✨',
    this.lottieAsset = defaultLottieAsset,
    this.flipCharacterHorizontally = false,
    this.characterOverride,
  });

  static Future<bool> hasSeenGuide() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(prefsKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> markGuideSeen() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(prefsKey, true);
    } catch (_) {}
  }

  /// Clears the persisted first-visit flag so the 10s guide can be replayed.
  static Future<void> resetGuideForTesting() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(prefsKey);
    } catch (_) {}
  }

  @override
  State<MyCardsEnableGuideOverlay> createState() =>
      _MyCardsEnableGuideOverlayState();
}

class _MyCardsEnableGuideOverlayState extends State<MyCardsEnableGuideOverlay>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final GlobalKey _overlayStackKey = GlobalKey();

  late final AnimationController _visibilityCtrl;
  late final AnimationController _rippleCtrl;
  late final Animation<double> _fadeAnim;
  late final Animation<double> _tooltipScaleAnim;
  late final Animation<Offset> _characterSlideAnim;

  Timer? _autoDismissTimer;
  bool _isExiting = false;
  bool _hasCompleted = false;
  bool _measureScheduled = false;

  Rect? _cardRect;
  Rect? _toggleRect;
  Size _lastOverlaySize = Size.zero;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _visibilityCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
      reverseDuration: widget.exitDuration,
    );

    _rippleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1450),
    )..repeat();

    _fadeAnim = CurvedAnimation(
      parent: _visibilityCtrl,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );

    _tooltipScaleAnim = Tween<double>(begin: 0.90, end: 1.0).animate(
      CurvedAnimation(
        parent: _visibilityCtrl,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeInCubic,
      ),
    );

    _characterSlideAnim = Tween<Offset>(
      begin: const Offset(0.32, 0.06),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _visibilityCtrl,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      ),
    );

    widget.scrollController?.addListener(_scheduleMeasure);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _measureTargets();
      _visibilityCtrl.forward();
      _startAutoDismissTimer();
    });
  }

  @override
  void didUpdateWidget(covariant MyCardsEnableGuideOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollController != widget.scrollController) {
      oldWidget.scrollController?.removeListener(_scheduleMeasure);
      widget.scrollController?.addListener(_scheduleMeasure);
    }
    _scheduleMeasure();
  }

  @override
  void didChangeMetrics() {
    _scheduleMeasure();
  }

  @override
  void dispose() {
    _autoDismissTimer?.cancel();
    _autoDismissTimer = null;
    widget.scrollController?.removeListener(_scheduleMeasure);
    WidgetsBinding.instance.removeObserver(this);
    _visibilityCtrl.dispose();
    _rippleCtrl.dispose();
    super.dispose();
  }

  void _startAutoDismissTimer() {
    _autoDismissTimer?.cancel();
    _autoDismissTimer = Timer(widget.displayDuration, () {
      _dismiss(triggerTargetTap: false);
    });
  }

  void _scheduleMeasure() {
    if (_measureScheduled || !mounted || _hasCompleted) return;
    _measureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureScheduled = false;
      if (mounted) _measureTargets();
    });
  }

  Rect? _measureRectInOverlay(GlobalKey targetKey, RenderBox overlayBox) {
    final targetCtx = targetKey.currentContext;
    if (targetCtx == null) return null;
    final renderObj = targetCtx.findRenderObject();
    if (renderObj is! RenderBox || !renderObj.hasSize || !renderObj.attached) {
      return null;
    }
    final topLeft = overlayBox.globalToLocal(
      renderObj.localToGlobal(Offset.zero),
    );
    return topLeft & renderObj.size;
  }

  void _measureTargets() {
    final overlayCtx = _overlayStackKey.currentContext;
    if (overlayCtx == null) return;
    final overlayObj = overlayCtx.findRenderObject();
    if (overlayObj is! RenderBox ||
        !overlayObj.hasSize ||
        !overlayObj.attached) {
      return;
    }

    final nextCardRect = _measureRectInOverlay(
      widget.targetCardKey,
      overlayObj,
    );
    final nextToggleRect = _measureRectInOverlay(
      widget.targetToggleKey,
      overlayObj,
    );

    if (nextCardRect == _cardRect && nextToggleRect == _toggleRect) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _cardRect = nextCardRect;
      _toggleRect = nextToggleRect;
    });
  }

  Future<void> _dismiss({required bool triggerTargetTap}) async {
    if (_isExiting || _hasCompleted) return;
    _isExiting = true;
    _autoDismissTimer?.cancel();
    _autoDismissTimer = null;

    if (triggerTargetTap) {
      unawaited(MyCardsEnableGuideOverlay.markGuideSeen());
      widget.onTargetTap?.call();
      await _visibilityCtrl.reverse();
      if (!mounted || _hasCompleted) return;
      _hasCompleted = true;
      widget.onDismissed();
      return;
    }

    await MyCardsEnableGuideOverlay.markGuideSeen();
    if (!mounted) return;

    await _visibilityCtrl.reverse();
    if (!mounted || _hasCompleted) return;
    _hasCompleted = true;

    widget.onDismissed();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final currentSize = Size(constraints.maxWidth, constraints.maxHeight);
        if (currentSize != _lastOverlaySize) {
          _lastOverlaySize = currentSize;
          _scheduleMeasure();
        }

        final cardRect = _cardRect;
        final toggleRect = _toggleRect;
        final bool hasAnchor = cardRect != null && toggleRect != null;

        final double maxW = constraints.maxWidth;
        final double maxH = constraints.maxHeight;

        // Calculate anchored positions relative to the target card & Enable switch.
        final Offset rippleCenter = hasAnchor ? toggleRect.center : Offset.zero;
        final double rippleSize = hasAnchor
            ? math.max(toggleRect.width, toggleRect.height) * 3.1
            : 96.0;

        // Speech bubble sits directly below the Enable switch, clamped inside screen width.
        final double bubbleWidth = math.min(228.0, math.max(170.0, maxW - 32.0));
        final double bubbleLeft = hasAnchor
            ? (cardRect.left + 12.0).clamp(12.0, math.max(12.0, maxW - bubbleWidth - 12.0))
            : 16.0;
        final double bubbleTop = hasAnchor
            ? (toggleRect.bottom + 9.0).clamp(12.0, math.max(12.0, maxH - 100.0))
            : 120.0;
        final double arrowOffsetX = hasAnchor
            ? (rippleCenter.dx - bubbleLeft).clamp(20.0, bubbleWidth - 20.0)
            : 44.0;

        // Character aligns cleanly along the right edge of the target card.
        final double characterSize = hasAnchor
            ? (cardRect.height * 0.72).clamp(145.0, 218.0)
            : 180.0;
        final double charTop = hasAnchor
            ? (cardRect.top + cardRect.height * 0.14)
                .clamp(8.0, math.max(8.0, maxH - characterSize - 8.0))
            : 110.0;
        final double charRight = hasAnchor
            ? (maxW - cardRect.right - characterSize * 0.14)
                .clamp(-characterSize * 0.24, maxW * 0.35)
            : -8.0;

        return FadeTransition(
          opacity: _fadeAnim,
          child: GestureDetector(
            key: const ValueKey<String>('my_cards_guide_backdrop'),
            behavior: HitTestBehavior.opaque,
            onTap: () => _dismiss(triggerTargetTap: false),
            child: Stack(
              key: _overlayStackKey,
              clipBehavior: Clip.none,
              children: [
                // Subtle translucent dim layer to spotlight the anchored card controls.
                Positioned.fill(
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: 0.14),
                  ),
                ),

                if (hasAnchor) ...[
                  // 1. Pulsing red concentric ripple dead-center on the Enable switch.
                  Positioned(
                    left: rippleCenter.dx - rippleSize / 2,
                    top: rippleCenter.dy - rippleSize / 2,
                    width: rippleSize,
                    height: rippleSize,
                    child: IgnorePointer(
                      child: AnimatedBuilder(
                        animation: _rippleCtrl,
                        builder: (_, _) => CustomPaint(
                          key: const ValueKey<String>('my_cards_guide_ripple'),
                          painter: _RedRipplePainter(
                            progress: _rippleCtrl.value,
                            switchSize: toggleRect.size,
                          ),
                        ),
                      ),
                    ),
                  ),

                  // 2. Hit target right on top of the Enable switch so tapping it
                  // dismisses the guide cleanly and immediately enables the card.
                  Positioned(
                    left: toggleRect.left - 18,
                    top: toggleRect.top - 14,
                    width: toggleRect.width + 36,
                    height: toggleRect.height + 28,
                    child: GestureDetector(
                      key: const ValueKey<String>(
                        'my_cards_guide_toggle_target',
                      ),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _dismiss(triggerTargetTap: true),
                      child: const SizedBox.expand(),
                    ),
                  ),

                  // 3. White speech bubble directly below the Enable switch.
                  Positioned(
                    left: bubbleLeft,
                    top: bubbleTop,
                    width: bubbleWidth,
                    child: ScaleTransition(
                      alignment: Alignment.topLeft,
                      scale: _tooltipScaleAnim,
                      child: _SpeechBubbleTooltip(
                        key: const ValueKey<String>('my_cards_guide_tooltip'),
                        message: widget.message,
                        arrowCenterX: arrowOffsetX,
                      ),
                    ),
                  ),

                  // 4. Pointing character Lottie animation on the right edge of the card.
                  Positioned(
                    right: charRight,
                    top: charTop,
                    width: characterSize,
                    height: characterSize,
                    child: IgnorePointer(
                      child: SlideTransition(
                        position: _characterSlideAnim,
                        child: ScaleTransition(
                          alignment: Alignment.centerRight,
                          scale: _tooltipScaleAnim,
                          child: _GuidePointingCharacter(
                            key: const ValueKey<String>(
                              'my_cards_guide_character',
                            ),
                            lottieAsset: widget.lottieAsset,
                            flipHorizontally: widget.flipCharacterHorizontally,
                            overrideWidget: widget.characterOverride,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _RedRipplePainter extends CustomPainter {
  final double progress;
  final Size switchSize;

  const _RedRipplePainter({
    required this.progress,
    required this.switchSize,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxRadius = size.shortestSide * 0.48;
    final minRadius = math.max(switchSize.width, switchSize.height) * 0.48;

    // Soft constant halo around the switch.
    final haloPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFFFF2D2D).withValues(alpha: 0.34),
          const Color(0xFFE50000).withValues(alpha: 0.12),
          const Color(0xFFE50000).withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.52, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: maxRadius));
    canvas.drawCircle(center, maxRadius, haloPaint);

    // 3 staggered concentric ripple rings.
    for (int i = 0; i < 3; i++) {
      final t = (progress + i / 3.0) % 1.0;
      final radius = minRadius + (maxRadius - minRadius) * t;
      final alpha = (1.0 - t) * 0.65;
      final strokePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0 - t * 0.8
        ..color = const Color(0xFFFF3B30).withValues(alpha: alpha);
      canvas.drawCircle(center, radius, strokePaint);
    }

    // Crisp highlight pill matching the Enable switch shape.
    final pillRect = Rect.fromCenter(
      center: center,
      width: switchSize.width + 6,
      height: switchSize.height + 6,
    );
    final pillRRect = RRect.fromRectAndRadius(
      pillRect,
      Radius.circular((switchSize.height + 6) / 2),
    );
    canvas.drawRRect(
      pillRRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..color = const Color(0xFFFF4D4F).withValues(alpha: 0.90),
    );
  }

  @override
  bool shouldRepaint(covariant _RedRipplePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.switchSize != switchSize;
}

class _SpeechBubbleTooltip extends StatelessWidget {
  final String message;
  final double arrowCenterX;

  const _SpeechBubbleTooltip({
    super.key,
    required this.message,
    required this.arrowCenterX,
  });

  @override
  Widget build(BuildContext context) {
    const double arrowHeight = 9.0;
    return CustomPaint(
      painter: _SpeechBubblePainter(
        arrowCenterX: arrowCenterX,
        arrowHeight: arrowHeight,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, arrowHeight + 10, 14, 10),
        child: Text(
          message,
          style: AppFonts.poppins(
            fontSize: 12.2,
            height: 1.32,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF1E293B),
          ),
        ),
      ),
    );
  }
}

class _SpeechBubblePainter extends CustomPainter {
  final double arrowCenterX;
  final double arrowHeight;

  const _SpeechBubblePainter({
    required this.arrowCenterX,
    required this.arrowHeight,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const double radius = 12.0;
    const double arrowHalfWidth = 8.0;
    final top = arrowHeight;
    final double safeArrowX = arrowCenterX
        .clamp(
          radius + arrowHalfWidth,
          math.max(radius + arrowHalfWidth, size.width - radius - arrowHalfWidth),
        )
        .toDouble();

    final path = Path()
      ..moveTo(radius, top)
      ..lineTo(safeArrowX - arrowHalfWidth, top)
      ..lineTo(safeArrowX, 0)
      ..lineTo(safeArrowX + arrowHalfWidth, top)
      ..lineTo(size.width - radius, top)
      ..quadraticBezierTo(size.width, top, size.width, top + radius)
      ..lineTo(size.width, size.height - radius)
      ..quadraticBezierTo(
        size.width,
        size.height,
        size.width - radius,
        size.height,
      )
      ..lineTo(radius, size.height)
      ..quadraticBezierTo(0, size.height, 0, size.height - radius)
      ..lineTo(0, top + radius)
      ..quadraticBezierTo(0, top, radius, top)
      ..close();

    canvas.drawShadow(
      path,
      Colors.black.withValues(alpha: 0.28),
      8.0,
      false,
    );
    canvas.drawPath(path, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _SpeechBubblePainter oldDelegate) =>
      oldDelegate.arrowCenterX != arrowCenterX ||
      oldDelegate.arrowHeight != arrowHeight;
}

/// Safely plays the pointing character Lottie image sequence (`imgSeq_0`..`imgSeq_15`).
///
/// Falls back cleanly to direct decoded embedded PNG sequence frames if the Lottie
/// renderer cannot display the nested `sequence_0` precomp on any device/engine.
class _GuidePointingCharacter extends StatefulWidget {
  final String lottieAsset;
  final bool flipHorizontally;
  final Widget? overrideWidget;

  const _GuidePointingCharacter({
    super.key,
    required this.lottieAsset,
    required this.flipHorizontally,
    this.overrideWidget,
  });

  @override
  State<_GuidePointingCharacter> createState() =>
      _GuidePointingCharacterState();
}

class _GuidePointingCharacterState extends State<_GuidePointingCharacter>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animCtrl;
  bool _useSequenceFallback = false;
  List<Uint8List> _decodedFrames = const [];
  bool _loadingFallback = false;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    super.dispose();
  }

  Future<void> _activateSequenceFallback() async {
    if (_loadingFallback || _decodedFrames.isNotEmpty || !mounted) return;
    _loadingFallback = true;
    try {
      final raw = await rootBundle.loadString(widget.lottieAsset);
      final jsonMap = jsonDecode(raw);
      if (jsonMap is! Map) return;
      final assets = jsonMap['assets'];
      if (assets is! List) return;

      final frames = <Uint8List>[];
      for (final item in assets) {
        if (item is! Map) continue;
        final id = item['id']?.toString() ?? '';
        final p = item['p']?.toString() ?? '';
        if (!id.startsWith('imgSeq_') || !p.startsWith('data:image/')) {
          continue;
        }
        final commaIdx = p.indexOf(',');
        if (commaIdx < 0) continue;
        frames.add(base64Decode(p.substring(commaIdx + 1)));
      }
      if (!mounted || frames.isEmpty) return;
      setState(() {
        _decodedFrames = frames;
        _useSequenceFallback = true;
      });
    } catch (_) {
    } finally {
      _loadingFallback = false;
    }
  }

  Widget _buildIconFallback() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.92),
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.16),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: const Center(
        child: Icon(
          Icons.touch_app_rounded,
          color: Color(0xFFD31919),
          size: 46,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget content;
    if (widget.overrideWidget != null) {
      content = widget.overrideWidget!;
    } else if (_useSequenceFallback && _decodedFrames.isNotEmpty) {
      content = AnimatedBuilder(
        animation: _animCtrl,
        builder: (_, _) {
          final frameIdx = (_animCtrl.value * (_decodedFrames.length - 1))
              .round()
              .clamp(0, _decodedFrames.length - 1);
          return Image.memory(
            _decodedFrames[frameIdx],
            fit: BoxFit.contain,
            gaplessPlayback: true,
            filterQuality: FilterQuality.medium,
          );
        },
      );
    } else {
      content = Lottie.asset(
        widget.lottieAsset,
        controller: _animCtrl,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        onLoaded: (composition) {
          if (!mounted) return;
          if (composition.duration.inMilliseconds > 0) {
            // Smooth pointing cadence (slightly slower than raw 30fps 0.53s loop).
            final targetMs =
                (composition.duration.inMilliseconds * 2).clamp(900, 1800);
            _animCtrl.duration = Duration(milliseconds: targetMs);
            if (!_animCtrl.isAnimating) {
              _animCtrl.repeat(reverse: true);
            }
          }
        },
        frameBuilder: (context, child, composition) {
          if (composition == null) {
            return const SizedBox.shrink();
          }
          return child;
        },
        errorBuilder: (_, _, _) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _activateSequenceFallback();
          });
          return _buildIconFallback();
        },
      );
    }

    if (widget.flipHorizontally) {
      content = Transform.flip(
        flipX: true,
        child: content,
      );
    }
    return content;
  }
}
