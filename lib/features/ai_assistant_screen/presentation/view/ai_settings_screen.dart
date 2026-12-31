import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_language_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/presentation/viewmodel/ai_assistant_viewmodel.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/services/calendar_conflict_service.dart';

/// Dedicated SmartCard AI Voice & Briefing Settings screen:
/// 10-language picker, speech rate slider, hands-free auto-listen toggle,
/// daily morning voice briefing time picker, default advance reminder,
/// and device calendar conflict detection & sync toggle.
class AiSettingsScreen extends ConsumerStatefulWidget {
  const AiSettingsScreen({super.key});

  @override
  ConsumerState<AiSettingsScreen> createState() => _AiSettingsScreenState();
}

class _AiSettingsScreenState extends ConsumerState<AiSettingsScreen> {
  bool _hasCalendarPermission = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      await ref.read(aiAssistantViewModelProvider.notifier).bootstrap();
      final granted = await CalendarConflictService().hasCalendarPermission();
      if (mounted) {
        setState(() => _hasCalendarPermission = granted);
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
    final prefs = state.preferences;
    final activeLang = AiLanguageOption.byCode(prefs.preferredLanguage);
    final briefingTod = _parseBriefingTime(prefs.dailyBriefingTime);

    return Scaffold(
      backgroundColor: const Color(0xFFFDF8F8),
      appBar: AppBar(
        backgroundColor: AppColors.primaryRed,
        foregroundColor: Colors.white,
        title: const Text('AI Assistant Settings'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 1. Voice Language Picker (10 Indian Languages)
          _SectionCard(
            title: 'Assistant Language',
            subtitle: 'Voice recognition, AI replies & daily briefing language',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: state.languages.map((lang) {
                    final selected = lang.code.toLowerCase() == prefs.preferredLanguage.toLowerCase();
                    return ChoiceChip(
                      label: Text('${lang.nativeName} (${lang.englishName.split(' ').first})'),
                      selected: selected,
                      selectedColor: AppColors.primaryRed,
                      labelStyle: TextStyle(
                        color: selected ? Colors.white : Colors.black87,
                        fontSize: 12,
                        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      ),
                      backgroundColor: Colors.grey.shade100,
                      onSelected: (_) => vm.updateLanguage(lang.code),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                Text(
                  'Greeting: "${activeLang.greeting}"',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700, fontStyle: FontStyle.italic),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // 2. Speech Rate & Hands-Free Mode
          _SectionCard(
            title: 'Voice & Hands-Free Mode',
            subtitle: 'Adjust Text-to-Speech speed and automatic follow-up listening',
            child: Column(
              children: [
                Row(
                  children: [
                    const Text('Speech Speed', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                    const Spacer(),
                    Text(
                      '${prefs.speechRate.toStringAsFixed(2)}x',
                      style: const TextStyle(
                        color: AppColors.primaryRed,
                        fontWeight: FontWeight.bold,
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
                    vm.updatePreferences(prefs.copyWith(speechRate: double.parse(v.toStringAsFixed(2))));
                  },
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.volume_up_rounded, size: 17),
                    label: const Text('Test Voice'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primaryRed,
                      side: const BorderSide(color: AppColors.primaryRed),
                    ),
                    onPressed: () => vm.previewVoice(
                      languageCode: prefs.preferredLanguage,
                      speechRate: prefs.speechRate,
                    ),
                  ),
                ),
                const Divider(height: 20),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeTrackColor: AppColors.primaryRed,
                  title: const Text(
                    'Hands-Free Auto-Listen',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Automatically open microphone after AI asks a follow-up question',
                    style: TextStyle(fontSize: 12),
                  ),
                  value: prefs.autoListen,
                  onChanged: (val) => vm.updatePreferences(prefs.copyWith(autoListen: val)),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // 3. Daily Morning Voice Briefing
          _SectionCard(
            title: 'Daily Morning Voice Briefing',
            subtitle: 'Scheduled notification that launches & reads your day aloud',
            child: Column(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeTrackColor: AppColors.primaryRed,
                  title: const Text(
                    'Enable Daily Briefing',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    prefs.dailyBriefingEnabled
                        ? 'Scheduled every day at ${briefingTod.format(context)}'
                        : 'Turn on to get a morning schedule & card summary alert',
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: prefs.dailyBriefingEnabled,
                  onChanged: (val) => vm.updatePreferences(prefs.copyWith(dailyBriefingEnabled: val)),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.alarm_rounded, color: AppColors.primaryRed),
                  title: const Text('Briefing Time', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                  subtitle: Text(briefingTod.format(context)),
                  trailing: TextButton(
                    onPressed: () => _pickBriefingTime(prefs.dailyBriefingTime),
                    child: const Text('Change'),
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryRed,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.record_voice_over, size: 17),
                    label: const Text('Play Briefing Now'),
                    onPressed: state.isSending ? null : () => vm.playDailyBriefing(),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // 4. Device Calendar Conflict Detection & Sync
          _SectionCard(
            title: 'Device Calendar Conflict Detection',
            subtitle: 'Check phone calendar busy slots before booking & sync confirmed meetings',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeTrackColor: AppColors.primaryRed,
                  title: const Text(
                    'Calendar Sync & Conflict Check',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    _hasCalendarPermission
                        ? 'Calendar permission granted'
                        : 'Will request device calendar access when enabled',
                    style: const TextStyle(fontSize: 12),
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
                          content: Text('Calendar permission is needed to detect meeting conflicts.'),
                        ),
                      );
                    }
                  },
                ),
                const Divider(height: 16),
                const Text(
                  'Default Reminder Lead Time',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [5, 10, 15, 30, 60].map((mins) {
                    final selected = prefs.defaultReminderMinutes == mins;
                    return ChoiceChip(
                      label: Text('$mins min'),
                      selected: selected,
                      selectedColor: AppColors.primaryRed,
                      labelStyle: TextStyle(
                        color: selected ? Colors.white : Colors.black87,
                        fontSize: 12,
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
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget child;

  const _SectionCard({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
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
          Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          const SizedBox(height: 2),
          Text(subtitle, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}
