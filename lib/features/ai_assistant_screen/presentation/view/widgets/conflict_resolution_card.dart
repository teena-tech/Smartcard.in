import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_turn_response_model.dart';

/// Interactive conflict resolution card shown inside SmartCard AI chat
/// when a requested meeting/appointment overlaps a device calendar or task event.
class ConflictResolutionCard extends StatelessWidget {
  final AiConflictInfo conflictInfo;
  final bool isBusy;
  final void Function(String slotIso) onPickSlot;
  final VoidCallback onOverrideAnyway;
  final VoidCallback onCancel;

  const ConflictResolutionCard({
    super.key,
    required this.conflictInfo,
    required this.isBusy,
    required this.onPickSlot,
    required this.onOverrideAnyway,
    required this.onCancel,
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
    if (isToday) return 'Today $timeStr';
    if (isTomorrow) return 'Tomorrow $timeStr';
    return DateFormat('EEE, d MMM • h:mm a').format(dt);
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

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFFB300)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.event_busy_rounded, color: Color(0xFFE65100), size: 18),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Calendar Conflict Detected',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFBF360C),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            rangeLabel.isNotEmpty
                ? 'Overlaps with "$conflictTitle" ($rangeLabel)'
                : 'Overlaps with "$conflictTitle"',
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF5D4037),
              fontWeight: FontWeight.w500,
            ),
          ),
          if (conflictInfo.suggestedSlots.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Text(
              'Pick a free suggested slot:',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF4E342E),
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: conflictInfo.suggestedSlots.map((slotIso) {
                return ActionChip(
                  avatar: const Icon(Icons.schedule, size: 14, color: AppColors.primaryRed),
                  label: Text(
                    _formatSlotLabel(slotIso),
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                  ),
                  backgroundColor: Colors.white,
                  side: BorderSide(color: AppColors.primaryRed.withValues(alpha: 0.45)),
                  onPressed: isBusy ? null : () => onPickSlot(slotIso),
                );
              }).toList(),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFBF360C),
                    side: const BorderSide(color: Color(0xFFEF6C00)),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                  ),
                  onPressed: isBusy ? null : onOverrideAnyway,
                  child: const Text('Override Anyway'),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: Colors.grey.shade700,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                ),
                onPressed: isBusy ? null : onCancel,
                child: const Text('Cancel'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
