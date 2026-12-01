import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/core/constants/app_fonts.dart';
import 'package:smartcard_flutter/core/di/app_di.dart';
import 'package:smartcard_flutter/core/utils/app_haptics.dart';

class _BottomNavItemData {
  final IconData activeIcon;
  final IconData inactiveIcon;
  final String label;
  final int targetIndex;

  const _BottomNavItemData({
    required this.activeIcon,
    required this.inactiveIcon,
    required this.label,
    required this.targetIndex,
  });
}

class MasterBottomNav extends ConsumerStatefulWidget {
  final int currentIndex;
  final ValueChanged<int>? onTap;

  const MasterBottomNav({
    super.key,
    required this.currentIndex,
    this.onTap,
  });

  static const double _topBleed = 26.0;
  static const double _barBodyHeight = 64.0;
  static const double _medallionSize = 44.0;
  // Medallion center sits slightly above the flat top edge so the lower half
  // nests into the concentric U-shaped cutout notch of the bar.
  static const double _circleCenterOffsetFromTop = -2.0;
  static const double _notchGap = 4.5;
  static const double _shoulderFilletRadius = 10.0;

  @override
  ConsumerState<MasterBottomNav> createState() => _MasterBottomNavState();
}

class _MasterBottomNavState extends ConsumerState<MasterBottomNav>
    with SingleTickerProviderStateMixin {
  late final AnimationController _roundController;
  double _roundDirection = 1.0;
  int _lastAnimatedIndex = 0;

  @override
  void initState() {
    super.initState();
    _lastAnimatedIndex = widget.currentIndex;
    _roundController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 440),
    );
  }

  @override
  void didUpdateWidget(covariant MasterBottomNav oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.currentIndex != oldWidget.currentIndex &&
        widget.currentIndex != _lastAnimatedIndex) {
      _triggerRoundAnimation(oldWidget.currentIndex, widget.currentIndex);
    }
  }

  void _triggerRoundAnimation(int fromIndex, int toIndex) {
    _roundDirection = toIndex < fromIndex ? -1.0 : 1.0;
    _lastAnimatedIndex = toIndex;
    _roundController.forward(from: 0.0);
  }

  @override
  void dispose() {
    _roundController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeVm = ref.watch(themeViewModelProvider);
    final colors = themeVm.colors;
    final isDark = themeVm.themeMode != AppThemeMode.light;

    const navItems = [
      _BottomNavItemData(
        activeIcon: Icons.home_rounded,
        inactiveIcon: Icons.home_outlined,
        label: 'Home',
        targetIndex: 0,
      ),
      _BottomNavItemData(
        activeIcon: Icons.people_rounded,
        inactiveIcon: Icons.people_outline_rounded,
        label: 'Contacts',
        targetIndex: 4,
      ),
      _BottomNavItemData(
        activeIcon: Icons.qr_code_scanner_rounded,
        inactiveIcon: Icons.qr_code_scanner_rounded,
        label: 'Scan',
        targetIndex: 1,
      ),
      _BottomNavItemData(
        activeIcon: Icons.share_rounded,
        inactiveIcon: Icons.share_outlined,
        label: 'Share',
        targetIndex: 9,
      ),
    ];

    final effectiveIndex = widget.currentIndex.clamp(0, navItems.length - 1);
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final barBg = isDark ? colors.card : Colors.white;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.16)
        : const Color(0xFFD0D7E2);
    final inactiveColor =
        isDark ? Colors.white60 : const Color(0xFF64748B);
    final cradleRimColor = isDark
        ? Colors.black.withValues(alpha: 0.45)
        : Colors.black.withValues(alpha: 0.14);

    final totalHeight = MasterBottomNav._topBleed +
        MasterBottomNav._barBodyHeight +
        bottomInset;
    final circleCenterY =
        MasterBottomNav._topBleed + MasterBottomNav._circleCenterOffsetFromTop;

    return SizedBox(
      height: totalHeight,
      width: double.infinity,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final totalWidth = constraints.maxWidth;
          final slotWidth = totalWidth / navItems.length;

          return TweenAnimationBuilder<double>(
            tween: Tween<double>(end: effectiveIndex.toDouble()),
            duration: const Duration(milliseconds: 340),
            curve: Curves.easeOutCubic,
            builder: (context, animatedPos, _) {
              final centerX = slotWidth * (animatedPos + 0.5);
              final activeItem = navItems[effectiveIndex];

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  // Bar body with sliding tangent-smooth concave U-cradle notch
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _SlidingCradleNotchPainter(
                        centerX: centerX,
                        barTopY: MasterBottomNav._topBleed,
                        circleCenterY: circleCenterY,
                        notchRadius: (MasterBottomNav._medallionSize / 2) +
                            MasterBottomNav._notchGap,
                        filletRadius: MasterBottomNav._shoulderFilletRadius,
                        backgroundColor: barBg,
                        borderColor: borderColor,
                        cradleShadowColor: cradleRimColor,
                      ),
                    ),
                  ),

                  // Sliding circular floating medallion centered inside the U-cradle
                  Positioned(
                    left: centerX - (MasterBottomNav._medallionSize / 2),
                    top: circleCenterY - (MasterBottomNav._medallionSize / 2),
                    width: MasterBottomNav._medallionSize,
                    height: MasterBottomNav._medallionSize,
                    child: IgnorePointer(
                      child: AnimatedBuilder(
                        animation: _roundController,
                        builder: (context, child) {
                          final t = _roundController.value;
                          final curved = Curves.easeOutCubic.transform(t);
                          final angle = _roundController.isAnimating || t > 0
                              ? _roundDirection * 2 * math.pi * curved
                              : 0.0;
                          final scale = _roundController.isAnimating
                              ? 1.0 + 0.14 * math.sin(t * math.pi)
                              : 1.0;
                          return Transform.scale(
                            scale: scale,
                            child: Transform.rotate(
                              angle: angle,
                              child: child,
                            ),
                          );
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            color: barBg,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppColors.primaryRed,
                              width: 1.8,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.primaryRed.withValues(alpha: 0.16),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.12),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Center(
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 200),
                              transitionBuilder: (child, anim) => ScaleTransition(
                                scale: Tween<double>(begin: 0.78, end: 1.0)
                                    .animate(anim),
                                child: FadeTransition(opacity: anim, child: child),
                              ),
                              child: Icon(
                                activeItem.activeIcon,
                                key: ValueKey(activeItem.label),
                                color: AppColors.primaryRed,
                                size: 21,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Interactive tab items aligned on one horizontal label baseline
                  Positioned(
                    left: 0,
                    right: 0,
                    top: MasterBottomNav._topBleed,
                    bottom: bottomInset,
                    child: Row(
                      children: List.generate(navItems.length, (index) {
                        final item = navItems[index];
                        final isSelected = effectiveIndex == index;
                        // Fade and gently lower the bar's inactive icon as the
                        // medallion glides over this tab.
                        final dist = (animatedPos - index).abs().clamp(0.0, 1.0);
                        final iconVisibility =
                            ((dist - 0.35) / 0.65).clamp(0.0, 1.0);

                        return Expanded(
                          child: InkWell(
                            onTap: () {
                              AppHaptics.selection();
                              _triggerRoundAnimation(effectiveIndex, index);
                              if (widget.onTap != null) {
                                widget.onTap!(index);
                                return;
                              }
                              final dashboardViewModel =
                                  ref.read(dashboardViewModelProvider.notifier);
                              if (Navigator.canPop(context)) {
                                Navigator.popUntil(
                                  context,
                                  (route) => route.isFirst,
                                );
                              }
                              dashboardViewModel.setIndex(item.targetIndex);
                            },
                            borderRadius: BorderRadius.circular(18),
                            splashColor:
                                AppColors.primaryRed.withValues(alpha: 0.12),
                            highlightColor: Colors.transparent,
                            child: Padding(
                              padding: const EdgeInsets.only(top: 7.0, bottom: 6.0),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  SizedBox(
                                    height: 24,
                                    child: Opacity(
                                      opacity: iconVisibility,
                                      child: Transform.translate(
                                        offset: Offset(
                                          0,
                                          (1.0 - iconVisibility) * 8.0,
                                        ),
                                        child: Icon(
                                          item.inactiveIcon,
                                          color: inactiveColor,
                                          size: 22,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    item.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppFonts.poppins(
                                      fontSize: 11.5,
                                      fontWeight: isSelected
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                      color: isSelected
                                          ? AppColors.primaryRed
                                          : inactiveColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _SlidingCradleNotchPainter extends CustomPainter {
  final double centerX;
  final double barTopY;
  final double circleCenterY;
  final double notchRadius;
  final double filletRadius;
  final Color backgroundColor;
  final Color borderColor;
  final Color cradleShadowColor;

  const _SlidingCradleNotchPainter({
    required this.centerX,
    required this.barTopY,
    required this.circleCenterY,
    required this.notchRadius,
    required this.filletRadius,
    required this.backgroundColor,
    required this.borderColor,
    required this.cradleShadowColor,
  });

  Path _buildTopContourPath(
    double width, {
    required bool closeToBottom,
    required double height,
  }) {
    final double rf = filletRadius;
    final double rn = notchRadius;
    final double fy = barTopY + rf;
    final double dy = fy - circleCenterY;
    final double sumR = rn + rf;
    final double dx = math.sqrt(math.max(0.0, sumR * sumR - dy * dy));

    final double clampedCenter = centerX.clamp(dx, width - dx);
    final double startX = (clampedCenter - dx).clamp(0.0, width);
    final double endX = (clampedCenter + dx).clamp(0.0, width);

    final double t = sumR > 0 ? rn / sumR : 0.72;
    final double leftTangentX = clampedCenter - dx * t;
    final double rightTangentX = clampedCenter + dx * t;
    final double tangentY = circleCenterY + dy * t;

    final path = Path()..moveTo(0, barTopY);
    if (startX > 0) {
      path.lineTo(startX, barTopY);
    }

    // Left rounded shoulder tangent into the concave semicircular cradle
    path.arcToPoint(
      Offset(leftTangentX, tangentY),
      radius: Radius.circular(rf),
      clockwise: true,
    );

    // Concentric U-cradle sweeping beneath the floating circular medallion
    path.arcToPoint(
      Offset(rightTangentX, tangentY),
      radius: Radius.circular(rn),
      clockwise: false,
      largeArc: false,
    );

    // Right rounded shoulder tangent back out onto the flat bar edge
    path.arcToPoint(
      Offset(endX, barTopY),
      radius: Radius.circular(rf),
      clockwise: true,
    );

    if (endX < width) {
      path.lineTo(width, barTopY);
    }

    if (closeToBottom) {
      path
        ..lineTo(width, height)
        ..lineTo(0, height)
        ..close();
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final fillPath = _buildTopContourPath(
      size.width,
      closeToBottom: true,
      height: size.height,
    );
    final borderPath = _buildTopContourPath(
      size.width,
      closeToBottom: false,
      height: size.height,
    );

    // Soft elevation shadow along the bar top & concave cradle contour
    canvas.drawShadow(
      fillPath.shift(const Offset(0, -1)),
      cradleShadowColor,
      6.0,
      false,
    );

    final fillPaint = Paint()
      ..color = backgroundColor
      ..style = PaintingStyle.fill;
    canvas.drawPath(fillPath, fillPaint);

    final borderPaint = Paint()
      ..color = borderColor
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    canvas.drawPath(borderPath, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _SlidingCradleNotchPainter oldDelegate) =>
      oldDelegate.centerX != centerX ||
      oldDelegate.barTopY != barTopY ||
      oldDelegate.circleCenterY != circleCenterY ||
      oldDelegate.notchRadius != notchRadius ||
      oldDelegate.filletRadius != filletRadius ||
      oldDelegate.backgroundColor != backgroundColor ||
      oldDelegate.borderColor != borderColor ||
      oldDelegate.cradleShadowColor != cradleShadowColor;
}
