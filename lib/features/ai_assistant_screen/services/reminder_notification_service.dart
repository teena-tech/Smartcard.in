import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_task_model.dart';

class ReminderNotificationService {
  static final ReminderNotificationService _instance = ReminderNotificationService._internal();
  factory ReminderNotificationService() => _instance;
  ReminderNotificationService._internal();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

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
      );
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
}
