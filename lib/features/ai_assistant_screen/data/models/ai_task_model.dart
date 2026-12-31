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
  final String priority; // URGENT | HIGH | MEDIUM | LOW
  final String recurrence; // NONE | DAILY | WEEKLY | MONTHLY
  final int reminderMinutesBefore;
  final String meetingFormat;
  final String? location;
  final int? linkedContactId;
  final int? linkedCardId;
  final String? linkedContactName;
  final String? linkedContactPhone;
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
    this.priority = 'MEDIUM',
    this.recurrence = 'NONE',
    this.reminderMinutesBefore = 15,
    this.meetingFormat = 'NONE',
    this.location,
    this.linkedContactId,
    this.linkedCardId,
    this.linkedContactName,
    this.linkedContactPhone,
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
      priority: (json['priority'] ?? 'MEDIUM').toString(),
      recurrence: (json['recurrence'] ?? 'NONE').toString(),
      reminderMinutesBefore: _parseInt(json['reminder_minutes_before']) ?? 15,
      meetingFormat: (json['meeting_format'] ?? 'NONE').toString(),
      location: json['location']?.toString(),
      linkedContactId: _parseInt(json['linked_contact_id']),
      linkedCardId: _parseInt(json['linked_card_id']),
      linkedContactName: json['linked_contact_name']?.toString(),
      linkedContactPhone: json['linked_contact_phone']?.toString(),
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
      'priority': priority,
      'recurrence': recurrence,
      'reminder_minutes_before': reminderMinutesBefore,
      'meeting_format': meetingFormat,
      'location': location,
      'linked_contact_id': linkedContactId,
      'linked_card_id': linkedCardId,
      'linked_contact_name': linkedContactName,
      'linked_contact_phone': linkedContactPhone,
      'status': status,
      'created_by': createdBy,
      'updated_at': updatedAt?.toUtc().toIso8601String(),
    };
  }

  AiTaskModel copyWith({String? status, DateTime? startDatetime}) {
    return AiTaskModel(
      id: id,
      clientUuid: clientUuid,
      type: type,
      taskSubtype: taskSubtype,
      category: category,
      title: title,
      description: description,
      startDatetime: startDatetime ?? this.startDatetime,
      endDatetime: endDatetime,
      dueDatetime: dueDatetime,
      durationMinutes: durationMinutes,
      priority: priority,
      recurrence: recurrence,
      reminderMinutesBefore: reminderMinutesBefore,
      meetingFormat: meetingFormat,
      location: location,
      linkedContactId: linkedContactId,
      linkedCardId: linkedCardId,
      linkedContactName: linkedContactName,
      linkedContactPhone: linkedContactPhone,
      status: status ?? this.status,
      createdBy: createdBy,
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

  const AiUserPreferencesModel({
    this.preferredLanguage = 'en-IN',
    this.speechRate = 1.0,
    this.autoListen = false,
    this.dailyBriefingEnabled = false,
    this.dailyBriefingTime = '08:30:00',
    this.defaultReminderMinutes = 15,
    this.calendarSyncEnabled = false,
  });

  factory AiUserPreferencesModel.fromJson(Map<String, dynamic> json) {
    return AiUserPreferencesModel(
      preferredLanguage: (json['preferred_language'] ?? 'en-IN').toString(),
      speechRate: double.tryParse((json['speech_rate'] ?? '1.0').toString()) ?? 1.0,
      autoListen: json['auto_listen'] == true,
      dailyBriefingEnabled: json['daily_briefing_enabled'] == true,
      dailyBriefingTime: (json['daily_briefing_time'] ?? '08:30:00').toString(),
      defaultReminderMinutes: int.tryParse((json['default_reminder_minutes'] ?? '15').toString()) ?? 15,
      calendarSyncEnabled: json['calendar_sync_enabled'] == true,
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
      };

  AiUserPreferencesModel copyWith({
    String? preferredLanguage,
    double? speechRate,
    bool? autoListen,
    bool? dailyBriefingEnabled,
    String? dailyBriefingTime,
    int? defaultReminderMinutes,
    bool? calendarSyncEnabled,
  }) {
    return AiUserPreferencesModel(
      preferredLanguage: preferredLanguage ?? this.preferredLanguage,
      speechRate: speechRate ?? this.speechRate,
      autoListen: autoListen ?? this.autoListen,
      dailyBriefingEnabled: dailyBriefingEnabled ?? this.dailyBriefingEnabled,
      dailyBriefingTime: dailyBriefingTime ?? this.dailyBriefingTime,
      defaultReminderMinutes: defaultReminderMinutes ?? this.defaultReminderMinutes,
      calendarSyncEnabled: calendarSyncEnabled ?? this.calendarSyncEnabled,
    );
  }
}
