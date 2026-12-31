import 'package:device_calendar/device_calendar.dart';
import 'package:flutter/foundation.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_task_model.dart';

/// Reads device calendar busy slots for AI conflict detection and optionally
/// writes confirmed FIXED_EVENT appointments to the default writable calendar.
class CalendarConflictService {
  static final CalendarConflictService _instance = CalendarConflictService._internal();
  factory CalendarConflictService() => _instance;
  CalendarConflictService._internal();

  final DeviceCalendarPlugin _plugin = DeviceCalendarPlugin();

  Future<bool> hasCalendarPermission() async {
    if (kIsWeb) return false;
    try {
      final res = await _plugin.hasPermissions();
      return res.isSuccess && (res.data ?? false);
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestCalendarPermission() async {
    if (kIsWeb) return false;
    try {
      final current = await _plugin.hasPermissions();
      if (current.isSuccess && (current.data ?? false)) return true;
      final req = await _plugin.requestPermissions();
      return req.isSuccess && (req.data ?? false);
    } catch (e) {
      debugPrint('CalendarConflictService permission error: $e');
      return false;
    }
  }

  /// Fetches non-all-day busy intervals from device calendars over [from..to]
  /// (defaults to today 00:00 through +7 days) formatted for `/api/v1/ai/assistant/turn`.
  Future<List<Map<String, String>>> fetchBusySlots({
    DateTime? from,
    DateTime? to,
    bool requestIfNeeded = false,
  }) async {
    if (kIsWeb) return const [];
    try {
      final permitted = requestIfNeeded
          ? await requestCalendarPermission()
          : await hasCalendarPermission();
      if (!permitted) return const [];

      final calendarsResult = await _plugin.retrieveCalendars();
      final calendars = calendarsResult.data ?? const <Calendar>[];
      if (calendars.isEmpty) return const [];

      final now = DateTime.now();
      final start = from ?? DateTime(now.year, now.month, now.day);
      final end = to ?? start.add(const Duration(days: 7));

      final List<Map<String, String>> slots = [];
      for (final cal in calendars) {
        final calId = cal.id;
        if (calId == null || calId.isEmpty) continue;
        final eventsRes = await _plugin.retrieveEvents(
          calId,
          RetrieveEventsParams(startDate: start, endDate: end),
        );
        final events = eventsRes.data ?? const <Event>[];
        for (final ev in events) {
          if (ev.allDay == true) continue;
          if (ev.start == null || ev.end == null) continue;
          slots.add({
            'title': (ev.title ?? 'Busy').trim().isNotEmpty ? ev.title!.trim() : 'Busy',
            'start_iso': _toLocalOffsetIso(ev.start!.toLocal()),
            'end_iso': _toLocalOffsetIso(ev.end!.toLocal()),
          });
          if (slots.length >= 20) return slots;
        }
      }
      return slots;
    } catch (e) {
      debugPrint('CalendarConflictService fetchBusySlots error: $e');
      return const [];
    }
  }

  /// Syncs a confirmed AI appointment (`FIXED_EVENT`) into the user's primary writable calendar.
  Future<String?> syncEventToDeviceCalendar(AiTaskModel task) async {
    if (kIsWeb || task.type != 'FIXED_EVENT' || task.startDatetime == null) return null;
    try {
      final permitted = await hasCalendarPermission();
      if (!permitted) return null;

      final calendarsRes = await _plugin.retrieveCalendars();
      final writable = (calendarsRes.data ?? const <Calendar>[])
          .where((c) => c.id != null && c.isReadOnly != true)
          .toList();
      if (writable.isEmpty) return null;

      final targetCal = writable.firstWhere(
        (c) => c.isDefault == true,
        orElse: () => writable.first,
      );

      final startDt = task.startDatetime!;
      final endDt = task.endDatetime ?? startDt.add(Duration(minutes: task.durationMinutes));
      final event = Event(
        targetCal.id,
        title: task.title,
        description: task.description ?? 'Scheduled via SmartCard AI Assistant',
        location: task.location,
        start: tz.TZDateTime.from(startDt, tz.local),
        end: tz.TZDateTime.from(endDt, tz.local),
      );
      final res = await _plugin.createOrUpdateEvent(event);
      return (res?.isSuccess == true) ? res?.data : null;
    } catch (e) {
      debugPrint('CalendarConflictService syncEvent error: $e');
      return null;
    }
  }

  static String _toLocalOffsetIso(DateTime dt) {
    final offset = dt.timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    final hh = offset.inHours.abs().toString().padLeft(2, '0');
    final mm = (offset.inMinutes.abs() % 60).toString().padLeft(2, '0');
    return '${dt.toIso8601String().split('.').first}$sign$hh:$mm';
  }
}
