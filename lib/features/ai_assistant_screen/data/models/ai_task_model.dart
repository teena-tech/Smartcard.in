class AiTaskModel {
  final int? id;
  final String? clientUuid;
  final String type; // FIXED_EVENT | FLEXIBLE_TODO
  final String taskSubtype; // APPOINTMENT | TASK | REMINDER
  final String category;
  final String title;
  final String? description;
  final DateTime? startDatetime;
  final DateTime? endDatetime;
  final DateTime? dueDatetime;
  final int durationMinutes;
  final int? estimatedMinutes;
  final String priority; // URGENT | HIGH | MEDIUM | LOW
  final String preferredWindow; // MORNING | AFTERNOON | EVENING | ANYTIME
  final String recurrence; // NONE | DAILY | WEEKLY | MONTHLY
  final int reminderMinutesBefore;
  final bool nagIfIncomplete;
  final int nagIntervalMinutes;
  final String meetingFormat; // NONE | ONLINE | IN_PERSON | PHONE
  final String? location;
  final List<String> participants;
  final int? linkedContactId;
  final int? linkedCardId;
  final String? linkedContactName;
  final String? linkedContactPhone;
  final String? externalCalendarEventId;
  final bool calendarSynced;
  final bool conflictOverridden;
  final String? conflictReason;
  final Map<String, dynamic> categoryMetadata;
  final String status; // PENDING | IN_PROGRESS | COMPLETED | CANCELLED
  final String createdBy;
  final DateTime? updatedAt;

  const AiTaskModel({
    this.id,
    this.clientUuid,
    this.type = 'FLEXIBLE_TODO',
    this.taskSubtype = 'TASK',
    this.category = 'GENERAL',
    required this.title,
    this.description,
    this.startDatetime,
    this.endDatetime,
    this.dueDatetime,
    this.durationMinutes = 30,
    this.estimatedMinutes,
    this.priority = 'MEDIUM',
    this.preferredWindow = 'ANYTIME',
    this.recurrence = 'NONE',
    this.reminderMinutesBefore = 15,
    this.nagIfIncomplete = false,
    this.nagIntervalMinutes = 15,
    this.meetingFormat = 'NONE',
    this.location,
    this.participants = const [],
    this.linkedContactId,
    this.linkedCardId,
    this.linkedContactName,
    this.linkedContactPhone,
    this.externalCalendarEventId,
    this.calendarSynced = false,
    this.conflictOverridden = false,
    this.conflictReason,
    this.categoryMetadata = const {},
    this.status = 'PENDING',
    this.createdBy = 'AI',
    this.updatedAt,
  });

  static DateTime? _parseDate(dynamic v) {
    if (v == null) return null;
    final s = v.toString().trim();
    if (s.isEmpty) return null;
    return DateTime.tryParse(s)?.toLocal();
  }

  static int? _parseInt(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    return int.tryParse(v.toString());
  }

  static List<String> _parseParticipants(dynamic raw) {
    if (raw == null) return const [];
    if (raw is List) {
      return raw.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
    }
    final text = raw.toString().trim();
    if (text.isEmpty) return const [];
    return text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
  }

  static Map<String, dynamic> _parseMeta(dynamic raw) {
    if (raw is Map<String, dynamic>) return Map<String, dynamic>.from(raw);
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return const {};
  }

  String get participantsText => participants.join(', ');

  factory AiTaskModel.fromJson(Map<String, dynamic> json) {
    return AiTaskModel(
      id: _parseInt(json['id']),
      clientUuid: json['client_uuid']?.toString(),
      type: (json['type'] ?? 'FLEXIBLE_TODO').toString(),
      taskSubtype: (json['task_subtype'] ?? 'TASK').toString(),
      category: (json['category'] ?? 'GENERAL').toString(),
      title: (json['title'] ?? '').toString(),
      description: json['description']?.toString(),
      startDatetime: _parseDate(json['start_datetime']),
      endDatetime: _parseDate(json['end_datetime']),
      dueDatetime: _parseDate(json['due_datetime']),
      durationMinutes: _parseInt(json['duration_minutes']) ?? 30,
      estimatedMinutes: _parseInt(json['estimated_minutes']),
      priority: (json['priority'] ?? 'MEDIUM').toString(),
      preferredWindow: (json['preferred_window'] ?? 'ANYTIME').toString(),
      recurrence: (json['recurrence'] ?? 'NONE').toString(),
      reminderMinutesBefore: _parseInt(json['reminder_minutes_before']) ?? 15,
      nagIfIncomplete: json['nag_if_incomplete'] == true,
      nagIntervalMinutes: _parseInt(json['nag_interval_minutes']) ?? 15,
      meetingFormat: (json['meeting_format'] ?? 'NONE').toString(),
      location: json['location']?.toString(),
      participants: _parseParticipants(json['participants']),
      linkedContactId: _parseInt(json['linked_contact_id']),
      linkedCardId: _parseInt(json['linked_card_id']),
      linkedContactName: json['linked_contact_name']?.toString(),
      linkedContactPhone: json['linked_contact_phone']?.toString(),
      externalCalendarEventId: json['external_calendar_event_id']?.toString(),
      calendarSynced: json['calendar_synced'] == true ||
          ((json['external_calendar_event_id'] ?? '').toString().trim().isNotEmpty),
      conflictOverridden: json['conflict_overridden'] == true,
      conflictReason: json['conflict_reason']?.toString(),
      categoryMetadata: _parseMeta(json['category_metadata']),
      status: (json['status'] ?? 'PENDING').toString(),
      createdBy: (json['created_by'] ?? 'AI').toString(),
      updatedAt: _parseDate(json['updated_at']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      if (clientUuid != null) 'client_uuid': clientUuid,
      'type': type,
      'task_subtype': taskSubtype,
      'category': category,
      'title': title,
      'description': description,
      'start_datetime': startDatetime?.toUtc().toIso8601String(),
      'end_datetime': endDatetime?.toUtc().toIso8601String(),
      'due_datetime': dueDatetime?.toUtc().toIso8601String(),
      'duration_minutes': durationMinutes,
      if (estimatedMinutes != null) 'estimated_minutes': estimatedMinutes,
      'priority': priority,
      'preferred_window': preferredWindow,
      'recurrence': recurrence,
      'reminder_minutes_before': reminderMinutesBefore,
      'nag_if_incomplete': nagIfIncomplete,
      'nag_interval_minutes': nagIntervalMinutes,
      'meeting_format': meetingFormat,
      'location': location,
      'participants': participants,
      'linked_contact_id': linkedContactId,
      'linked_card_id': linkedCardId,
      'linked_contact_name': linkedContactName,
      'linked_contact_phone': linkedContactPhone,
      'external_calendar_event_id': externalCalendarEventId,
      'calendar_synced': calendarSynced,
      'conflict_overridden': conflictOverridden,
      'conflict_reason': conflictReason,
      'category_metadata': categoryMetadata,
      'status': status,
      'created_by': createdBy,
      'updated_at': updatedAt?.toUtc().toIso8601String(),
    };
  }

  AiTaskModel copyWith({
    int? id,
    String? clientUuid,
    String? type,
    String? taskSubtype,
    String? category,
    String? title,
    String? description,
    DateTime? startDatetime,
    DateTime? endDatetime,
    DateTime? dueDatetime,
    bool clearDueDatetime = false,
    int? durationMinutes,
    int? estimatedMinutes,
    String? priority,
    String? preferredWindow,
    String? recurrence,
    int? reminderMinutesBefore,
    bool? nagIfIncomplete,
    int? nagIntervalMinutes,
    String? meetingFormat,
    String? location,
    List<String>? participants,
    int? linkedContactId,
    int? linkedCardId,
    String? linkedContactName,
    String? linkedContactPhone,
    String? externalCalendarEventId,
    bool? calendarSynced,
    bool? conflictOverridden,
    String? conflictReason,
    Map<String, dynamic>? categoryMetadata,
    String? status,
    String? createdBy,
  }) {
    return AiTaskModel(
      id: id ?? this.id,
      clientUuid: clientUuid ?? this.clientUuid,
      type: type ?? this.type,
      taskSubtype: taskSubtype ?? this.taskSubtype,
      category: category ?? this.category,
      title: title ?? this.title,
      description: description ?? this.description,
      startDatetime: startDatetime ?? this.startDatetime,
      endDatetime: endDatetime ?? this.endDatetime,
      dueDatetime: clearDueDatetime ? null : (dueDatetime ?? this.dueDatetime),
      durationMinutes: durationMinutes ?? this.durationMinutes,
      estimatedMinutes: estimatedMinutes ?? this.estimatedMinutes,
      priority: priority ?? this.priority,
      preferredWindow: preferredWindow ?? this.preferredWindow,
      recurrence: recurrence ?? this.recurrence,
      reminderMinutesBefore: reminderMinutesBefore ?? this.reminderMinutesBefore,
      nagIfIncomplete: nagIfIncomplete ?? this.nagIfIncomplete,
      nagIntervalMinutes: nagIntervalMinutes ?? this.nagIntervalMinutes,
      meetingFormat: meetingFormat ?? this.meetingFormat,
      location: location ?? this.location,
      participants: participants ?? this.participants,
      linkedContactId: linkedContactId ?? this.linkedContactId,
      linkedCardId: linkedCardId ?? this.linkedCardId,
      linkedContactName: linkedContactName ?? this.linkedContactName,
      linkedContactPhone: linkedContactPhone ?? this.linkedContactPhone,
      externalCalendarEventId: externalCalendarEventId ?? this.externalCalendarEventId,
      calendarSynced: calendarSynced ?? this.calendarSynced,
      conflictOverridden: conflictOverridden ?? this.conflictOverridden,
      conflictReason: conflictReason ?? this.conflictReason,
      categoryMetadata: categoryMetadata ?? this.categoryMetadata,
      status: status ?? this.status,
      createdBy: createdBy ?? this.createdBy,
      updatedAt: DateTime.now(),
    );
  }
}

class AiUserPreferencesModel {
  final String preferredLanguage;
  final double speechRate;
  final bool autoListen;
  final bool dailyBriefingEnabled;
  final String dailyBriefingTime;
  final int defaultReminderMinutes;
  final bool calendarSyncEnabled;
  final String? selectedCalendarId;
  final String? selectedCalendarName;
  final bool callAlertEnabled;
  final bool nagIncompleteReminders;

  const AiUserPreferencesModel({
    this.preferredLanguage = 'en-IN',
    this.speechRate = 1.0,
    this.autoListen = false,
    this.dailyBriefingEnabled = false,
    this.dailyBriefingTime = '08:30:00',
    this.defaultReminderMinutes = 15,
    this.calendarSyncEnabled = false,
    this.selectedCalendarId,
    this.selectedCalendarName,
    this.callAlertEnabled = true,
    this.nagIncompleteReminders = true,
  });

  factory AiUserPreferencesModel.fromJson(Map<String, dynamic> json) {
    return AiUserPreferencesModel(
      preferredLanguage: (json['preferred_language'] ?? 'en-IN').toString(),
      speechRate: double.tryParse((json['speech_rate'] ?? '1.0').toString()) ?? 1.0,
      autoListen: json['auto_listen'] == true,
      dailyBriefingEnabled: json['daily_briefing_enabled'] == true,
      dailyBriefingTime: (json['daily_briefing_time'] ?? '08:30:00').toString(),
      defaultReminderMinutes:
          int.tryParse((json['default_reminder_minutes'] ?? '15').toString()) ?? 15,
      calendarSyncEnabled: json['calendar_sync_enabled'] == true,
      selectedCalendarId: json['selected_calendar_id']?.toString(),
      selectedCalendarName: json['selected_calendar_name']?.toString(),
      callAlertEnabled: json['call_alert_enabled'] != false,
      nagIncompleteReminders: json['nag_incomplete_reminders'] != false,
    );
  }

  Map<String, dynamic> toJson() => {
        'preferred_language': preferredLanguage,
        'speech_rate': speechRate,
        'auto_listen': autoListen,
        'daily_briefing_enabled': dailyBriefingEnabled,
        'daily_briefing_time': dailyBriefingTime,
        'default_reminder_minutes': defaultReminderMinutes,
        'calendar_sync_enabled': calendarSyncEnabled,
        if (selectedCalendarId != null) 'selected_calendar_id': selectedCalendarId,
        if (selectedCalendarName != null) 'selected_calendar_name': selectedCalendarName,
        'call_alert_enabled': callAlertEnabled,
        'nag_incomplete_reminders': nagIncompleteReminders,
      };

  AiUserPreferencesModel copyWith({
    String? preferredLanguage,
    double? speechRate,
    bool? autoListen,
    bool? dailyBriefingEnabled,
    String? dailyBriefingTime,
    int? defaultReminderMinutes,
    bool? calendarSyncEnabled,
    String? selectedCalendarId,
    String? selectedCalendarName,
    bool? callAlertEnabled,
    bool? nagIncompleteReminders,
  }) {
    return AiUserPreferencesModel(
      preferredLanguage: preferredLanguage ?? this.preferredLanguage,
      speechRate: speechRate ?? this.speechRate,
      autoListen: autoListen ?? this.autoListen,
      dailyBriefingEnabled: dailyBriefingEnabled ?? this.dailyBriefingEnabled,
      dailyBriefingTime: dailyBriefingTime ?? this.dailyBriefingTime,
      defaultReminderMinutes: defaultReminderMinutes ?? this.defaultReminderMinutes,
      calendarSyncEnabled: calendarSyncEnabled ?? this.calendarSyncEnabled,
      selectedCalendarId: selectedCalendarId ?? this.selectedCalendarId,
      selectedCalendarName: selectedCalendarName ?? this.selectedCalendarName,
      callAlertEnabled: callAlertEnabled ?? this.callAlertEnabled,
      nagIncompleteReminders: nagIncompleteReminders ?? this.nagIncompleteReminders,
    );
  }
}
