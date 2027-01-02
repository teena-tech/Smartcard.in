import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_language_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_task_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/services/reminder_notification_service.dart';

/// Flutter MethodChannel bridge to SmartCard's native Android full-screen Incoming Call-Style
/// Reminder & Voice Briefing Engine (`SmartCardReminderScheduler` + `SmartCardCallAlertActivity`).
/// Gracefully falls back to [ReminderNotificationService] (`flutter_local_notifications`) on iOS/Web.
class CallAlertBridgeService {
  static final CallAlertBridgeService _instance = CallAlertBridgeService._internal();
  factory CallAlertBridgeService() => _instance;
  CallAlertBridgeService._internal();

  static const MethodChannel _channel = MethodChannel('com.smartcard/call_alerts');
  static const String typeEventReminder = 'EVENT_REMINDER';
  static const String typeDailyBriefing = 'DAILY_BRIEFING';

  final ReminderNotificationService _fallbackNotifications = ReminderNotificationService();

  bool get isNativeAndroidSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  String _buildDefaultTaskScript(AiTaskModel task, String timeLabel, String languageCode) {
    final lower = languageCode.toLowerCase();
    if (lower.startsWith('ta')) {
      return 'வணக்கம்! உங்கள் அடுத்த சந்திப்பு "${task.title}" $timeLabel மணிக்கு தொடங்குகிறது.';
    }
    if (lower.startsWith('hi')) {
      return 'नमस्ते! आपका आगामी कार्यक्रम "${task.title}" $timeLabel बजे शुरू हो रहा है।';
    }
    final buf = StringBuffer('SmartCard AI reminder. You have "${task.title}" at $timeLabel.');
    if ((task.location ?? '').trim().isNotEmpty) {
      buf.write(' Location: ${task.location!.trim()}.');
    }
    if ((task.description ?? '').trim().isNotEmpty) {
      buf.write(' Notes: ${task.description!.trim()}.');
    }
    return buf.toString();
  }

  String _buildDefaultBriefingScript(String languageCode) {
    final lang = AiLanguageOption.byCode(languageCode);
    if (languageCode.toLowerCase().startsWith('ta')) {
      return 'வணக்கம்! உங்கள் இன்றைய SmartCard AI அட்டவணை சுருக்கம் தயாராக உள்ளது.';
    }
    if (languageCode.toLowerCase().startsWith('hi')) {
      return 'नमस्ते! आपका आज का स्मार्टकार्ड एआई डेली ब्रीफिंग तैयार है।';
    }
    return '${lang.greeting} Your daily SmartCard AI schedule briefing is ready.';
  }

  Future<bool> scheduleTaskCallAlert({
    required AiTaskModel task,
    required AiUserPreferencesModel prefs,
    String? customScript,
  }) async {
    if (kIsWeb || task.id == null || task.status != 'PENDING') return false;
    final targetTime = task.startDatetime ?? task.dueDatetime;
    if (targetTime == null) return false;

    final fireAt = targetTime.subtract(Duration(minutes: task.reminderMinutesBefore));
    if (fireAt.isBefore(DateTime.now().add(const Duration(seconds: 5)))) return false;

    if (!isNativeAndroidSupported || !prefs.callAlertEnabled) {
      await _fallbackNotifications.scheduleTaskReminder(task);
      return true;
    }

    final timeLabel = DateFormat('h:mm a').format(targetTime);
    final script = (customScript ?? '').trim().isNotEmpty
        ? customScript!.trim()
        : _buildDefaultTaskScript(task, timeLabel, prefs.preferredLanguage);

    try {
      final ok = await _channel.invokeMethod<bool>('scheduleTaskCallAlert', {
        'taskId': task.id,
        'title': task.title,
        'timeLabel': timeLabel,
        'triggerAtMillis': fireAt.millisecondsSinceEpoch,
        'script': script,
        'languageCode': prefs.preferredLanguage,
        'speechRate': prefs.speechRate,
        'nagIfIncomplete': task.nagIfIncomplete && prefs.nagIncompleteReminders,
        'nagIntervalMinutes': task.nagIntervalMinutes,
      });
      return ok == true;
    } catch (e) {
      debugPrint('CallAlertBridge scheduleTaskCallAlert fallback: $e');
      await _fallbackNotifications.scheduleTaskReminder(task);
      return false;
    }
  }

  Future<void> cancelTaskCallAlert(int taskId) async {
    await _fallbackNotifications.cancelTaskReminder(taskId);
    if (!isNativeAndroidSupported) return;
    try {
      await _channel.invokeMethod<bool>('cancelTaskCallAlert', {'taskId': taskId});
    } catch (e) {
      debugPrint('CallAlertBridge cancelTaskCallAlert error: $e');
    }
  }

  Future<bool> scheduleDailyBriefingCall({
    required AiUserPreferencesModel prefs,
    String? customScript,
  }) async {
    // Keep standard local notification aligned as fallback on iOS/non-call mode.
    await _fallbackNotifications.scheduleDailyBriefing(
      enabled: prefs.dailyBriefingEnabled && !isNativeAndroidSupported,
      timeHHmmss: prefs.dailyBriefingTime,
      languageCode: prefs.preferredLanguage,
    );

    if (!isNativeAndroidSupported) return true;

    final parts = prefs.dailyBriefingTime.split(':');
    final hour = (parts.isNotEmpty ? int.tryParse(parts[0]) : null)?.clamp(0, 23) ?? 8;
    final minute = (parts.length > 1 ? int.tryParse(parts[1]) : null)?.clamp(0, 59) ?? 30;
    final script = (customScript ?? '').trim().isNotEmpty
        ? customScript!.trim()
        : _buildDefaultBriefingScript(prefs.preferredLanguage);

    try {
      final ok = await _channel.invokeMethod<bool>('scheduleDailyBriefingCall', {
        'enabled': prefs.dailyBriefingEnabled && prefs.callAlertEnabled,
        'hour': hour,
        'minute': minute,
        'script': script,
        'languageCode': prefs.preferredLanguage,
        'speechRate': prefs.speechRate,
      });
      return ok == true;
    } catch (e) {
      debugPrint('CallAlertBridge scheduleDailyBriefingCall error: $e');
      return false;
    }
  }

  /// Launches the full-screen incoming Call Alert UI immediately on Android.
  /// Returns `true` if native Activity launched, `false` on iOS/Web (caller can fallback to TTS).
  Future<bool> previewCallAlert({
    required String alertType,
    required String title,
    required String timeLabel,
    required String script,
    required String languageCode,
    double speechRate = 1.0,
    int taskId = -1,
  }) async {
    if (!isNativeAndroidSupported) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('previewCallAlert', {
        'alertType': alertType,
        'taskId': taskId,
        'title': title,
        'timeLabel': timeLabel,
        'script': script,
        'languageCode': languageCode,
        'speechRate': speechRate,
      });
      return ok == true;
    } catch (e) {
      debugPrint('CallAlertBridge previewCallAlert error: $e');
      return false;
    }
  }

  Future<bool> canScheduleExactAlarms() async {
    if (!isNativeAndroidSupported) return true;
    try {
      final res = await _channel.invokeMethod<bool>('canScheduleExactAlarms');
      return res == true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> openExactAlarmSettings() async {
    if (!isNativeAndroidSupported) return false;
    try {
      final res = await _channel.invokeMethod<bool>('openExactAlarmSettings');
      return res == true;
    } catch (_) {
      return false;
    }
  }
}
