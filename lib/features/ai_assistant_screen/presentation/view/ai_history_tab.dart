import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/core/constants/app_fonts.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_history_entry_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_language_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/presentation/viewmodel/ai_assistant_viewmodel.dart';
import 'package:smartcard_flutter/features/customize_theme_screen/presentation/viewmodel/theme_viewmodel.dart';

enum _HistoryFilter {
  all('All'),
  completed('Completed'),
  overrides('Overrides'),
  briefings('Briefings');

  final String label;
  const _HistoryFilter(this.label);
}

/// SmartCard-Themed Cloud & Offline Task Audit History Tab.
/// Displays searchable, filterable audit logs for all 7 actions (`CREATED`, `COMPLETED`,
/// `RESCHEDULED`, `CONFLICT_OVERRIDDEN`, `CANCELLED`, `BRIEFING_DELIVERED`, `REOPENED`)
/// cleanly across Light, Dark, and Pure Black themes, with 1-tap Reopen for completed items.
class AiHistoryTab extends ConsumerStatefulWidget {
  const AiHistoryTab({super.key});

  @override
  ConsumerState<AiHistoryTab> createState() => _AiHistoryTabState();
}

class _AiHistoryTabState extends ConsumerState<AiHistoryTab> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  _HistoryFilter _selectedFilter = _HistoryFilter.all;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(aiAssistantViewModelProvider.notifier).loadHistory());
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _matchesFilter(AiHistoryEntryModel entry, _HistoryFilter filter) {
    switch (filter) {
      case _HistoryFilter.all:
        return true;
      case _HistoryFilter.completed:
        return entry.normalizedAction == 'COMPLETED';
      case _HistoryFilter.overrides:
        return entry.normalizedAction == 'CONFLICT_OVERRIDDEN';
      case _HistoryFilter.briefings:
        return entry.normalizedAction == 'BRIEFING_DELIVERED';
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(aiAssistantViewModelProvider);
    final vm = ref.read(aiAssistantViewModelProvider.notifier);
    final colors = ref.watch(themeViewModelProvider).colors;

    final q = _searchQuery.trim().toLowerCase();
    final filtered = state.history.where((entry) {
      if (!_matchesFilter(entry, _selectedFilter)) return false;
      if (q.isEmpty) return true;
      return entry.taskTitle.toLowerCase().contains(q) ||
          (entry.summary ?? '').toLowerCase().contains(q) ||
          entry.actionLabel.toLowerCase().contains(q);
    }).toList();

    final completedTaskIds = state.tasks
        .where((t) => t.status == 'COMPLETED' && t.id != null)
        .map((t) => t.id!)
        .toSet();

    final countAll = state.history.length;
    final countCompleted =
        state.history.where((e) => e.normalizedAction == 'COMPLETED').length;
    final countOverrides =
        state.history.where((e) => e.normalizedAction == 'CONFLICT_OVERRIDDEN').length;
    final countBriefings =
        state.history.where((e) => e.normalizedAction == 'BRIEFING_DELIVERED').length;

    int countFor(_HistoryFilter f) {
      switch (f) {
        case _HistoryFilter.all:
          return countAll;
        case _HistoryFilter.completed:
          return countCompleted;
        case _HistoryFilter.overrides:
          return countOverrides;
        case _HistoryFilter.briefings:
          return countBriefings;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Task History',
                style: AppFonts.poppins(
                  color: colors.text,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Cloud & offline audit log of completed items, reschedules, overrides, and briefings.',
                style: AppFonts.poppins(
                  color: colors.muted,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 12),

              // Search Input
              TextField(
                controller: _searchController,
                onChanged: (val) => setState(() => _searchQuery = val),
                style: AppFonts.poppins(color: colors.text, fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: 'Search history…',
                  hintStyle: AppFonts.poppins(color: colors.muted, fontSize: 13),
                  prefixIcon: Icon(Icons.search_rounded, color: colors.muted, size: 20),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          tooltip: 'Clear search',
                          icon: Icon(Icons.close_rounded, color: colors.muted, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: colors.card,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: colors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: colors.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(color: AppColors.primaryRed, width: 1.5),
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // Horizontal Filter Chips: All / Completed / Overrides / Briefings
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _HistoryFilter.values.map((filter) {
                    final selected = _selectedFilter == filter;
                    final cnt = countFor(filter);
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Material(
                        color: selected ? AppColors.primaryRed : colors.card,
                        borderRadius: BorderRadius.circular(999),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () => setState(() => _selectedFilter = filter),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: selected ? AppColors.primaryRed : colors.border,
                              ),
                            ),
                            child: Text(
                              cnt > 0 ? '${filter.label} ($cnt)' : filter.label,
                              style: AppFonts.poppins(
                                color: selected ? Colors.white : colors.text,
                                fontSize: 12,
                                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // History Cards List
        Expanded(
          child: state.isLoadingHistory && state.history.isEmpty
              ? const Center(
                  child: CircularProgressIndicator(color: AppColors.primaryRed),
                )
              : RefreshIndicator(
                  color: AppColors.primaryRed,
                  onRefresh: () => vm.loadHistory(),
                  child: filtered.isEmpty
                      ? ListView(
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
                          children: [
                            Icon(
                              Icons.history_toggle_off_rounded,
                              size: 46,
                              color: colors.muted,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'No matching history entries yet',
                              textAlign: TextAlign.center,
                              style: AppFonts.poppins(
                                color: colors.text,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Completed tasks, conflict overrides, reschedules, and voice briefings will appear here.',
                              textAlign: TextAlign.center,
                              style: AppFonts.poppins(color: colors.muted, fontSize: 12),
                            ),
                          ],
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 10),
                          itemBuilder: (context, idx) {
                            final entry = filtered[idx];
                            final canReopen = entry.normalizedAction == 'COMPLETED' &&
                                entry.taskId != null &&
                                completedTaskIds.contains(entry.taskId);
                            return AiHistoryEntryCard(
                              entry: entry,
                              colors: colors,
                              canReopen: canReopen,
                              onReopen: canReopen
                                  ? () async {
                                      final ok = await vm.reopenTaskById(entry.taskId!);
                                      if (ok && context.mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'Reopened "${entry.taskTitle}"',
                                              style: AppFonts.poppins(fontSize: 12.5),
                                            ),
                                          ),
                                        );
                                      }
                                    }
                                  : null,
                            );
                          },
                        ),
                ),
        ),
      ],
    );
  }
}

/// Color-coded SmartCard History Entry Card covering all 7 audit actions across Light/Dark/Black.
class AiHistoryEntryCard extends StatelessWidget {
  final AiHistoryEntryModel entry;
  final AppColors colors;
  final bool canReopen;
  final VoidCallback? onReopen;

  const AiHistoryEntryCard({
    super.key,
    required this.entry,
    required this.colors,
    this.canReopen = false,
    this.onReopen,
  });

  ({IconData icon, Color accent}) _visualForAction(String action) {
    switch (action) {
      case 'COMPLETED':
        return (icon: Icons.check_circle_rounded, accent: AppColors.callGreen);
      case 'CONFLICT_OVERRIDDEN':
        return (icon: Icons.warning_amber_rounded, accent: AppColors.favoriteGold);
      case 'BRIEFING_DELIVERED':
        return (icon: Icons.graphic_eq_rounded, accent: AppColors.primaryRed);
      case 'CREATED':
        return (icon: Icons.add_task_rounded, accent: AppColors.smsBlue);
      case 'RESCHEDULED':
        return (icon: Icons.update_rounded, accent: AppColors.emailOrange);
      case 'REOPENED':
        return (icon: Icons.replay_rounded, accent: AppColors.smsBlue);
      case 'CANCELLED':
        return (icon: Icons.cancel_outlined, accent: AppColors.deleteRed);
      default:
        return (icon: Icons.history_rounded, accent: colors.muted);
    }
  }

  @override
  Widget build(BuildContext context) {
    final visual = _visualForAction(entry.normalizedAction);
    final dateStr = entry.createdAt != null
        ? DateFormat('EEE, d MMM • h:mm a').format(entry.createdAt!)
        : 'Just now';
    final langLabel = (entry.languageCode ?? '').trim().isNotEmpty
        ? AiLanguageOption.byCode(entry.languageCode!).nativeName
        : null;

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: entry.normalizedAction == 'CONFLICT_OVERRIDDEN'
              ? AppColors.favoriteGold.withValues(alpha: 0.7)
              : colors.border,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: visual.accent.withValues(alpha: colors.isDark ? 0.2 : 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(visual.icon, color: visual.accent, size: 20),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        entry.taskTitle,
                        style: AppFonts.poppins(
                          color: colors.text,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: visual.accent.withValues(alpha: colors.isDark ? 0.2 : 0.12),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: visual.accent.withValues(alpha: 0.35)),
                      ),
                      child: Text(
                        entry.actionLabel,
                        style: AppFonts.poppins(
                          color: colors.isDark ? colors.text : visual.accent,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                if ((entry.summary ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    entry.summary!.trim(),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.poppins(
                      color: colors.muted,
                      fontSize: 12,
                      height: 1.35,
                    ),
                  ),
                ],
                const SizedBox(height: 7),
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            dateStr,
                            style: AppFonts.poppins(
                              color: colors.muted,
                              fontSize: 11,
                            ),
                          ),
                          if (langLabel != null)
                            Text(
                              '• $langLabel',
                              style: AppFonts.poppins(
                                color: AppColors.primaryRed,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (canReopen && onReopen != null)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.primaryRed,
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: onReopen,
                        icon: const Icon(Icons.replay_rounded, size: 14),
                        label: Text(
                          'Reopen',
                          style: AppFonts.poppins(fontSize: 11.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
