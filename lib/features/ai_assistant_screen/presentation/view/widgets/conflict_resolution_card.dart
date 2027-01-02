import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/core/constants/app_fonts.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_turn_response_model.dart';

/// Interactive conflict resolution card supporting both Voice & Tap resolution.
/// Fully theme-aware across SmartCard Light, Dark, and Pure Black modes.
class ConflictResolutionCard extends StatelessWidget {
  final AiConflictInfo conflictInfo;
  final String? proposedTitle;
  final AppColors colors;
  final bool isBusy;
  final void Function(String slotIso) onPickSlot;
  final VoidCallback onOverrideAnyway;
  final VoidCallback onCancel;

  const ConflictResolutionCard({
    super.key,
    required this.conflictInfo,
    required this.colors,
    required this.isBusy,
    required this.onPickSlot,
    required this.onOverrideAnyway,
    required this.onCancel,
    this.proposedTitle,
  });

  String _formatSlotLabel(String rawIso) {
    final dt = DateTime.tryParse(rawIso)?.toLocal();
    if (dt == null) return rawIso;
    final now = DateTime.now();
    final isToday = dt.year == now.year && dt.month == now.month && dt.day == now.day;
    final tomorrow = now.add(const Duration(days: 1));
    final isTomorrow =
        dt.year == tomorrow.year && dt.month == tomorrow.month && dt.day == tomorrow.day;
    final timeStr = DateFormat('h:mm a').format(dt);
    if (isToday) return timeStr;
    if (isTomorrow) return 'Tmrw $timeStr';
    return DateFormat('EEE, h:mm a').format(dt);
  }

  String _formatConflictRange() {
    final start = conflictInfo.conflictingStartIso != null
        ? DateTime.tryParse(conflictInfo.conflictingStartIso!)?.toLocal()
        : null;
    final end = conflictInfo.conflictingEndIso != null
        ? DateTime.tryParse(conflictInfo.conflictingEndIso!)?.toLocal()
        : null;
    if (start == null) return '';
    final startStr = DateFormat('h:mm a').format(start);
    if (end == null) return startStr;
    return '$startStr – ${DateFormat('h:mm a').format(end)}';
  }

  @override
  Widget build(BuildContext context) {
    final rangeLabel = _formatConflictRange();
    final conflictTitle = (conflictInfo.conflictingTitle ?? '').trim().isNotEmpty
        ? conflictInfo.conflictingTitle!.trim()
        : 'Existing Event';
    final source = (conflictInfo.sourceLabel ?? '').trim();
    final proposed = (proposedTitle ?? '').trim();
    final primarySlot = conflictInfo.suggestedSlots.isNotEmpty
        ? conflictInfo.suggestedSlots.first
        : null;
    final extraSlots = conflictInfo.suggestedSlots.length > 1
        ? conflictInfo.suggestedSlots.sublist(1)
        : const <String>[];

    final cardBg = colors.isDark
        ? AppColors.favoriteGold.withValues(alpha: 0.14)
        : const Color(0xFFFFFBEB);
    final borderCol = AppColors.favoriteGold.withValues(alpha: colors.isDark ? 0.65 : 0.85);
    final headerCol = colors.isDark ? const Color(0xFFFDE68A) : const Color(0xFFB45309);
    final bodyCol = colors.isDark ? colors.text : const Color(0xFF78350F);

    final summaryText = [
      if (proposed.isNotEmpty) '“$proposed” overlaps with “$conflictTitle”' else 'Overlaps with “$conflictTitle”',
      if (rangeLabel.isNotEmpty) '($rangeLabel)',
      if (source.isNotEmpty) '• $source',
    ].join(' ');

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 8, 14, 4),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderCol, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: headerCol, size: 19),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  'Scheduling Conflict Detected',
                  style: AppFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: headerCol,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.primaryRed.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.mic_rounded, size: 11, color: AppColors.primaryRed),
                    const SizedBox(width: 3),
                    Text(
                      'Voice / Tap',
                      style: AppFonts.poppins(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryRed,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '$summaryText. Reply by voice or pick an option:',
            style: AppFonts.poppins(
              fontSize: 12,
              color: bodyCol,
              height: 1.35,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 10),

          // Primary row: Move <first open slot> + Keep Both
          Row(
            children: [
              if (primarySlot != null) ...[
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primaryRed,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: isBusy ? null : () => onPickSlot(primarySlot),
                    icon: const Icon(Icons.schedule_rounded, size: 15),
                    label: Text(
                      'Move ${_formatSlotLabel(primarySlot)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    backgroundColor: colors.card,
                    foregroundColor: headerCol,
                    side: BorderSide(color: borderCol),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: isBusy ? null : onOverrideAnyway,
                  child: Text(
                    'Keep Both',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),

          // Extra suggested slots if available
          if (extraSlots.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: extraSlots.map((slotIso) {
                return ActionChip(
                  avatar: const Icon(Icons.schedule_rounded, size: 13, color: AppColors.primaryRed),
                  label: Text(
                    'Move ${_formatSlotLabel(slotIso)}',
                    style: AppFonts.poppins(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: colors.text,
                    ),
                  ),
                  backgroundColor: colors.card,
                  side: BorderSide(color: colors.border),
                  onPressed: isBusy ? null : () => onPickSlot(slotIso),
                );
              }).toList(),
            ),
          ],

          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: colors.muted,
                side: BorderSide(color: colors.border),
                padding: const EdgeInsets.symmetric(vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: isBusy ? null : onCancel,
              child: Text(
                'Cancel New Event',
                style: AppFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
