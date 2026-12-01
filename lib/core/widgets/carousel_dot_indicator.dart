import 'package:flutter/material.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';

/// Shared horizontal pagination dots for card carousels.
///
/// Renders [activeColor] (red by default) for the active card dot and
/// [inactiveColor] (silver with subtle metallic rim/shadow) for inactive dots.
class CarouselDotIndicator extends StatelessWidget {
  final int count;
  final int currentIndex;
  final ValueChanged<int>? onDotTap;
  final Color activeColor;
  final Color inactiveColor;

  static const Color defaultSilver = Color(0xFFC0C5CE);

  const CarouselDotIndicator({
    super.key,
    required this.count,
    required this.currentIndex,
    this.onDotTap,
    this.activeColor = AppColors.primaryRed,
    this.inactiveColor = defaultSilver,
  });

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();

    final safeIndex = currentIndex.clamp(0, count - 1);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(count, (index) {
          final isActive = index == safeIndex;
          return GestureDetector(
            onTap: onDotTap != null ? () => onDotTap!(index) : null,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
              child: AnimatedContainer(
                key: ValueKey('carousel_dot_$index'),
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOut,
                width: isActive ? 10 : 9,
                height: isActive ? 10 : 9,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isActive ? activeColor : inactiveColor,
                  border: isActive
                      ? null
                      : Border.all(
                          color: const Color(0xFF949CA8).withValues(alpha: 0.75),
                          width: 1.0,
                        ),
                  boxShadow: isActive
                      ? [
                          BoxShadow(
                            color: activeColor.withValues(alpha: 0.40),
                            blurRadius: 6,
                            spreadRadius: 1,
                          ),
                        ]
                      : [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.14),
                            blurRadius: 3,
                            offset: const Offset(0, 1),
                          ),
                        ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}
