import 'package:flutter/material.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/core/constants/app_fonts.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_turn_response_model.dart';

/// Executive Before -> After Confirmation Preview Card for Bheem AI data updates.
/// Styled strictly in SmartCard's Light / Dark / Pure Black design system.
/// Guarantees zero silent DB writes by making every proposed field change crystal clear.
class AiConfirmationCard extends StatelessWidget {
  final AiPendingConfirmationModel confirmation;
  final AppColors colors;
  final bool isBusy;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;
  final VoidCallback? onEditManually;

  const AiConfirmationCard({
    super.key,
    required this.confirmation,
    required this.colors,
    required this.isBusy,
    required this.onConfirm,
    required this.onCancel,
    this.onEditManually,
  });

  @override
  Widget build(BuildContext context) {
    final afterColor = colors.isDark ? const Color(0xFF34D399) : const Color(0xFF047857);

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 10, 14, 4),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppColors.primaryRed.withValues(alpha: colors.isDark ? 0.65 : 0.45),
          width: 1.3,
        ),
        boxShadow: colors.isDark
            ? null
            : [
                BoxShadow(
                  color: AppColors.primaryRed.withValues(alpha: 0.08),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Top Target Badge + Review Status Pill
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: colors.accentSoft,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(
                  Icons.verified_user_outlined,
                  color: AppColors.primaryRed,
                  size: 17,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      confirmation.targetLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.poppins(
                        color: colors.text,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Review changes before saving',
                      style: AppFonts.poppins(
                        color: colors.muted,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.primaryRed.withValues(alpha: colors.isDark ? 0.22 : 0.1),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: AppColors.primaryRed.withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  'Confirm',
                  style: AppFonts.poppins(
                    color: colors.isDark ? const Color(0xFFFCA5A5) : AppColors.primaryRed,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),

          if (confirmation.summary.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              confirmation.summary.trim(),
              style: AppFonts.poppins(
                color: colors.text,
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ],

          // Before -> After Field Diff Rows
          if (confirmation.diffRows.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: colors.panel,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.border),
              ),
              child: Column(
                children: [
                  for (int i = 0; i < confirmation.diffRows.length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 12,
                        thickness: 0.7,
                        color: colors.border.withValues(alpha: 0.7),
                      ),
                    _DiffRowItem(
                      row: confirmation.diffRows[i],
                      colors: colors,
                      afterColor: afterColor,
                    ),
                  ],
                ],
              ),
            ),
          ],

          const SizedBox(height: 12),

          // 3 Clear Actions: Confirm & Update | Edit Manually | Cancel
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.callGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: isBusy ? null : onConfirm,
                  icon: isBusy
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check_circle_rounded, size: 16),
                  label: Text(
                    isBusy ? 'Saving…' : 'Confirm & Update',
                    style: AppFonts.poppins(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: colors.muted,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                ),
                onPressed: isBusy ? null : onCancel,
                child: Text(
                  'Cancel',
                  style: AppFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),

          if (onEditManually != null) ...[
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.text,
                  side: BorderSide(color: colors.border),
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: isBusy ? null : onEditManually,
                icon: const Icon(Icons.open_in_new_rounded, size: 14, color: AppColors.primaryRed),
                label: Text(
                  confirmation.fallbackAction?.label ?? 'Edit Manually',
                  style: AppFonts.poppins(fontSize: 11.5, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DiffRowItem extends StatelessWidget {
  final AiDiffRow row;
  final AppColors colors;
  final Color afterColor;

  const _DiffRowItem({
    required this.row,
    required this.colors,
    required this.afterColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          row.label,
          style: AppFonts.poppins(
            color: colors.muted,
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 3),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(
              child: Text(
                row.before,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.poppins(
                  color: colors.muted,
                  fontSize: 11.5,
                  decoration: row.before != '—' ? TextDecoration.lineThrough : null,
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6),
              child: Icon(
                Icons.arrow_forward_rounded,
                size: 14,
                color: AppColors.primaryRed,
              ),
            ),
            Expanded(
              child: Text(
                row.after,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.poppins(
                  color: afterColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
