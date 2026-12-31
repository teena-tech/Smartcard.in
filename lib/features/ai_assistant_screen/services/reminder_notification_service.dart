import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_language_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_task_model.dart';

class ReminderNotificationService {
  static final ReminderNotificationService _instance = ReminderNotificationService._internal();
  factory ReminderNotificationService() => _instance;
  ReminderNotificationService._internal();

  static const int dailyBriefingNotificationId = 990001;
  static const String dailyBriefingPayload = 'ai_daily_briefing';

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  final StreamController<String> _tapController = StreamController<String>.broadcast();
  bool _initialized = false;
  String? _pendingLaunchPayload;

  Stream<String> get onNotificationTap => _tapController.stream;

  String? consumePendingLaunchPayload() {
    final val = _pendingLaunchPayload;
    _pendingLaunchPayload = null;
    return val;
  }

  Future<void> ensureInitialized() async {
    if (_initialized || kIsWeb) return;
    try {
      tz.initializeTimeZones();
      tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));

      const androidInit = AndroidInitializationSettings('@mipmap/launcher_icon');
      const iosInit = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      await _plugin.initialize(
        const InitializationSettings(android: androidInit, iOS: iosInit),
        onDidReceiveNotificationResponse: (NotificationResponse response) {
          final payload = response.payload?.trim();
          if (payload != null && payload.isNotEmpty) {
            _pendingLaunchPayload = payload;
            _tapController.add(payload);
          }
        },
      );

      final launchDetails = await _plugin.getNotificationAppLaunchDetails();
      if (launchDetails?.didNotificationLaunchApp == true) {
        final payload = launchDetails?.notificationResponse?.payload?.trim();
        if (payload != null && payload.isNotEmpty) {
          _pendingLaunchPayload = payload;
        }
      }
      _initialized = true;
    } catch (e) {
      debugPrint('ReminderNotificationService init error: $e');
    }
  }

  Future<void> scheduleTaskReminder(AiTaskModel task) async {
    if (kIsWeb || task.id == null || task.status != 'PENDING') return;
    final targetTime = task.startDatetime ?? task.dueDatetime;
    if (targetTime == null) return;

    final fireAt = targetTime.subtract(Duration(minutes: task.reminderMinutesBefore));
    if (fireAt.isBefore(DateTime.now().add(const Duration(seconds: 5)))) return;

    await ensureInitialized();
    try {
      final scheduledTz = tz.TZDateTime.from(fireAt, tz.local);
      await _plugin.zonedSchedule(
        task.id! % 2147483647,
        'SmartCard AI Reminder',
        task.title,
        scheduledTz,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'scard_ai_reminders',
            'SmartCard AI Reminders',
            channelDescription: 'Scheduled voice & task reminders from SmartCard AI Assistant',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
        ),
        payload: 'ai_task_${task.id}',
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      );
    } catch (e) {
      debugPrint('ReminderNotificationService schedule error: $e');
    }
  }

  Future<void> cancelTaskReminder(int taskId) async {
    if (kIsWeb) return;
    try {
      await ensureInitialized();
      await _plugin.cancel(taskId % 2147483647);
    } catch (_) {}
  }

  /// Schedules or cancels the recurring daily morning voice briefing notification.
  /// Tapping the notification emits [dailyBriefingPayload] so the app opens
  /// SmartCard AI Assistant and immediately speaks `/api/v1/ai/assistant/briefing`.
  Future<void> scheduleDailyBriefing({
    required bool enabled,
    required String timeHHmmss,
    required String languageCode,
  }) async {
    if (kIsWeb) return;
    await ensureInitialized();
    try {
      await _plugin.cancel(dailyBriefingNotificationId);
      if (!enabled) return;

      final parts = timeHHmmss.split(':');
      final hour = (parts.isNotEmpty ? int.tryParse(parts[0]) : null)?.clamp(0, 23) ?? 8;
      final minute = (parts.length > 1 ? int.tryParse(parts[1]) : null)?.clamp(0, 59) ?? 30;

      final now = tz.TZDateTime.now(tz.local);
      var scheduled = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
      if (!scheduled.isAfter(now)) {
        scheduled = scheduled.add(const Duration(days: 1));
      }

      final lang = AiLanguageOption.byCode(languageCode);
      await _plugin.zonedSchedule(
        dailyBriefingNotificationId,
        'Good Morning • SmartCard AI Briefing',
        'Tap to hear your daily schedule & card summary in ${lang.nativeName}.',
        scheduled,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'scard_ai_briefing',
            'Daily AI Voice Briefing',
            channelDescription: 'Daily morning executive voice briefing from SmartCard AI',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
        ),
        payload: dailyBriefingPayload,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      );
    } catch (e) {
      debugPrint('ReminderNotificationService daily briefing error: $e');
    }
  }
}
