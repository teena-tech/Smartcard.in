import 'package:device_calendar/device_calendar.dart';
import 'package:flutter/foundation.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_task_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_turn_response_model.dart';

class DeviceCalendarInfo {
  final String id;
  final String displayName;
  final String accountName;
  final String accountType;
  final bool isDefault;

  const DeviceCalendarInfo({
    required this.id,
    required this.displayName,
    this.accountName = '',
    this.accountType = '',
    this.isDefault = false,
  });

  bool get isGoogleCalendar =>
      accountType.toLowerCase().contains('google') ||
      accountName.toLowerCase().contains('@gmail.com');

  String get chipLabel {
    if (accountName.isNotEmpty &&
        accountName.toLowerCase() != displayName.toLowerCase() &&
        displayName.length <= 16) {
      return '$displayName • ${accountName.split('@').first}';
    }
    return displayName;
  }
}

class CalendarExternalEvent {
  final String calendarEventId;
  final String calendarId;
  final String title;
  final String calendarName;
  final String? location;
  final DateTime start;
  final DateTime end;

  const CalendarExternalEvent({
    required this.calendarEventId,
    required this.title,
    required this.calendarName,
    required this.start,
    required this.end,
    this.calendarId = '',
    this.location,
  });

  Map<String, String> toBusySlotJson() => {
        'title': title,
        'start_iso': CalendarConflictService.toLocalOffsetIso(start),
        'end_iso': CalendarConflictService.toLocalOffsetIso(end),
        'source_label': calendarName,
      };
}

class LocalConflictMatch {
  final String conflictingTitle;
  final DateTime conflictingStart;
  final DateTime conflictingEnd;
  final String sourceLabel;
  final DateTime suggestedStart;
  final DateTime suggestedEnd;

  const LocalConflictMatch({
    required this.conflictingTitle,
    required this.conflictingStart,
    required this.conflictingEnd,
    required this.sourceLabel,
    required this.suggestedStart,
    required this.suggestedEnd,
  });

  AiConflictInfo toAiConflictInfo() => AiConflictInfo(
        hasConflict: true,
        conflictingTitle: conflictingTitle,
        conflictingStartIso: CalendarConflictService.toLocalOffsetIso(conflictingStart),
        conflictingEndIso: CalendarConflictService.toLocalOffsetIso(conflictingEnd),
        sourceLabel: sourceLabel,
        suggestedSlots: [
          CalendarConflictService.toLocalOffsetIso(suggestedStart),
        ],
      );
}

/// Full Two-Way Device / Google Calendar Manager & Zero-Latency Client Conflict Engine.
/// Supports writable calendar discovery (Google accounts prioritized first), Target Calendar
/// selection, external event fetching, two-way Create/Update/Delete sync, and pure Dart clash detection.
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

  /// Discovers all writable calendars on the device, sorted with Google Calendar accounts first.
  Future<List<DeviceCalendarInfo>> getWritableCalendars({
    bool requestIfNeeded = false,
  }) async {
    if (kIsWeb) return const [];
    try {
      final permitted = requestIfNeeded
          ? await requestCalendarPermission()
          : await hasCalendarPermission();
      if (!permitted) return const [];

      final calendarsRes = await _plugin.retrieveCalendars();
      final raw = calendarsRes.data ?? const <Calendar>[];
      final list = raw
          .where((c) => (c.id ?? '').trim().isNotEmpty && c.isReadOnly != true)
          .map(
            (c) => DeviceCalendarInfo(
              id: c.id!.trim(),
              displayName: (c.name ?? '').trim().isNotEmpty ? c.name!.trim() : 'Calendar',
              accountName: (c.accountName ?? '').trim(),
              accountType: (c.accountType ?? '').trim(),
              isDefault: c.isDefault == true,
            ),
          )
          .toList();

      list.sort((a, b) {
        if (a.isGoogleCalendar != b.isGoogleCalendar) {
          return a.isGoogleCalendar ? -1 : 1;
        }
        if (a.isDefault != b.isDefault) {
          return a.isDefault ? -1 : 1;
        }
        return a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase());
      });

      return list;
    } catch (e) {
      debugPrint('CalendarConflictService getWritableCalendars error: $e');
      return const [];
    }
  }

  Future<String?> resolveTargetCalendarId(String? preferredCalendarId) async {
    final writable = await getWritableCalendars();
    if (writable.isEmpty) return null;
    final pref = (preferredCalendarId ?? '').trim();
    if (pref.isNotEmpty) {
      final match = writable.where((c) => c.id == pref).firstOrNull;
      if (match != null) return match.id;
    }
    return writable.first.id;
  }

  /// Fetches structured non-all-day external events over [from..to] (defaults to today 00:00 .. +7 days)
  /// scoped to [preferredCalendarId] when provided, or across all visible calendars otherwise.
  Future<List<CalendarExternalEvent>> fetchExternalEvents({
    DateTime? from,
    DateTime? to,
    String? preferredCalendarId,
    bool requestIfNeeded = false,
  }) async {
    if (kIsWeb) return const [];
    try {
      final permitted = requestIfNeeded
          ? await requestCalendarPermission()
          : await hasCalendarPermission();
      if (!permitted) return const [];

      final calendarsResult = await _plugin.retrieveCalendars();
      final allCalendars = calendarsResult.data ?? const <Calendar>[];
      if (allCalendars.isEmpty) return const [];

      final pref = (preferredCalendarId ?? '').trim();
      final targetCalendars = pref.isNotEmpty
          ? allCalendars.where((c) => c.id?.trim() == pref).toList()
          : allCalendars;
      final calendarsToQuery = targetCalendars.isNotEmpty ? targetCalendars : allCalendars;

      final now = DateTime.now();
      final start = from ?? DateTime(now.year, now.month, now.day);
      final end = to ?? start.add(const Duration(days: 7));

      final List<CalendarExternalEvent> results = [];
      for (final cal in calendarsToQuery) {
        final calId = cal.id?.trim();
        if (calId == null || calId.isEmpty) continue;
        final calName =
            (cal.name ?? '').trim().isNotEmpty ? cal.name!.trim() : 'Google Calendar';
        final eventsRes = await _plugin.retrieveEvents(
          calId,
          RetrieveEventsParams(startDate: start, endDate: end),
        );
        final events = eventsRes.data ?? const <Event>[];
        for (final ev in events) {
          if (ev.allDay == true) continue;
          if (ev.start == null || ev.end == null) continue;
          final evStart = ev.start!.toLocal();
          final evEnd = ev.end!.toLocal();
          if (!evEnd.isAfter(evStart)) continue;
          results.add(
            CalendarExternalEvent(
              calendarEventId:
                  (ev.eventId ?? '${calId}_${evStart.millisecondsSinceEpoch}').trim(),
              calendarId: calId,
              title: (ev.title ?? 'Calendar Event').trim().isNotEmpty
                  ? ev.title!.trim()
                  : 'Calendar Event',
              calendarName: calName,
              location: (ev.location ?? '').trim().isNotEmpty ? ev.location!.trim() : null,
              start: evStart,
              end: evEnd,
            ),
          );
          if (results.length >= 40) break;
        }
        if (results.length >= 40) break;
      }

      results.sort((a, b) => a.start.compareTo(b.start));
      return results;
    } catch (e) {
      debugPrint('CalendarConflictService fetchExternalEvents error: $e');
      return const [];
    }
  }

  /// Fetches non-all-day busy intervals formatted for `/api/v1/ai/assistant/turn`.
  Future<List<Map<String, String>>> fetchBusySlots({
    DateTime? from,
    DateTime? to,
    String? preferredCalendarId,
    bool requestIfNeeded = false,
  }) async {
    final events = await fetchExternalEvents(
      from: from,
      to: to,
      preferredCalendarId: preferredCalendarId,
      requestIfNeeded: requestIfNeeded,
    );
    return events.take(20).map((e) => e.toBusySlotJson()).toList();
  }

  /// Two-way CREATE: inserts a new Fixed Event into the resolved target calendar.
  Future<String?> insertEvent({
    required AiTaskModel task,
    String? preferredCalendarId,
  }) async {
    if (kIsWeb || task.type != 'FIXED_EVENT' || task.startDatetime == null) return null;
    try {
      final calId = await resolveTargetCalendarId(preferredCalendarId);
      if (calId == null) return null;

      final startDt = task.startDatetime!;
      final endDt = task.endDatetime ?? startDt.add(Duration(minutes: task.durationMinutes));
      final event = Event(
        calId,
        title: task.title,
        description: task.description ?? 'Scheduled via SmartCard AI Assistant',
        location: task.location,
        start: tz.TZDateTime.from(startDt, tz.local),
        end: tz.TZDateTime.from(endDt, tz.local),
      );
      final res = await _plugin.createOrUpdateEvent(event);
      return (res?.isSuccess == true && (res?.data ?? '').trim().isNotEmpty)
          ? res!.data!.trim()
          : null;
    } catch (e) {
      debugPrint('CalendarConflictService insertEvent error: $e');
      return null;
    }
  }

  /// Two-way UPDATE: updates an existing calendar event in-place (preserving `eventId`).
  Future<bool> updateEvent({
    required String eventId,
    required AiTaskModel task,
    String? preferredCalendarId,
  }) async {
    if (kIsWeb || eventId.trim().isEmpty || task.startDatetime == null) return false;
    try {
      final calId = await resolveTargetCalendarId(preferredCalendarId);
      if (calId == null) return false;

      final startDt = task.startDatetime!;
      final endDt = task.endDatetime ?? startDt.add(Duration(minutes: task.durationMinutes));
      final event = Event(
        calId,
        eventId: eventId.trim(),
        title: task.title,
        description: task.description ?? 'Updated via SmartCard AI Assistant',
        location: task.location,
        start: tz.TZDateTime.from(startDt, tz.local),
        end: tz.TZDateTime.from(endDt, tz.local),
      );
      final res = await _plugin.createOrUpdateEvent(event);
      return res?.isSuccess == true;
    } catch (e) {
      debugPrint('CalendarConflictService updateEvent error: $e');
      return false;
    }
  }

  /// Two-way DELETE: deletes a synced calendar event from the target (or matching writable) calendar.
  Future<bool> deleteEvent({
    required String eventId,
    String? preferredCalendarId,
  }) async {
    if (kIsWeb || eventId.trim().isEmpty) return false;
    try {
      final writable = await getWritableCalendars();
      if (writable.isEmpty) return false;

      final orderedIds = <String>{
        if ((preferredCalendarId ?? '').trim().isNotEmpty) preferredCalendarId!.trim(),
        ...writable.map((c) => c.id),
      }.toList();

      for (final calId in orderedIds) {
        final res = await _plugin.deleteEvent(calId, eventId.trim());
        if (res.isSuccess && res.data == true) {
          return true;
        }
      }
      return false;
    } catch (e) {
      debugPrint('CalendarConflictService deleteEvent error: $e');
      return false;
    }
  }

  /// Convenience upsert: updates existing linked calendar event or inserts a new one,
  /// returning the canonical external calendar event ID.
  Future<String?> syncEventToDeviceCalendar(
    AiTaskModel task, {
    String? preferredCalendarId,
  }) async {
    final existingId = (task.externalCalendarEventId ?? '').trim();
    if (existingId.isNotEmpty) {
      final updated = await updateEvent(
        eventId: existingId,
        task: task,
        preferredCalendarId: preferredCalendarId,
      );
      if (updated) return existingId;
    }
    return insertEvent(task: task, preferredCalendarId: preferredCalendarId);
  }

  /// Pure Dart zero-latency conflict engine matching `GoogleCalendarManager.detectConflict`.
  /// Deduplicates already-synced external events by `externalCalendarEventId`, detects the exact
  /// overlapping event + source label, and computes the next guaranteed conflict-free open slot.
  static LocalConflictMatch? detectConflict({
    required DateTime proposedStart,
    required DateTime proposedEnd,
    required List<AiTaskModel> existingTasks,
    required List<CalendarExternalEvent> externalEvents,
    int? excludeTaskId,
  }) {
    final duration = proposedEnd.difference(proposedStart).inMinutes.clamp(15, 480);

    final syncedCalIds = existingTasks
        .where((t) =>
            t.status != 'COMPLETED' &&
            t.status != 'CANCELLED' &&
            (excludeTaskId == null || t.id != excludeTaskId))
        .map((t) => (t.externalCalendarEventId ?? '').trim())
        .where((id) => id.isNotEmpty)
        .toSet();

    final excludedCalId = excludeTaskId != null
        ? existingTasks
            .where((t) => t.id == excludeTaskId)
            .map((t) => (t.externalCalendarEventId ?? '').trim())
            .firstOrNull
        : null;

    final busy = <({DateTime start, DateTime end, String title, String source})>[];

    for (final task in existingTasks) {
      if (task.status == 'COMPLETED' || task.status == 'CANCELLED') continue;
      if (excludeTaskId != null && task.id == excludeTaskId) continue;
      if (task.type != 'FIXED_EVENT' || task.startDatetime == null) continue;
      final tStart = task.startDatetime!;
      final tEnd = task.endDatetime ?? tStart.add(Duration(minutes: task.durationMinutes));
      if (tEnd.isAfter(tStart)) {
        busy.add((
          start: tStart,
          end: tEnd,
          title: task.title,
          source: 'SmartCard Schedule',
        ));
      }
    }

    for (final ev in externalEvents) {
      if (syncedCalIds.contains(ev.calendarEventId)) continue;
      if (excludedCalId != null &&
          excludedCalId.isNotEmpty &&
          ev.calendarEventId == excludedCalId) {
        continue;
      }
      if (ev.end.isAfter(ev.start)) {
        busy.add((
          start: ev.start,
          end: ev.end,
          title: ev.title,
          source: ev.calendarName,
        ));
      }
    }

    ({DateTime start, DateTime end, String title, String source})? hit;
    for (final item in busy) {
      if (proposedStart.isBefore(item.end) && proposedEnd.isAfter(item.start)) {
        hit = item;
        break;
      }
    }
    if (hit == null) return null;

    // Walk forward from the conflicting event's end to find the next guaranteed open slot.
    DateTime candidateStart = hit.end;
    final rem = candidateStart.minute % 15;
    if (rem != 0) {
      candidateStart = candidateStart.add(Duration(minutes: 15 - rem));
    }
    candidateStart = DateTime(
      candidateStart.year,
      candidateStart.month,
      candidateStart.day,
      candidateStart.hour,
      candidateStart.minute,
    );

    for (int step = 0; step < 32; step++) {
      final candidateEnd = candidateStart.add(Duration(minutes: duration));
      final blocker = busy
          .where((b) => candidateStart.isBefore(b.end) && candidateEnd.isAfter(b.start))
          .firstOrNull;
      if (blocker == null) {
        return LocalConflictMatch(
          conflictingTitle: hit.title,
          conflictingStart: hit.start,
          conflictingEnd: hit.end,
          sourceLabel: hit.source,
          suggestedStart: candidateStart,
          suggestedEnd: candidateEnd,
        );
      }
      candidateStart = blocker.end;
    }

    return LocalConflictMatch(
      conflictingTitle: hit.title,
      conflictingStart: hit.start,
      conflictingEnd: hit.end,
      sourceLabel: hit.source,
      suggestedStart: hit.end,
      suggestedEnd: hit.end.add(Duration(minutes: duration)),
    );
  }

  static String toLocalOffsetIso(DateTime dt) {
    final offset = dt.timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    final hh = offset.inHours.abs().toString().padLeft(2, '0');
    final mm = (offset.inMinutes.abs() % 60).toString().padLeft(2, '0');
    return '${dt.toIso8601String().split('.').first}$sign$hh:$mm';
  }
}
