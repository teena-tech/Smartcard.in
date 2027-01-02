class AiHistoryEntryModel {
  final int id;
  final int? taskId;
  final String taskTitle;
  final String taskType; // FIXED_EVENT | FLEXIBLE_TODO | BRIEFING | CALL_ALERT
  final String action; // CREATED | COMPLETED | RESCHEDULED | CONFLICT_OVERRIDDEN | CANCELLED | BRIEFING_DELIVERED | REOPENED
  final String? summary;
  final String actor; // AI | USER | SYSTEM
  final String? languageCode;
  final DateTime? createdAt;

  const AiHistoryEntryModel({
    required this.id,
    this.taskId,
    required this.taskTitle,
    this.taskType = 'FLEXIBLE_TODO',
    required this.action,
    this.summary,
    this.actor = 'AI',
    this.languageCode,
    this.createdAt,
  });

  String get normalizedAction => action.trim().toUpperCase();

  String get actionLabel {
    switch (normalizedAction) {
      case 'CREATED':
        return 'Created';
      case 'COMPLETED':
        return 'Completed';
      case 'RESCHEDULED':
        return 'Rescheduled';
      case 'CONFLICT_OVERRIDDEN':
        return 'Conflict Overridden';
      case 'CANCELLED':
        return 'Cancelled';
      case 'BRIEFING_DELIVERED':
        return 'Briefing Delivered';
      case 'REOPENED':
        return 'Reopened';
      case 'UPDATED':
        return 'Updated';
      default:
        return action.trim().isEmpty ? 'Activity' : action.trim();
    }
  }

  static int? _parseInt(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    return int.tryParse(v.toString());
  }

  static DateTime? _parseDate(dynamic v) {
    if (v == null) return null;
    final s = v.toString().trim();
    if (s.isEmpty) return null;
    return DateTime.tryParse(s)?.toLocal();
  }

  factory AiHistoryEntryModel.fromJson(Map<String, dynamic> json) {
    return AiHistoryEntryModel(
      id: _parseInt(json['id']) ?? 0,
      taskId: _parseInt(json['task_id']),
      taskTitle: (json['task_title'] ?? 'Voice Schedule Activity').toString(),
      taskType: (json['task_type'] ?? 'FLEXIBLE_TODO').toString(),
      action: (json['action'] ?? 'CREATED').toString().toUpperCase(),
      summary: json['summary']?.toString(),
      actor: (json['actor'] ?? 'AI').toString(),
      languageCode: json['language_code']?.toString(),
      createdAt: _parseDate(json['created_at']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        if (taskId != null) 'task_id': taskId,
        'task_title': taskTitle,
        'task_type': taskType,
        'action': action,
        if (summary != null) 'summary': summary,
        'actor': actor,
        if (languageCode != null) 'language_code': languageCode,
        if (createdAt != null) 'created_at': createdAt!.toUtc().toIso8601String(),
      };
}
