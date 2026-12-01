import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

/// WhatsApp brand logo icon rendered inside a crisp green WhatsApp badge.
class WhatsAppLogoIcon extends StatelessWidget {
  final double size;
  final BoxShape shape;
  final double? borderRadius;

  const WhatsAppLogoIcon({
    super.key,
    this.size = 24,
    this.shape = BoxShape.rectangle,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveRadius = shape == BoxShape.circle
        ? null
        : BorderRadius.circular(borderRadius ?? size * 0.28);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: shape,
        borderRadius: effectiveRadius,
        gradient: const LinearGradient(
          colors: [Color(0xFF25D366), Color(0xFF1DA851)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF25D366).withValues(alpha: 0.28),
            blurRadius: 4,
            offset: const Offset(0, 1.5),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: FaIcon(
        FontAwesomeIcons.whatsapp,
        size: size * 0.66,
        color: Colors.white,
      ),
    );
  }
}
