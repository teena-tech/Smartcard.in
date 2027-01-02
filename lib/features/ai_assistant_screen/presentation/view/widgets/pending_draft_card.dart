import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/core/constants/app_fonts.dart';

/// Live Executive Draft Preview Card displayed during multi-turn AI capture.
/// Styled strictly with SmartCard's [AppColors] (`light` / `dark` / `black`) and [AppFonts.poppins].
class PendingDraftCard extends StatelessWidget {
  final Map<String, dynamic> draft;
  final String? missingField;
  final bool canSkip;
  final bool isBusy;
  final AppColors colors;
  final VoidCallback onSaveNow;
  final VoidCallback onDiscard;

  const PendingDraftCard({
    super.key,
    required this.draft,
    required this.colors,
    required this.onSaveNow,
    required this.onDiscard,
    this.missingField,
    this.canSkip = false,
    this.isBusy = false,
  });

  static String _labelize(String? raw, {String fallback = ''}) {
    final s = (raw ?? '').trim();
    if (s.isEmpty) return fallback;
    return s
        .toLowerCase()
        .split('_')
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  static String? _formatDateBadge(dynamic raw, String prefix) {
    if (raw == null) return null;
    final dt = DateTime.tryParse(raw.toString().trim())?.toLocal();
    if (dt == null) return null;
    return '$prefix ${DateFormat('EEE, h:mm a').format(dt)}';
  }

  List<_DraftBadgeItem> _extractBadges() {
    final items = <_DraftBadgeItem>[];

    final subtype = (draft['task_subtype'] ?? '').toString().trim().toUpperCase();
    if (subtype.isNotEmpty) {
      items.add(_DraftBadgeItem(
        icon: subtype == 'APPOINTMENT'
            ? Icons.event_rounded
            : (subtype == 'REMINDER' ? Icons.notifications_active_rounded : Icons.task_alt_rounded),
        label: _labelize(subtype),
      ));
    }

    final category = (draft['category'] ?? '').toString().trim().toUpperCase();
    if (category.isNotEmpty && category != 'GENERAL') {
      items.add(_DraftBadgeItem(
        icon: Icons.label_outline_rounded,
        label: _labelize(category),
      ));
    }

    final startLabel = _formatDateBadge(draft['start_datetime'], 'At');
    if (startLabel != null) {
      items.add(_DraftBadgeItem(icon: Icons.schedule_rounded, label: startLabel));
    }

    final dueLabel = _formatDateBadge(draft['due_datetime'], 'Due');
    if (dueLabel != null) {
      items.add(_DraftBadgeItem(icon: Icons.flag_outlined, label: dueLabel));
    }

    final participantsRaw = draft['participants'];
    if (participantsRaw is List && participantsRaw.isNotEmpty) {
      final joined = participantsRaw
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .take(2)
          .join(', ');
      if (joined.isNotEmpty) {
        items.add(_DraftBadgeItem(icon: Icons.person_outline_rounded, label: 'With $joined'));
      }
    } else if (participantsRaw is String && participantsRaw.trim().isNotEmpty) {
      items.add(_DraftBadgeItem(
        icon: Icons.person_outline_rounded,
        label: 'With ${participantsRaw.trim()}',
      ));
    }

    final meetingFormat = (draft['meeting_format'] ?? '').toString().trim().toUpperCase();
    if (meetingFormat.isNotEmpty && meetingFormat != 'NONE') {
      items.add(_DraftBadgeItem(
        icon: meetingFormat == 'ONLINE'
            ? Icons.videocam_outlined
            : (meetingFormat == 'PHONE' ? Icons.call_outlined : Icons.meeting_room_outlined),
        label: meetingFormat == 'IN_PERSON' ? 'In-person' : _labelize(meetingFormat),
      ));
    }

    final recurrence = (draft['recurrence'] ?? '').toString().trim().toUpperCase();
    if (recurrence.isNotEmpty && recurrence != 'NONE') {
      items.add(_DraftBadgeItem(icon: Icons.repeat_rounded, label: _labelize(recurrence)));
    }

    final priority = (draft['priority'] ?? '').toString().trim().toUpperCase();
    if (priority.isNotEmpty && priority != 'MEDIUM') {
      items.add(_DraftBadgeItem(
        icon: Icons.priority_high_rounded,
        label: _labelize(priority),
        highlightColor: priority == 'URGENT'
            ? AppColors.primaryRed
            : (priority == 'HIGH' ? AppColors.favoriteGold : null),
      ));
    }

    final location = (draft['location'] ?? '').toString().trim();
    if (location.isNotEmpty) {
      items.add(_DraftBadgeItem(icon: Icons.place_outlined, label: location));
    }

    final meta = draft['category_metadata'];
    if (meta is Map) {
      final amount = (meta['amount'] ?? '').toString().trim();
      if (amount.isNotEmpty) {
        items.add(_DraftBadgeItem(
          icon: Icons.currency_rupee_rounded,
          label: '₹$amount',
          highlightColor: AppColors.callGreen,
        ));
      }
      final destination = (meta['destination'] ?? '').toString().trim();
      if (destination.isNotEmpty) {
        items.add(_DraftBadgeItem(icon: Icons.flight_takeoff_rounded, label: destination));
      }
      final doctor = (meta['doctor_or_hospital'] ?? '').toString().trim();
      if (doctor.isNotEmpty) {
        items.add(_DraftBadgeItem(icon: Icons.local_hospital_outlined, label: doctor));
      }
    }

    if (draft['nag_if_incomplete'] == true) {
      items.add(const _DraftBadgeItem(
        icon: Icons.notifications_paused_outlined,
        label: 'Nag ON',
        highlightColor: AppColors.favoriteGold,
      ));
    }

    return items;
  }

  @override
  Widget build(BuildContext context) {
    final title = (draft['title'] ?? '').toString().trim();
    final subtypeLabel = _labelize(draft['task_subtype']?.toString(), fallback: 'Task');
    final displayTitle = title.isNotEmpty ? title : 'Draft $subtypeLabel';
    final badges = _extractBadges();
    final rawNeeds = (missingField ?? '').trim();
    final needs = rawNeeds.contains('_')
        ? (rawNeeds.toLowerCase() == 'due_datetime'
            ? 'Due Date'
            : rawNeeds.toLowerCase() == 'start_datetime'
                ? 'Time'
                : _labelize(rawNeeds))
        : rawNeeds;
    final canCommitNow = canSkip || title.isNotEmpty;

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 8, 14, 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.primaryRed.withValues(alpha: colors.isDark ? 0.65 : 0.45),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryRed.withValues(alpha: colors.isDark ? 0.14 : 0.06),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header: Draft icon + Title + Needs pill
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: colors.accentSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.edit_note_rounded,
                  color: AppColors.primaryRed,
                  size: 18,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.poppins(
                    color: colors.text,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (needs.isNotEmpty) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.favoriteGold.withValues(alpha: colors.isDark ? 0.22 : 0.16),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: AppColors.favoriteGold.withValues(alpha: 0.65),
                    ),
                  ),
                  child: Text(
                    'Needs: $needs',
                    style: AppFonts.poppins(
                      color: colors.isDark
                          ? const Color(0xFFFDE68A)
                          : const Color(0xFFB45309),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),

          if (badges.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: badges.map((item) {
                final chipAccent = item.highlightColor;
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: chipAccent != null
                        ? chipAccent.withValues(alpha: colors.isDark ? 0.2 : 0.12)
                        : colors.panel,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: chipAccent != null
                          ? chipAccent.withValues(alpha: 0.45)
                          : colors.border.withValues(alpha: 0.65),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        item.icon,
                        size: 12,
                        color: chipAccent ?? colors.muted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        item.label,
                        style: AppFonts.poppins(
                          color: chipAccent ?? colors.text,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],

          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: colors.muted,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  minimumSize: const Size(0, 34),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: isBusy ? null : onDiscard,
                child: Text(
                  'Discard',
                  style: AppFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
              if (canCommitNow) ...[
                const SizedBox(width: 8),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primaryRed,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    minimumSize: const Size(0, 34),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: isBusy ? null : onSaveNow,
                  icon: const Icon(Icons.check_rounded, size: 15),
                  label: Text(
                    'Save Now',
                    style: AppFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _DraftBadgeItem {
  final IconData icon;
  final String label;
  final Color? highlightColor;

  const _DraftBadgeItem({
    required this.icon,
    required this.label,
    this.highlightColor,
  });
}
