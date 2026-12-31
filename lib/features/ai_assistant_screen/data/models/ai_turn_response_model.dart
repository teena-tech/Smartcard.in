import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_task_model.dart';

class AiSmartCardAction {
  final String type;
  final bool confirmRequired;
  final String? label;
  final int? contactId;
  final String? contactName;
  final String? phone;
  final String? searchQuery;
  final String? locationQuery;

  const AiSmartCardAction({
    this.type = 'NONE',
    this.confirmRequired = true,
    this.label,
    this.contactId,
    this.contactName,
    this.phone,
    this.searchQuery,
    this.locationQuery,
  });

  factory AiSmartCardAction.fromJson(Map<String, dynamic> json) {
    return AiSmartCardAction(
      type: (json['type'] ?? 'NONE').toString(),
      confirmRequired: json['confirm_required'] != false,
      label: json['label']?.toString(),
      contactId: int.tryParse((json['contact_id'] ?? '').toString()),
      contactName: json['contact_name']?.toString(),
      phone: json['phone']?.toString(),
      searchQuery: json['search_query']?.toString(),
      locationQuery: json['location_query']?.toString(),
    );
  }
}

class AiConflictInfo {
  final bool hasConflict;
  final String? conflictingTitle;
  final String? conflictingStartIso;
  final String? conflictingEndIso;
  final List<String> suggestedSlots;

  const AiConflictInfo({
    this.hasConflict = false,
    this.conflictingTitle,
    this.conflictingStartIso,
    this.conflictingEndIso,
    this.suggestedSlots = const [],
  });

  factory AiConflictInfo.fromJson(Map<String, dynamic> json) {
    final slots = json['suggested_slots'];
    return AiConflictInfo(
      hasConflict: json['has_conflict'] == true,
      conflictingTitle: json['conflicting_title']?.toString(),
      conflictingStartIso: json['conflicting_start_iso']?.toString(),
      conflictingEndIso: json['conflicting_end_iso']?.toString(),
      suggestedSlots: slots is List ? slots.map((e) => e.toString()).toList() : const [],
    );
  }
}

class AiTurnResponseModel {
  final int? conversationId;
  final String action;
  final String spokenReply;
  final Map<String, dynamic>? draft;
  final String? missingField;
  final bool canSkip;
  final List<String> quickReplies;
  final AiConflictInfo? conflictInfo;
  final AiSmartCardAction? smartCardAction;
  final bool confirmRequired;
  final bool readyToSave;
  final AiTaskModel? savedTask;

  const AiTurnResponseModel({
    this.conversationId,
    required this.action,
    required this.spokenReply,
    this.draft,
    this.missingField,
    this.canSkip = false,
    this.quickReplies = const [],
    this.conflictInfo,
    this.smartCardAction,
    this.confirmRequired = false,
    this.readyToSave = false,
    this.savedTask,
  });

  factory AiTurnResponseModel.fromJson(Map<String, dynamic> json) {
    final qr = json['quick_replies'];
    return AiTurnResponseModel(
      conversationId: int.tryParse((json['conversation_id'] ?? '').toString()),
      action: (json['action'] ?? 'GENERAL_CHAT').toString(),
      spokenReply: (json['spoken_reply'] ?? '').toString(),
      draft: json['draft'] is Map<String, dynamic>
          ? Map<String, dynamic>.from(json['draft'] as Map)
          : null,
      missingField: json['missing_field']?.toString(),
      canSkip: json['can_skip'] == true,
      quickReplies: qr is List ? qr.map((e) => e.toString()).toList() : const [],
      conflictInfo: json['conflict_info'] is Map
          ? AiConflictInfo.fromJson(Map<String, dynamic>.from(json['conflict_info'] as Map))
          : null,
      smartCardAction: json['smartcard_action'] is Map
          ? AiSmartCardAction.fromJson(Map<String, dynamic>.from(json['smartcard_action'] as Map))
          : null,
      confirmRequired: json['confirm_required'] == true,
      readyToSave: json['ready_to_save'] == true,
      savedTask: json['saved_task'] is Map
          ? AiTaskModel.fromJson(Map<String, dynamic>.from(json['saved_task'] as Map))
          : null,
    );
  }
}

class AiChatMessage {
  final bool isUser;
  final String text;
  final DateTime timestamp;
  final AiSmartCardAction? smartCardAction;
  final AiConflictInfo? conflictInfo;
  final AiTaskModel? savedTask;

  const AiChatMessage({
    required this.isUser,
    required this.text,
    required this.timestamp,
    this.smartCardAction,
    this.conflictInfo,
    this.savedTask,
  });
}
