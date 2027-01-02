import 'package:flutter/material.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/core/constants/app_fonts.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_turn_response_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/services/ai_app_navigator.dart';

/// SmartCard-themed interactive Deep-Link Action Card displayed under Bheem AI
/// assistant messages. Supports Light, Dark, and Pure Black SmartCard themes.
class AiActionRedirectCard extends StatelessWidget {
  final AiSmartCardAction action;
  final AppColors colors;
  final VoidCallback onTap;

  const AiActionRedirectCard({
    super.key,
    required this.action,
    required this.colors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final title = AiAppNavigator.titleForAction(action);
    final subtitle = AiAppNavigator.subtitleForAction(action);
    final icon = AiAppNavigator.iconForAction(action.type);
    final isComms = action.type == 'CALL_CONTACT' || action.type == 'WHATSAPP_CONTACT';
    final accent = isComms ? AppColors.callGreen : AppColors.primaryRed;

    return Semantics(
      button: true,
      label: '$title. $subtitle',
      child: Material(
        color: colors.isDark ? colors.panel : colors.section,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: accent.withValues(alpha: colors.isDark ? 0.42 : 0.28),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: colors.isDark ? 0.2 : 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: accent, size: 18),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.poppins(
                          color: colors.text,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 1),
                        Text(
                          subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppFonts.poppins(
                            color: colors.muted,
                            fontSize: 11,
                            height: 1.25,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: accent,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.arrow_forward_ios_rounded,
                    color: Colors.white,
                    size: 11,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
