import 'package:smartcard_flutter/core/services/api_config.dart';
import 'package:smartcard_flutter/core/services/dio_client.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_history_entry_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_language_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_task_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_turn_response_model.dart';

class AiAssistantApiService {
  final DioClient _client;

  AiAssistantApiService({DioClient? client}) : _client = client ?? DioClient();

  String _formatLocalNowIso() {
    final now = DateTime.now();
    final offset = now.timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    final hh = offset.inHours.abs().toString().padLeft(2, '0');
    final mm = (offset.inMinutes.abs() % 60).toString().padLeft(2, '0');
    return '${now.toIso8601String().split('.').first}$sign$hh:$mm';
  }

  Future<List<AiLanguageOption>> fetchLanguages() async {
    final res = await _client.dio.get(ApiConfig.aiLanguages);
    final list = res.data?['languages'];
    if (list is List && list.isNotEmpty) {
      return list
          .whereType<Map>()
          .map((m) => AiLanguageOption.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    }
    return AiLanguageOption.defaults;
  }

  Future<AiTurnResponseModel> sendTurn({
    required String text,
    required String inputMode,
    required String languageCode,
    int? conversationId,
    Map<String, dynamic>? pendingDraft,
    Map<String, dynamic>? activeConflict,
    String? pendingEventTitle,
    String? pendingConfirmationToken,
    List<Map<String, dynamic>> calendarBusySlots = const [],
    List<Map<String, dynamic>> externalCalendarEvents = const [],
  }) async {
    final res = await _client.dio.post(ApiConfig.aiAssistantTurn, data: {
      'conversation_id': ?conversationId,
      'text': text,
      'input_mode': inputMode,
      'language_code': languageCode,
      'timezone': 'Asia/Kolkata',
      'now_iso': _formatLocalNowIso(),
      'pending_draft': ?pendingDraft,
      'active_conflict': ?activeConflict,
      if (pendingEventTitle != null && pendingEventTitle.trim().isNotEmpty)
        'pending_event_title': pendingEventTitle.trim(),
      if (pendingConfirmationToken != null && pendingConfirmationToken.trim().isNotEmpty)
        'pending_confirmation_token': pendingConfirmationToken.trim(),
      if (calendarBusySlots.isNotEmpty) 'calendar_busy_slots': calendarBusySlots,
      if (externalCalendarEvents.isNotEmpty)
        'external_calendar_events': externalCalendarEvents,
    });
    return AiTurnResponseModel.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<AiConfirmActionResult> confirmDataAction({
    required String confirmationToken,
    required String decision,
    required String languageCode,
  }) async {
    final res = await _client.dio.post(ApiConfig.aiAssistantConfirmAction, data: {
      'confirmation_token': confirmationToken,
      'decision': decision,
      'language_code': languageCode,
    });
    return AiConfirmActionResult.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<String?> fetchConflictPrompt({
    required String languageCode,
    required String proposedTitle,
    required AiConflictInfo conflictInfo,
  }) async {
    try {
      final res = await _client.dio.post(ApiConfig.aiAssistantConflictPrompt, data: {
        'language_code': languageCode,
        'proposed_title': proposedTitle,
        'conflicting_title': conflictInfo.conflictingTitle ?? 'Existing Event',
        if (conflictInfo.conflictingStartIso != null)
          'conflicting_start_iso': conflictInfo.conflictingStartIso,
        if (conflictInfo.conflictingEndIso != null)
          'conflicting_end_iso': conflictInfo.conflictingEndIso,
        if (conflictInfo.suggestedSlots.isNotEmpty)
          'suggested_start_iso': conflictInfo.suggestedSlots.first,
        'source_label': conflictInfo.sourceLabel ?? 'Calendar',
      });
      final spoken = (res.data?['spoken_prompt'] ?? '').toString().trim();
      return spoken.isNotEmpty ? spoken : null;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> fetchDailyBriefing({
    required String languageCode,
    List<Map<String, dynamic>> externalCalendarEvents = const [],
  }) async {
    final res = await _client.dio.post(ApiConfig.aiAssistantBriefing, data: {
      'language_code': languageCode,
      'timezone': 'Asia/Kolkata',
      'now_iso': _formatLocalNowIso(),
      if (externalCalendarEvents.isNotEmpty)
        'external_calendar_events': externalCalendarEvents,
    });
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<Map<String, dynamic>> fetchCallAlertScript({
    required String languageCode,
    String? focusEventTitle,
    String? focusEventTime,
  }) async {
    final res = await _client.dio.post(ApiConfig.aiAssistantCallAlertScript, data: {
      'language_code': languageCode,
      'timezone': 'Asia/Kolkata',
      'now_iso': _formatLocalNowIso(),
      if (focusEventTitle != null && focusEventTitle.trim().isNotEmpty)
        'focus_event_title': focusEventTitle.trim(),
      if (focusEventTime != null && focusEventTime.trim().isNotEmpty)
        'focus_event_time': focusEventTime.trim(),
    });
    return Map<String, dynamic>.from(res.data as Map);
  }

  Future<AiTaskModel> reopenTask(int taskId) async {
    final res = await _client.dio.post(ApiConfig.aiTaskReopen(taskId));
    return AiTaskModel.fromJson(Map<String, dynamic>.from(res.data['task'] as Map));
  }

  Future<List<AiHistoryEntryModel>> fetchHistory({
    String? action,
    String? search,
    int limit = 100,
  }) async {
    final res = await _client.dio.get(
      ApiConfig.aiHistory,
      queryParameters: {
        if (action != null && action.trim().isNotEmpty && action.toUpperCase() != 'ALL')
          'action': action.trim().toUpperCase(),
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
        'limit': limit,
      },
    );
    final list = res.data?['history'];
    if (list is List) {
      return list
          .whereType<Map>()
          .map((m) => AiHistoryEntryModel.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    }
    return const [];
  }

  Future<List<AiTaskModel>> fetchTasks({String? status, String? since}) async {
    final res = await _client.dio.get(
      ApiConfig.aiTasks,
      queryParameters: {
        if (status != null && status.isNotEmpty) 'status': status,
        if (since != null && since.isNotEmpty) 'since': since,
      },
    );
    final list = res.data?['tasks'];
    if (list is List) {
      return list
          .whereType<Map>()
          .map((m) => AiTaskModel.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    }
    return const [];
  }

  Future<AiTaskModel> createTask(AiTaskModel task) async {
    final res = await _client.dio.post(ApiConfig.aiTasks, data: task.toJson());
    return AiTaskModel.fromJson(Map<String, dynamic>.from(res.data['task'] as Map));
  }

  Future<AiTaskModel> updateTask(int taskId, Map<String, dynamic> updates) async {
    final res = await _client.dio.put(ApiConfig.aiTask(taskId), data: updates);
    return AiTaskModel.fromJson(Map<String, dynamic>.from(res.data['task'] as Map));
  }

  Future<void> deleteTask(int taskId) async {
    await _client.dio.delete(ApiConfig.aiTask(taskId));
  }

  Future<AiUserPreferencesModel> fetchPreferences() async {
    final res = await _client.dio.get(ApiConfig.aiPreferences);
    return AiUserPreferencesModel.fromJson(
      Map<String, dynamic>.from(res.data['preferences'] as Map),
    );
  }

  Future<AiUserPreferencesModel> savePreferences(AiUserPreferencesModel prefs) async {
    final res = await _client.dio.put(ApiConfig.aiPreferences, data: prefs.toJson());
    return AiUserPreferencesModel.fromJson(
      Map<String, dynamic>.from(res.data['preferences'] as Map),
    );
  }
}
