import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/core/constants/app_fonts.dart';
import 'package:smartcard_flutter/core/widgets/master_app_bar.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_language_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/presentation/viewmodel/ai_assistant_viewmodel.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/services/calendar_conflict_service.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/services/call_alert_bridge_service.dart';
import 'package:smartcard_flutter/features/customize_theme_screen/presentation/viewmodel/theme_viewmodel.dart';

/// Standalone SmartCard-themed AI Voice & Briefing Settings screen using [MasterAppBar].
class AiSettingsScreen extends ConsumerWidget {
  const AiSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = ref.watch(themeViewModelProvider).colors;
    return Scaffold(
      backgroundColor: colors.backgroundStart,
      appBar: const MasterAppBar(
        titleText: 'Bheem AI Settings',
        showBackButton: true,
        showProfile: false,
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [colors.backgroundStart, colors.backgroundEnd],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: const AiSettingsBody(),
      ),
    );
  }
}

/// Reusable SmartCard-themed AI Settings Body embedded inside [AiHubScreen] Settings tab
/// and [AiSettingsScreen]. Fully theme-aware across Light, Dark, and Pure Black modes.
class AiSettingsBody extends ConsumerStatefulWidget {
  const AiSettingsBody({super.key});

  @override
  ConsumerState<AiSettingsBody> createState() => _AiSettingsBodyState();
}

class _AiSettingsBodyState extends ConsumerState<AiSettingsBody> {
  bool _hasCalendarPermission = false;
  bool _canScheduleExactAlarms = true;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      await ref.read(aiAssistantViewModelProvider.notifier).bootstrap();
      final granted = await CalendarConflictService().hasCalendarPermission();
      final exactAlarms = await CallAlertBridgeService().canScheduleExactAlarms();
      if (mounted) {
        setState(() {
          _hasCalendarPermission = granted;
          _canScheduleExactAlarms = exactAlarms;
        });
      }
    });
  }

  TimeOfDay _parseBriefingTime(String raw) {
    final parts = raw.split(':');
    final h = (parts.isNotEmpty ? int.tryParse(parts[0]) : null)?.clamp(0, 23) ?? 8;
    final m = (parts.length > 1 ? int.tryParse(parts[1]) : null)?.clamp(0, 59) ?? 30;
    return TimeOfDay(hour: h, minute: m);
  }

  String _formatBriefingTimeForApi(TimeOfDay tod) {
    final hh = tod.hour.toString().padLeft(2, '0');
    final mm = tod.minute.toString().padLeft(2, '0');
    return '$hh:$mm:00';
  }

  Future<void> _pickBriefingTime(String currentRaw) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _parseBriefingTime(currentRaw),
    );
    if (picked == null || !mounted) return;
    final vm = ref.read(aiAssistantViewModelProvider.notifier);
    final prefs = ref.read(aiAssistantViewModelProvider).preferences;
    await vm.updatePreferences(
      prefs.copyWith(
        dailyBriefingTime: _formatBriefingTimeForApi(picked),
        dailyBriefingEnabled: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(aiAssistantViewModelProvider);
    final vm = ref.read(aiAssistantViewModelProvider.notifier);
    final colors = ref.watch(themeViewModelProvider).colors;
    final prefs = state.preferences;
    final activeLang = AiLanguageOption.byCode(prefs.preferredLanguage);
    final briefingTod = _parseBriefingTime(prefs.dailyBriefingTime);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
      children: [
        // 0. Bheem AI Access Badge (Unlimited Daily Turns)
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: colors.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: AppColors.primaryRed.withValues(alpha: colors.isDark ? 0.55 : 0.3),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Bheem AI Assistant',
                      style: AppFonts.poppins(
                        color: colors.text,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'All 10 Indian languages • Unlimited daily access',
                      style: AppFonts.poppins(color: colors.muted, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.callGreen.withValues(alpha: colors.isDark ? 0.22 : 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppColors.callGreen.withValues(alpha: 0.5)),
                ),
                child: Text(
                  'Unlimited',
                  style: AppFonts.poppins(
                    color: AppColors.callGreen,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),

        // 1. Voice Language Picker (10 Indian Languages)
        _SectionCard(
          title: 'Bheem Voice Language',
          subtitle: 'Voice recognition, Bheem replies & daily briefing language',
          colors: colors,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: state.languages.map((lang) {
                  final selected =
                      lang.code.toLowerCase() == prefs.preferredLanguage.toLowerCase();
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
                    onSelected: (_) => vm.updateLanguage(lang.code),
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              Text(
                'Greeting: "${activeLang.greeting}"',
                style: AppFonts.poppins(
                  fontSize: 12,
                  color: colors.muted,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 2. Speech Rate & Hands-Free Mode
        _SectionCard(
          title: 'Voice & Hands-Free Mode',
          subtitle: 'Adjust Text-to-Speech speed and automatic follow-up listening',
          colors: colors,
          child: Column(
            children: [
              Row(
                children: [
                  Text(
                    'Speech Speed',
                    style: AppFonts.poppins(
                      color: colors.text,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${prefs.speechRate.toStringAsFixed(2)}x',
                    style: AppFonts.poppins(
                      color: AppColors.primaryRed,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
              Slider(
                value: prefs.speechRate.clamp(0.6, 1.6),
                min: 0.6,
                max: 1.6,
                divisions: 10,
                activeColor: AppColors.primaryRed,
                onChanged: (v) {
                  vm.updatePreferences(
                    prefs.copyWith(speechRate: double.parse(v.toStringAsFixed(2))),
                  );
                },
              ),
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.volume_up_rounded, size: 17),
                  label: Text(
                    'Test Voice',
                    style: AppFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primaryRed,
                    side: const BorderSide(color: AppColors.primaryRed),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () => vm.previewVoice(
                    languageCode: prefs.preferredLanguage,
                    speechRate: prefs.speechRate,
                  ),
                ),
              ),
              Divider(height: 20, color: colors.border.withValues(alpha: 0.6)),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeTrackColor: AppColors.primaryRed,
                title: Text(
                  'Hands-Free Auto-Listen',
                  style: AppFonts.poppins(
                    color: colors.text,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  'Automatically open microphone after AI asks a follow-up question',
                  style: AppFonts.poppins(color: colors.muted, fontSize: 12),
                ),
                value: prefs.autoListen,
                onChanged: (val) => vm.updatePreferences(prefs.copyWith(autoListen: val)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 3. Daily Morning Voice Briefing & Call Alerts
        _SectionCard(
          title: 'Daily Morning Voice Briefing',
          subtitle: 'Scheduled morning briefing & incoming call-style reminders',
          colors: colors,
          child: Column(
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeTrackColor: AppColors.primaryRed,
                title: Text(
                  'Enable Daily Briefing',
                  style: AppFonts.poppins(
                    color: colors.text,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  prefs.dailyBriefingEnabled
                      ? 'Scheduled every day at ${briefingTod.format(context)}'
                      : 'Turn on to get a morning schedule & card summary alert',
                  style: AppFonts.poppins(color: colors.muted, fontSize: 12),
                ),
                value: prefs.dailyBriefingEnabled,
                onChanged: (val) =>
                    vm.updatePreferences(prefs.copyWith(dailyBriefingEnabled: val)),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.alarm_rounded, color: AppColors.primaryRed),
                title: Text(
                  'Briefing Time',
                  style: AppFonts.poppins(
                    color: colors.text,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  briefingTod.format(context),
                  style: AppFonts.poppins(color: colors.muted, fontSize: 12.5),
                ),
                trailing: TextButton(
                  onPressed: () => _pickBriefingTime(prefs.dailyBriefingTime),
                  child: Text(
                    'Change',
                    style: AppFonts.poppins(
                      color: AppColors.primaryRed,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeTrackColor: AppColors.primaryRed,
                title: Text(
                  'Incoming Call-Style Alerts',
                  style: AppFonts.poppins(
                    color: colors.text,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  'Ring like an incoming call on lock screen with Answer, Snooze & voice readout',
                  style: AppFonts.poppins(color: colors.muted, fontSize: 12),
                ),
                value: prefs.callAlertEnabled,
                onChanged: (val) =>
                    vm.updatePreferences(prefs.copyWith(callAlertEnabled: val)),
              ),
              if (!_canScheduleExactAlarms)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppColors.favoriteGold.withValues(alpha: colors.isDark ? 0.16 : 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.favoriteGold.withValues(alpha: 0.6)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.alarm_on_rounded, color: AppColors.favoriteGold, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Allow Exact Alarms for on-the-second call alerts.',
                          style: AppFonts.poppins(color: colors.text, fontSize: 11.5),
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          await CallAlertBridgeService().openExactAlarmSettings();
                          final updated = await CallAlertBridgeService().canScheduleExactAlarms();
                          if (mounted) setState(() => _canScheduleExactAlarms = updated);
                        },
                        child: Text(
                          'Allow',
                          style: AppFonts.poppins(
                            color: AppColors.primaryRed,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primaryRed,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.ring_volume_rounded, size: 18),
                  label: Text(
                    'Preview Incoming Call Alert & Voice Briefing',
                    style: AppFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                  onPressed: state.isSending ? null : () => vm.triggerCallAlertPreview(null),
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primaryRed,
                    side: BorderSide(color: AppColors.primaryRed.withValues(alpha: 0.65)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.record_voice_over_rounded, size: 17),
                  label: Text(
                    'Play Briefing Now',
                    style: AppFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                  onPressed: state.isSending ? null : () => vm.playDailyBriefing(),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 4. Device Calendar Conflict Detection & Lead Time
        _SectionCard(
          title: 'Device Calendar Conflict Detection',
          subtitle: 'Check phone calendar busy slots before booking & sync confirmed meetings',
          colors: colors,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeTrackColor: AppColors.primaryRed,
                title: Text(
                  'Calendar Sync & Conflict Check',
                  style: AppFonts.poppins(
                    color: colors.text,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  _hasCalendarPermission
                      ? 'Calendar permission granted'
                      : 'Will request device calendar access when enabled',
                  style: AppFonts.poppins(color: colors.muted, fontSize: 12),
                ),
                value: prefs.calendarSyncEnabled,
                onChanged: (val) async {
                  final messenger = ScaffoldMessenger.of(context);
                  final ok = await vm.toggleCalendarSync(val);
                  final granted = await CalendarConflictService().hasCalendarPermission();
                  if (!mounted) return;
                  setState(() => _hasCalendarPermission = granted);
                  if (val && !ok) {
                    messenger.showSnackBar(
                      const SnackBar(
                        content:
                            Text('Calendar permission is needed to detect meeting conflicts.'),
                      ),
                    );
                  }
                },
              ),

              // Target Calendar Picker (persisted in PostgreSQL `selected_calendar_id` & `selected_calendar_name`)
              if (_hasCalendarPermission || state.calendarPermissionGranted) ...[
                Divider(height: 18, color: colors.border.withValues(alpha: 0.6)),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Target Calendar',
                            style: AppFonts.poppins(
                              color: colors.text,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            (prefs.selectedCalendarName ?? '').trim().isNotEmpty
                                ? 'Active: ${prefs.selectedCalendarName}'
                                : 'Choose which calendar SmartCard syncs events with',
                            style: AppFonts.poppins(color: colors.muted, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Refresh Calendars',
                      visualDensity: VisualDensity.compact,
                      icon: state.isCalendarSyncing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.primaryRed,
                              ),
                            )
                          : Icon(Icons.sync_rounded, color: colors.muted, size: 18),
                      onPressed: state.isCalendarSyncing
                          ? null
                          : () => vm.refreshExternalCalendarEvents(requestPermission: false),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (state.writableCalendars.isEmpty)
                  Text(
                    'No writable calendars detected yet. Tap refresh to scan Google / device accounts.',
                    style: AppFonts.poppins(color: colors.muted, fontSize: 11.5),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: state.writableCalendars.map((cal) {
                      final selected = (prefs.selectedCalendarId ?? '').trim() == cal.id;
                      return ChoiceChip(
                        avatar: Icon(
                          cal.isGoogleCalendar
                              ? Icons.event_available_rounded
                              : Icons.calendar_today_rounded,
                          size: 14,
                          color: selected ? Colors.white : AppColors.primaryRed,
                        ),
                        label: Text(cal.chipLabel),
                        selected: selected,
                        selectedColor: AppColors.primaryRed,
                        backgroundColor: colors.panel,
                        side: BorderSide(
                          color: selected ? AppColors.primaryRed : colors.border,
                        ),
                        labelStyle: AppFonts.poppins(
                          color: selected ? Colors.white : colors.text,
                          fontSize: 11.5,
                          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                        ),
                        onSelected: (_) => vm.selectTargetCalendar(cal),
                      );
                    }).toList(),
                  ),
              ],

              Divider(height: 18, color: colors.border.withValues(alpha: 0.6)),
              Text(
                'Default Reminder Lead Time',
                style: AppFonts.poppins(
                  color: colors.text,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [5, 10, 15, 30, 60].map((mins) {
                  final selected = prefs.defaultReminderMinutes == mins;
                  return ChoiceChip(
                    label: Text('$mins min'),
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
                    onSelected: (_) => vm.updatePreferences(
                      prefs.copyWith(defaultReminderMinutes: mins),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final AppColors colors;
  final Widget child;

  const _SectionCard({
    required this.title,
    required this.subtitle,
    required this.colors,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.border),
        boxShadow: colors.isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: AppFonts.poppins(
              color: colors.text,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: AppFonts.poppins(fontSize: 12, color: colors.muted),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}
