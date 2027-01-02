import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/core/constants/app_fonts.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_language_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_task_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/presentation/view/widgets/add_edit_ai_task_dialog.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/presentation/viewmodel/ai_assistant_viewmodel.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/services/calendar_conflict_service.dart';
import 'package:smartcard_flutter/features/customize_theme_screen/presentation/viewmodel/theme_viewmodel.dart';

/// Executive 2-Track Schedule Tab inside SmartCard AI Hub:
/// - Editorial Hero Card with localized greeting, 3 KPI pills, Calendar Sync pill, Voice & Call Briefing buttons
/// - Responsive 2-column (tablets >= 700px) / stacked (phones) layout:
///   * Track 1: Fixed-Time Events + deduplicated External Device/Google Calendar Events
///   * Track 2: Flexible Todos sorted Urgent -> High -> Medium -> Low
class AiScheduleTab extends ConsumerWidget {
  final VoidCallback onOpenVoiceSheet;

  const AiScheduleTab({
    super.key,
    required this.onOpenVoiceSheet,
  });

  static int _priorityRank(String raw) {
    switch (raw.toUpperCase()) {
      case 'URGENT':
        return 0;
      case 'HIGH':
        return 1;
      case 'MEDIUM':
        return 2;
      default:
        return 3;
    }
  }

  static String _labelize(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return '';
    if (s.toUpperCase() == 'IN_PERSON') return 'In-person';
    if (s.toUpperCase() == 'FOLLOW_UP') return 'Follow-up';
    return s
        .toLowerCase()
        .split('_')
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  static String _shortGreeting(AiLanguageOption lang) {
    switch (lang.code) {
      case 'ta-IN':
        return 'வணக்கம்';
      case 'ml-IN':
        return 'നമസ്കാരം';
      case 'hi-IN':
      case 'mr-IN':
        return 'नमस्ते';
      case 'te-IN':
        return 'నమస్కారం';
      case 'kn-IN':
        return 'ನಮಸ್ಕಾರ';
      case 'bn-IN':
        return 'নমস্কার';
      case 'gu-IN':
        return 'નમસ્તે';
      case 'pa-IN':
        return 'ਸਤ ਸ੍ਰੀ ਅਕਾਲ';
      default:
        final hour = DateTime.now().hour;
        if (hour < 12) return 'Good morning';
        if (hour < 17) return 'Good afternoon';
        return 'Good evening';
    }
  }

  static String _formatBriefingHHmm(String raw) {
    final parts = raw.split(':');
    if (parts.length < 2) return '08:30';
    final h = int.tryParse(parts[0]) ?? 8;
    final m = int.tryParse(parts[1]) ?? 30;
    final dt = DateTime(2026, 1, 1, h.clamp(0, 23), m.clamp(0, 59));
    return DateFormat('h:mm a').format(dt);
  }

  void _openAddEditModal(
    BuildContext context,
    WidgetRef ref, {
    required String initialType,
    AiTaskModel? existingTask,
  }) {
    final state = ref.read(aiAssistantViewModelProvider);
    final vm = ref.read(aiAssistantViewModelProvider.notifier);
    AddEditAiTaskDialog.show(
      context,
      initialType: initialType,
      existingTask: existingTask,
      defaultReminderMinutes: state.preferences.defaultReminderMinutes,
      onCheckConflict: (start, end, excludeId) =>
          vm.checkLiveConflict(start, end, excludeTaskId: excludeId),
      onSave: (task, isEdit) async {
        await vm.saveManualTask(task, isEdit: isEdit);
      },
    );
  }

  void _openQuickLanguagePicker(BuildContext context, WidgetRef ref, AppColors colors) {
    final state = ref.read(aiAssistantViewModelProvider);
    final vm = ref.read(aiAssistantViewModelProvider.notifier);
    final langs = state.languages.isNotEmpty ? state.languages : AiLanguageOption.defaults;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(color: colors.border),
        ),
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: colors.muted.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              Text(
                'Choose AI Language',
                style: AppFonts.poppins(
                  color: colors.text,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: langs.map((lang) {
                  final selected = lang.code.toLowerCase() ==
                      state.preferences.preferredLanguage.toLowerCase();
                  return ChoiceChip(
                    label: Text('${lang.nativeName} (${lang.englishName.split(' ').first})'),
                    selected: selected,
                    selectedColor: AppColors.primaryRed,
                    backgroundColor: colors.panel,
                    side: BorderSide(
                      color: selected ? AppColors.primaryRed : colors.border,
                    ),
                    labelStyle: AppFonts.poppins(
                      color: selected ? Colors.white : colors.text,
                      fontSize: 12,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                    onSelected: (_) {
                      vm.selectLanguageQuick(lang);
                      Navigator.of(ctx).pop();
                    },
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _triggerCallPreview(
    BuildContext context,
    WidgetRef ref,
    AiTaskModel? task,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final vm = ref.read(aiAssistantViewModelProvider.notifier);
    final script = await vm.triggerCallAlertPreview(task);
    if (script != null && script.isNotEmpty) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            script,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: AppFonts.poppins(fontSize: 12.5),
          ),
          duration: const Duration(seconds: 4),
          action: SnackBarAction(
            label: 'Stop',
            textColor: Colors.amberAccent,
            onPressed: () => vm.stopVoice(),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(aiAssistantViewModelProvider);
    final vm = ref.read(aiAssistantViewModelProvider.notifier);
    final colors = ref.watch(themeViewModelProvider).colors;
    final activeLang = vm.activeLanguage;

    final pendingFixed = state.tasks
        .where((t) =>
            t.type == 'FIXED_EVENT' &&
            (t.status == 'PENDING' || t.status == 'IN_PROGRESS'))
        .toList()
      ..sort((a, b) {
        final am = a.startDatetime?.millisecondsSinceEpoch ?? 9999999999999;
        final bm = b.startDatetime?.millisecondsSinceEpoch ?? 9999999999999;
        return am.compareTo(bm);
      });

    final syncedExternalIds = pendingFixed
        .map((t) => (t.externalCalendarEventId ?? '').trim())
        .where((id) => id.isNotEmpty)
        .toSet();

    final unlinkedExternal = state.externalEvents
        .where((e) => !syncedExternalIds.contains(e.calendarEventId))
        .toList();

    final pendingTodos = state.tasks
        .where((t) =>
            t.type != 'FIXED_EVENT' &&
            (t.status == 'PENDING' || t.status == 'IN_PROGRESS'))
        .toList()
      ..sort((a, b) => _priorityRank(a.priority).compareTo(_priorityRank(b.priority)));

    final totalFixedCount = pendingFixed.length + unlinkedExternal.length;
    final dateHeader = DateFormat('EEEE, d MMM').format(DateTime.now()).toUpperCase();
    final briefingLabel = state.preferences.dailyBriefingEnabled
        ? _formatBriefingHHmm(state.preferences.dailyBriefingTime)
        : 'Off';

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 700;

        return RefreshIndicator(
          color: AppColors.primaryRed,
          onRefresh: () => vm.loadTasks(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
            children: [
              // 1. SmartCard Editorial Hero Card
              _EditorialHeroCard(
                dateHeader: dateHeader,
                greeting: _shortGreeting(activeLang),
                languageLabel: activeLang.nativeName,
                fixedCount: totalFixedCount,
                todoCount: pendingTodos.length,
                briefingLabel: briefingLabel,
                calendarConnected: state.calendarPermissionGranted,
                calendarSyncing: state.isCalendarSyncing,
                isBusy: state.isSending,
                colors: colors,
                onLanguageTap: () => _openQuickLanguagePicker(context, ref, colors),
                onCalendarTap: () async {
                  if (state.calendarPermissionGranted) {
                    await vm.refreshExternalCalendarEvents(requestPermission: false);
                  } else {
                    await vm.toggleCalendarSync(true);
                  }
                },
                onVoiceBriefing: () => vm.playDailyBriefing(),
                onCallBriefing: () => _triggerCallPreview(context, ref, null),
              ),

              if (state.errorMessage != null && state.errorMessage!.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppColors.deleteRed.withValues(alpha: colors.isDark ? 0.2 : 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.deleteRed.withValues(alpha: 0.45)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline_rounded, color: AppColors.deleteRed, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          state.errorMessage!,
                          style: AppFonts.poppins(
                            color: colors.isDark ? colors.danger : const Color(0xFF991B1B),
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 16),

              if (state.isLoadingTasks && state.tasks.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(
                    child: CircularProgressIndicator(color: AppColors.primaryRed),
                  ),
                )
              else if (isWide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        children: [
                          _SectionHeader(
                            title: 'Fixed-Time Events',
                            count: totalFixedCount,
                            accentColor: AppColors.primaryRed,
                            colors: colors,
                            onAdd: () => _openAddEditModal(
                              context,
                              ref,
                              initialType: 'FIXED_EVENT',
                            ),
                          ),
                          const SizedBox(height: 10),
                          ..._buildFixedSectionItems(
                            context,
                            ref,
                            pendingFixed,
                            unlinkedExternal,
                            colors,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        children: [
                          _SectionHeader(
                            title: 'Flexible Todos',
                            count: pendingTodos.length,
                            accentColor: AppColors.smsBlue,
                            colors: colors,
                            onAdd: () => _openAddEditModal(
                              context,
                              ref,
                              initialType: 'FLEXIBLE_TODO',
                            ),
                          ),
                          const SizedBox(height: 10),
                          ..._buildTodoSectionItems(context, ref, pendingTodos, colors),
                        ],
                      ),
                    ),
                  ],
                )
              else ...[
                // Track 1: Fixed-Time Events
                _SectionHeader(
                  title: 'Fixed-Time Events',
                  count: totalFixedCount,
                  accentColor: AppColors.primaryRed,
                  colors: colors,
                  onAdd: () => _openAddEditModal(
                    context,
                    ref,
                    initialType: 'FIXED_EVENT',
                  ),
                ),
                const SizedBox(height: 10),
                ..._buildFixedSectionItems(
                  context,
                  ref,
                  pendingFixed,
                  unlinkedExternal,
                  colors,
                ),

                const SizedBox(height: 20),

                // Track 2: Flexible Todos
                _SectionHeader(
                  title: 'Flexible Todos',
                  count: pendingTodos.length,
                  accentColor: AppColors.smsBlue,
                  colors: colors,
                  onAdd: () => _openAddEditModal(
                    context,
                    ref,
                    initialType: 'FLEXIBLE_TODO',
                  ),
                ),
                const SizedBox(height: 10),
                ..._buildTodoSectionItems(context, ref, pendingTodos, colors),
              ],
            ],
          ),
        );
      },
    );
  }

  List<Widget> _buildFixedSectionItems(
    BuildContext context,
    WidgetRef ref,
    List<AiTaskModel> fixedTasks,
    List<CalendarExternalEvent> externalEvents,
    AppColors colors,
  ) {
    final vm = ref.read(aiAssistantViewModelProvider.notifier);
    if (fixedTasks.isEmpty && externalEvents.isEmpty) {
      return [
        _EmptyTrackCard(
          title: 'No fixed-time meetings yet',
          subtitle:
              'Tap the mic and say "Schedule client call tomorrow at 4 PM" — SmartCard checks your calendar automatically.',
          colors: colors,
          onVoiceTap: onOpenVoiceSheet,
        ),
      ];
    }

    return [
      for (final task in fixedTasks)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _FixedEventCard(
            task: task,
            colors: colors,
            onTap: () => _openAddEditModal(
              context,
              ref,
              initialType: 'FIXED_EVENT',
              existingTask: task,
            ),
            onAlarmPreview: () => _triggerCallPreview(context, ref, task),
            onComplete: () => vm.toggleTaskCompleted(task),
            onDelete: () => vm.deleteTask(task),
          ),
        ),
      for (final ext in externalEvents)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _ExternalCalendarEventCard(event: ext, colors: colors),
        ),
    ];
  }

  List<Widget> _buildTodoSectionItems(
    BuildContext context,
    WidgetRef ref,
    List<AiTaskModel> todos,
    AppColors colors,
  ) {
    final vm = ref.read(aiAssistantViewModelProvider.notifier);
    if (todos.isEmpty) {
      return [
        _EmptyTrackCard(
          title: 'Your flexible todo list is clear',
          subtitle:
              'Capture prioritized tasks & bills anytime by voice in Tamil, Hindi, Malayalam, or English.',
          colors: colors,
          onVoiceTap: onOpenVoiceSheet,
        ),
      ];
    }

    return [
      for (final todo in todos)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _FlexibleTodoCard(
            task: todo,
            colors: colors,
            onTap: () => _openAddEditModal(
              context,
              ref,
              initialType: 'FLEXIBLE_TODO',
              existingTask: todo,
            ),
            onComplete: () => vm.toggleTaskCompleted(todo),
            onDelete: () => vm.deleteTask(todo),
          ),
        ),
    ];
  }
}

class _EditorialHeroCard extends StatelessWidget {
  final String dateHeader;
  final String greeting;
  final String languageLabel;
  final int fixedCount;
  final int todoCount;
  final String briefingLabel;
  final bool calendarConnected;
  final bool calendarSyncing;
  final bool isBusy;
  final AppColors colors;
  final VoidCallback onLanguageTap;
  final VoidCallback onCalendarTap;
  final VoidCallback onVoiceBriefing;
  final VoidCallback onCallBriefing;

  const _EditorialHeroCard({
    required this.dateHeader,
    required this.greeting,
    required this.languageLabel,
    required this.fixedCount,
    required this.todoCount,
    required this.briefingLabel,
    required this.calendarConnected,
    required this.calendarSyncing,
    required this.isBusy,
    required this.colors,
    required this.onLanguageTap,
    required this.onCalendarTap,
    required this.onVoiceBriefing,
    required this.onCallBriefing,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.primaryRed.withValues(alpha: colors.isDark ? 0.4 : 0.25),
          width: 1.2,
        ),
        boxShadow: colors.isDark
            ? null
            : [
                BoxShadow(
                  color: AppColors.primaryRed.withValues(alpha: 0.06),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Date + Greeting + 1-Tap Language Pill
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      dateHeader,
                      style: AppFonts.poppins(
                        color: AppColors.primaryRed,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      greeting,
                      style: AppFonts.poppins(
                        color: colors.text,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        height: 1.15,
                      ),
                    ),
                  ],
                ),
              ),
              Material(
                color: colors.panel,
                borderRadius: BorderRadius.circular(999),
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: onLanguageTap,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: colors.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.translate_rounded,
                          size: 15,
                          color: AppColors.primaryRed,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          languageLabel,
                          style: AppFonts.poppins(
                            color: colors.text,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // 3 KPI Summary Pills
          Row(
            children: [
              Expanded(
                child: _KpiPill(
                  value: '$fixedCount',
                  label: 'Fixed Events',
                  accent: AppColors.primaryRed,
                  colors: colors,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _KpiPill(
                  value: '$todoCount',
                  label: 'Flexible Todos',
                  accent: AppColors.smsBlue,
                  colors: colors,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _KpiPill(
                  value: briefingLabel,
                  label: 'Briefing Time',
                  accent: AppColors.favoriteGold,
                  colors: colors,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Calendar Sync Status Pill
          Material(
            color: colors.panel,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onCalendarTap,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colors.border),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.calendar_month_rounded,
                      size: 18,
                      color: calendarConnected ? AppColors.callGreen : AppColors.favoriteGold,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        calendarSyncing
                            ? 'Syncing Device / Google Calendar…'
                            : (calendarConnected
                                ? 'Device Calendar connected • Auto-clash guard on'
                                : 'Tap to connect Calendar & enable auto-clash guard'),
                        style: AppFonts.poppins(
                          color: colors.text,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    if (calendarSyncing)
                      const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.primaryRed,
                        ),
                      )
                    else
                      Icon(Icons.sync_rounded, size: 17, color: colors.muted),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Dual Action Buttons: Voice Briefing + Call Briefing
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primaryRed,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                  ),
                  onPressed: isBusy ? null : onVoiceBriefing,
                  icon: const Icon(Icons.graphic_eq_rounded, size: 18),
                  label: Text(
                    'Voice Briefing',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primaryRed,
                    side: BorderSide(
                      color: AppColors.primaryRed.withValues(alpha: 0.65),
                      width: 1.2,
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                  ),
                  onPressed: isBusy ? null : onCallBriefing,
                  icon: const Icon(Icons.call_rounded, size: 17),
                  label: Text(
                    'Call Briefing',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _KpiPill extends StatelessWidget {
  final String value;
  final String label;
  final Color accent;
  final AppColors colors;

  const _KpiPill({
    required this.value,
    required this.label,
    required this.accent,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: colors.isDark ? 0.16 : 0.09),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppFonts.poppins(
              color: colors.isDark ? colors.text : accent,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppFonts.poppins(
              color: colors.muted,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final int count;
  final Color accentColor;
  final AppColors colors;
  final VoidCallback onAdd;

  const _SectionHeader({
    required this.title,
    required this.count,
    required this.accentColor,
    required this.colors,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          title,
          style: AppFonts.poppins(
            color: colors.text,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: colors.isDark ? 0.22 : 0.12),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            '$count',
            style: AppFonts.poppins(
              color: accentColor,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const Spacer(),
        Material(
          color: AppColors.primaryRed.withValues(alpha: colors.isDark ? 0.2 : 0.1),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onAdd,
            child: const Padding(
              padding: EdgeInsets.all(6),
              child: Icon(Icons.add_rounded, color: AppColors.primaryRed, size: 20),
            ),
          ),
        ),
      ],
    );
  }
}

class _FixedEventCard extends StatelessWidget {
  final AiTaskModel task;
  final AppColors colors;
  final VoidCallback onTap;
  final VoidCallback onAlarmPreview;
  final VoidCallback onComplete;
  final VoidCallback onDelete;

  const _FixedEventCard({
    required this.task,
    required this.colors,
    required this.onTap,
    required this.onAlarmPreview,
    required this.onComplete,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final timeFmt = DateFormat('h:mm a');
    final dayFmt = DateFormat('EEE, d MMM');
    final startStr = task.startDatetime != null ? timeFmt.format(task.startDatetime!) : 'Unscheduled';
    final endDt = task.endDatetime ??
        (task.startDatetime?.add(Duration(minutes: task.durationMinutes)));
    final endStr = endDt != null ? timeFmt.format(endDt) : null;
    final dayStr = task.startDatetime != null ? dayFmt.format(task.startDatetime!) : null;
    final isOverride = task.conflictOverridden;
    final railColor = isOverride ? AppColors.favoriteGold : AppColors.primaryRed;

    return Material(
      color: colors.card,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isOverride ? AppColors.favoriteGold : colors.border,
              width: isOverride ? 1.5 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 4,
                    height: 62,
                    decoration: BoxDecoration(
                      color: railColor,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              endStr != null ? '$startStr – $endStr' : startStr,
                              style: AppFonts.poppins(
                                color: AppColors.primaryRed,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (dayStr != null) ...[
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  '• $dayStr',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppFonts.poppins(
                                    color: colors.muted,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          task.title,
                          style: AppFonts.poppins(
                            color: colors.text,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (task.participants.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            'With ${task.participantsText}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppFonts.poppins(color: colors.muted, fontSize: 12),
                          ),
                        ],
                        if ((task.location ?? '').trim().isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            task.location!.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppFonts.poppins(color: colors.muted, fontSize: 12),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (task.calendarSynced)
                              _MetaPill(
                                label: 'Calendar Synced',
                                accent: AppColors.callGreen,
                                colors: colors,
                              ),
                            if (isOverride)
                              _MetaPill(
                                label: 'Conflict Overridden',
                                accent: AppColors.favoriteGold,
                                icon: Icons.warning_amber_rounded,
                                colors: colors,
                              ),
                            if (task.category != 'GENERAL')
                              _MetaPill(
                                label: AiScheduleTab._labelize(task.category),
                                accent: AppColors.primaryRed,
                                colors: colors,
                              ),
                            if (task.meetingFormat != 'NONE')
                              _MetaPill(
                                label: AiScheduleTab._labelize(task.meetingFormat),
                                colors: colors,
                              ),
                            if (task.recurrence != 'NONE')
                              _MetaPill(
                                label: AiScheduleTab._labelize(task.recurrence),
                                colors: colors,
                              ),
                            _MetaPill(
                              label: '${task.reminderMinutesBefore}m alert',
                              colors: colors,
                            ),
                            if (task.nagIfIncomplete)
                              _MetaPill(
                                label: 'Nag ON',
                                accent: AppColors.favoriteGold,
                                colors: colors,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Call Alert Preview',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(
                          Icons.alarm_rounded,
                          color: AppColors.favoriteGold,
                          size: 20,
                        ),
                        onPressed: onAlarmPreview,
                      ),
                      IconButton(
                        tooltip: 'Mark Complete',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(
                          Icons.check_circle_outline_rounded,
                          color: AppColors.callGreen,
                          size: 20,
                        ),
                        onPressed: onComplete,
                      ),
                      IconButton(
                        tooltip: 'Delete',
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          color: colors.muted,
                          size: 19,
                        ),
                        onPressed: onDelete,
                      ),
                    ],
                  ),
                ],
              ),
              if ((task.linkedContactPhone ?? '').trim().isNotEmpty) ...[
                Divider(height: 16, color: colors.border.withValues(alpha: 0.6)),
                Row(
                  children: [
                    Icon(Icons.person_outline_rounded, size: 15, color: colors.muted),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        task.linkedContactName ?? task.linkedContactPhone!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.poppins(
                          color: colors.text,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.callGreen,
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: const Icon(Icons.call_rounded, size: 14),
                      label: Text(
                        'Call',
                        style: AppFonts.poppins(fontSize: 11.5, fontWeight: FontWeight.w600),
                      ),
                      onPressed: () => launchUrl(
                        Uri(scheme: 'tel', path: task.linkedContactPhone!.trim()),
                      ),
                    ),
                    const SizedBox(width: 4),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.whatsappGreen,
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: const Icon(Icons.chat_rounded, size: 14),
                      label: Text(
                        'WhatsApp',
                        style: AppFonts.poppins(fontSize: 11.5, fontWeight: FontWeight.w600),
                      ),
                      onPressed: () {
                        final digits =
                            task.linkedContactPhone!.replaceAll(RegExp(r'\D'), '');
                        launchUrl(
                          Uri.parse('https://wa.me/$digits'),
                          mode: LaunchMode.externalApplication,
                        );
                      },
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ExternalCalendarEventCard extends StatelessWidget {
  final CalendarExternalEvent event;
  final AppColors colors;

  const _ExternalCalendarEventCard({
    required this.event,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    final timeFmt = DateFormat('h:mm a');
    final dayFmt = DateFormat('EEE, d MMM');

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: colors.panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.callGreen.withValues(alpha: colors.isDark ? 0.2 : 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.event_rounded, color: AppColors.callGreen, size: 19),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${timeFmt.format(event.start)} – ${timeFmt.format(event.end)} • ${dayFmt.format(event.start)}',
                  style: AppFonts.poppins(
                    color: AppColors.callGreen,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  event.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.poppins(
                    color: colors.text,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'Synced from ${event.calendarName}',
                  style: AppFonts.poppins(color: colors.muted, fontSize: 11.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FlexibleTodoCard extends StatelessWidget {
  final AiTaskModel task;
  final AppColors colors;
  final VoidCallback onTap;
  final VoidCallback onComplete;
  final VoidCallback onDelete;

  const _FlexibleTodoCard({
    required this.task,
    required this.colors,
    required this.onTap,
    required this.onComplete,
    required this.onDelete,
  });

  Color _priorityAccent(String raw) {
    switch (raw.toUpperCase()) {
      case 'URGENT':
        return AppColors.primaryRed;
      case 'HIGH':
        return AppColors.favoriteGold;
      case 'MEDIUM':
        return AppColors.smsBlue;
      default:
        return colors.muted;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pColor = _priorityAccent(task.priority);
    final dueFmt = DateFormat('EEE, d MMM');

    return Material(
      color: colors.card,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(6, 10, 8, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colors.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconButton(
                tooltip: 'Mark Complete',
                icon: Icon(
                  Icons.radio_button_unchecked_rounded,
                  color: pColor,
                  size: 22,
                ),
                onPressed: onComplete,
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.title,
                        style: AppFonts.poppins(
                          color: colors.text,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if ((task.description ?? '').trim().isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          task.description!.trim(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppFonts.poppins(color: colors.muted, fontSize: 12),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _MetaPill(
                            label: AiScheduleTab._labelize(task.priority),
                            accent: pColor,
                            colors: colors,
                          ),
                          if (task.category != 'GENERAL')
                            _MetaPill(
                              label: AiScheduleTab._labelize(task.category),
                              accent: AppColors.primaryRed,
                              colors: colors,
                            ),
                          if (task.dueDatetime != null)
                            _MetaPill(
                              label: 'Due ${dueFmt.format(task.dueDatetime!)}',
                              accent: AppColors.favoriteGold,
                              colors: colors,
                            ),
                          _MetaPill(
                            label: AiScheduleTab._labelize(task.preferredWindow),
                            colors: colors,
                          ),
                          if (task.recurrence != 'NONE')
                            _MetaPill(
                              label: AiScheduleTab._labelize(task.recurrence),
                              colors: colors,
                            ),
                          if (task.estimatedMinutes != null)
                            _MetaPill(
                              label: '${task.estimatedMinutes}m',
                              colors: colors,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Delete',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.delete_outline_rounded, color: colors.muted, size: 19),
                onPressed: onDelete,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  final String label;
  final Color? accent;
  final IconData? icon;
  final AppColors colors;

  const _MetaPill({
    required this.label,
    required this.colors,
    this.accent,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final bg = accent != null
        ? accent!.withValues(alpha: colors.isDark ? 0.2 : 0.12)
        : colors.panel;
    final fg = accent ?? colors.muted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: accent != null
              ? accent!.withValues(alpha: 0.35)
              : colors.border.withValues(alpha: 0.6),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: fg),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: AppFonts.poppins(
              color: accent != null
                  ? (colors.isDark ? colors.text : accent)
                  : colors.text,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyTrackCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final AppColors colors;
  final VoidCallback onVoiceTap;

  const _EmptyTrackCard({
    required this.title,
    required this.subtitle,
    required this.colors,
    required this.onVoiceTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: AppFonts.poppins(
              color: colors.text,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: AppFonts.poppins(
              color: colors.muted,
              fontSize: 12,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primaryRed,
              side: BorderSide(color: AppColors.primaryRed.withValues(alpha: 0.55)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
            ),
            onPressed: onVoiceTap,
            icon: const Icon(Icons.mic_rounded, size: 16),
            label: Text(
              'Speak to SmartCard AI',
              style: AppFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
