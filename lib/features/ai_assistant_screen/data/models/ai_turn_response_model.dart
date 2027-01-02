import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_task_model.dart';

class AiSmartCardAction {
  final String type;
  final bool confirmRequired;
  final String? label;
  final String? subtitle;
  final int? contactId;
  final String? contactName;
  final String? phone;
  final String? searchQuery;
  final String? locationQuery;
  final int? cardId;
  final String? section;
  final String? subMode;
  final String? scannerMode;
  final String? tab;
  final String? webRoute;

  const AiSmartCardAction({
    this.type = 'NONE',
    this.confirmRequired = false,
    this.label,
    this.subtitle,
    this.contactId,
    this.contactName,
    this.phone,
    this.searchQuery,
    this.locationQuery,
    this.cardId,
    this.section,
    this.subMode,
    this.scannerMode,
    this.tab,
    this.webRoute,
  });

  bool get isActionable => type.trim().isNotEmpty && type.toUpperCase() != 'NONE';

  factory AiSmartCardAction.fromJson(Map<String, dynamic> json) {
    final rawType = (json['type'] ?? 'NONE').toString().trim().toUpperCase();
    return AiSmartCardAction(
      type: rawType.isEmpty ? 'NONE' : rawType,
      confirmRequired: json['confirm_required'] == true,
      label: json['label']?.toString(),
      subtitle: json['subtitle']?.toString(),
      contactId: int.tryParse((json['contact_id'] ?? '').toString()),
      contactName: json['contact_name']?.toString(),
      phone: json['phone']?.toString(),
      searchQuery: json['search_query']?.toString(),
      locationQuery: json['location_query']?.toString(),
      cardId: int.tryParse((json['card_id'] ?? '').toString()),
      section: json['section']?.toString(),
      subMode: json['sub_mode']?.toString(),
      scannerMode: json['scanner_mode']?.toString(),
      tab: json['tab']?.toString(),
      webRoute: json['web_route']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'type': type,
        'confirm_required': confirmRequired,
        if (label != null) 'label': label,
        if (subtitle != null) 'subtitle': subtitle,
        if (contactId != null) 'contact_id': contactId,
        if (contactName != null) 'contact_name': contactName,
        if (phone != null) 'phone': phone,
        if (searchQuery != null) 'search_query': searchQuery,
        if (locationQuery != null) 'location_query': locationQuery,
        if (cardId != null) 'card_id': cardId,
        if (section != null) 'section': section,
        if (subMode != null) 'sub_mode': subMode,
        if (scannerMode != null) 'scanner_mode': scannerMode,
        if (tab != null) 'tab': tab,
        if (webRoute != null) 'web_route': webRoute,
      };
}

class AiConflictInfo {
  final bool hasConflict;
  final String? conflictingTitle;
  final String? conflictingStartIso;
  final String? conflictingEndIso;
  final String? sourceLabel;
  final List<String> suggestedSlots;

  const AiConflictInfo({
    this.hasConflict = false,
    this.conflictingTitle,
    this.conflictingStartIso,
    this.conflictingEndIso,
    this.sourceLabel,
    this.suggestedSlots = const [],
  });

  factory AiConflictInfo.fromJson(Map<String, dynamic> json) {
    final slots = json['suggested_slots'];
    return AiConflictInfo(
      hasConflict: json['has_conflict'] == true,
      conflictingTitle: json['conflicting_title']?.toString(),
      conflictingStartIso: json['conflicting_start_iso']?.toString(),
      conflictingEndIso: json['conflicting_end_iso']?.toString(),
      sourceLabel: json['source_label']?.toString(),
      suggestedSlots: slots is List ? slots.map((e) => e.toString()).toList() : const [],
    );
  }

  Map<String, dynamic> toJson() => {
        'has_conflict': hasConflict,
        if (conflictingTitle != null) 'conflicting_title': conflictingTitle,
        if (conflictingStartIso != null) 'conflicting_start_iso': conflictingStartIso,
        if (conflictingEndIso != null) 'conflicting_end_iso': conflictingEndIso,
        if (sourceLabel != null) 'source_label': sourceLabel,
        'suggested_slots': suggestedSlots,
        if (suggestedSlots.isNotEmpty) 'suggested_start_iso': suggestedSlots.first,
      };
}

class AiDiffRow {
  final String field;
  final String label;
  final String before;
  final String after;

  const AiDiffRow({
    required this.field,
    required this.label,
    required this.before,
    required this.after,
  });

  factory AiDiffRow.fromJson(Map<String, dynamic> json) {
    return AiDiffRow(
      field: (json['field'] ?? '').toString(),
      label: (json['label'] ?? json['field'] ?? '').toString(),
      before: (json['before'] ?? '—').toString(),
      after: (json['after'] ?? '—').toString(),
    );
  }
}

class AiPendingConfirmationModel {
  final String confirmationToken;
  final int? auditId;
  final String actionType;
  final String targetTable;
  final int? targetId;
  final String targetLabel;
  final String summary;
  final Map<String, dynamic> before;
  final Map<String, dynamic> after;
  final List<AiDiffRow> diffRows;
  final List<String> refreshScopes;
  final String? expiresAt;
  final AiSmartCardAction? fallbackAction;

  const AiPendingConfirmationModel({
    required this.confirmationToken,
    this.auditId,
    required this.actionType,
    this.targetTable = '',
    this.targetId,
    this.targetLabel = 'SmartCard Data',
    this.summary = '',
    this.before = const {},
    this.after = const {},
    this.diffRows = const [],
    this.refreshScopes = const [],
    this.expiresAt,
    this.fallbackAction,
  });

  factory AiPendingConfirmationModel.fromJson(Map<String, dynamic> json) {
    final rawDiffs = json['diff_rows'];
    final diffs = rawDiffs is List
        ? rawDiffs
            .whereType<Map>()
            .map((m) => AiDiffRow.fromJson(Map<String, dynamic>.from(m)))
            .toList()
        : <AiDiffRow>[];
    final rawScopes = json['refresh_scopes'];
    return AiPendingConfirmationModel(
      confirmationToken: (json['confirmation_token'] ?? '').toString(),
      auditId: int.tryParse((json['audit_id'] ?? '').toString()),
      actionType: (json['action_type'] ?? '').toString(),
      targetTable: (json['target_table'] ?? '').toString(),
      targetId: int.tryParse((json['target_id'] ?? '').toString()),
      targetLabel: (json['target_label'] ?? 'SmartCard Data').toString(),
      summary: (json['summary'] ?? '').toString(),
      before: json['before'] is Map ? Map<String, dynamic>.from(json['before'] as Map) : const {},
      after: json['after'] is Map ? Map<String, dynamic>.from(json['after'] as Map) : const {},
      diffRows: diffs,
      refreshScopes: rawScopes is List ? rawScopes.map((e) => e.toString()).toList() : const [],
      expiresAt: json['expires_at']?.toString(),
      fallbackAction: json['fallback_action'] is Map
          ? AiSmartCardAction.fromJson(Map<String, dynamic>.from(json['fallback_action'] as Map))
          : null,
    );
  }
}

class AiConfirmActionResult {
  final String status;
  final int? auditId;
  final String actionType;
  final String summary;
  final List<String> refreshScopes;
  final String spokenReply;
  final Map<String, dynamic>? updatedEntity;

  const AiConfirmActionResult({
    required this.status,
    this.auditId,
    this.actionType = '',
    this.summary = '',
    this.refreshScopes = const [],
    this.spokenReply = '',
    this.updatedEntity,
  });

  bool get isConfirmed => status.toUpperCase() == 'CONFIRMED';

  factory AiConfirmActionResult.fromJson(Map<String, dynamic> json) {
    final scopes = json['refresh_scopes'];
    return AiConfirmActionResult(
      status: (json['status'] ?? 'CANCELLED').toString(),
      auditId: int.tryParse((json['audit_id'] ?? '').toString()),
      actionType: (json['action_type'] ?? '').toString(),
      summary: (json['summary'] ?? '').toString(),
      refreshScopes: scopes is List ? scopes.map((e) => e.toString()).toList() : const [],
      spokenReply: (json['spoken_reply'] ?? '').toString(),
      updatedEntity: json['updated_entity'] is Map
          ? Map<String, dynamic>.from(json['updated_entity'] as Map)
          : null,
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
  final String conflictResolution;
  final AiSmartCardAction? smartCardAction;
  final List<AiSmartCardAction> actionButtons;
  final AiPendingConfirmationModel? pendingConfirmation;
  final AiConfirmActionResult? confirmedAction;
  final List<String> refreshScopes;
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
    this.conflictResolution = 'NONE',
    this.smartCardAction,
    this.actionButtons = const [],
    this.pendingConfirmation,
    this.confirmedAction,
    this.refreshScopes = const [],
    this.confirmRequired = false,
    this.readyToSave = false,
    this.savedTask,
  });

  factory AiTurnResponseModel.fromJson(Map<String, dynamic> json) {
    final qr = json['quick_replies'];
    final singleAction = json['smartcard_action'] is Map
        ? AiSmartCardAction.fromJson(Map<String, dynamic>.from(json['smartcard_action'] as Map))
        : null;

    final parsedButtons = <AiSmartCardAction>[];
    final seenKeys = <String>{};
    final rawButtons = json['action_buttons'];
    if (rawButtons is List) {
      for (final item in rawButtons) {
        if (item is Map) {
          final btn = AiSmartCardAction.fromJson(Map<String, dynamic>.from(item));
          final dedupeKey = '${btn.type}:${btn.section ?? ''}:${btn.subMode ?? ''}:${btn.tab ?? ''}:${btn.cardId ?? ''}';
          if (btn.isActionable && seenKeys.add(dedupeKey)) {
            parsedButtons.add(btn);
          }
        }
      }
    }
    if (parsedButtons.isEmpty && singleAction != null && singleAction.isActionable) {
      parsedButtons.add(singleAction);
    }

    final rawRefreshScopes = json['refresh_scopes'];
    return AiTurnResponseModel(
      conversationId: int.tryParse((json['conversation_id'] ?? '').toString()),
      action: (json['action'] ?? 'GENERAL_CHAT').toString(),
      spokenReply: (json['spoken_reply'] ?? '').toString(),
      draft: json['draft'] is Map<String, dynamic>
          ? Map<String, dynamic>.from(json['draft'] as Map)
          : (json['draft'] is Map ? Map<String, dynamic>.from(json['draft'] as Map) : null),
      missingField: json['missing_field']?.toString(),
      canSkip: json['can_skip'] == true,
      quickReplies: qr is List ? qr.map((e) => e.toString()).toList() : const [],
      conflictInfo: json['conflict_info'] is Map
          ? AiConflictInfo.fromJson(Map<String, dynamic>.from(json['conflict_info'] as Map))
          : null,
      conflictResolution: (json['conflict_resolution'] ?? 'NONE').toString(),
      smartCardAction: singleAction,
      actionButtons: parsedButtons.take(3).toList(),
      pendingConfirmation: json['pending_confirmation'] is Map
          ? AiPendingConfirmationModel.fromJson(
              Map<String, dynamic>.from(json['pending_confirmation'] as Map),
            )
          : null,
      confirmedAction: json['confirmed_action'] is Map
          ? AiConfirmActionResult.fromJson(
              Map<String, dynamic>.from(json['confirmed_action'] as Map),
            )
          : null,
      refreshScopes: rawRefreshScopes is List
          ? rawRefreshScopes.map((e) => e.toString()).toList()
          : const [],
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
  final List<AiSmartCardAction> actionButtons;
  final AiConflictInfo? conflictInfo;
  final AiTaskModel? savedTask;

  const AiChatMessage({
    required this.isUser,
    required this.text,
    required this.timestamp,
    this.smartCardAction,
    this.actionButtons = const [],
    this.conflictInfo,
    this.savedTask,
  });

  List<AiSmartCardAction> get effectiveActionButtons {
    if (actionButtons.isNotEmpty) {
      return actionButtons.where((a) => a.isActionable).toList();
    }
    if (smartCardAction != null && smartCardAction!.isActionable) {
      return [smartCardAction!];
    }
    return const [];
  }
}
