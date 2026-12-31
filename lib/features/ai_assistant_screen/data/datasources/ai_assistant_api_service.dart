import 'package:smartcard_flutter/core/services/api_config.dart';
import 'package:smartcard_flutter/core/services/dio_client.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_language_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_task_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_turn_response_model.dart';

class AiAssistantApiService {
  final DioClient _client;

  AiAssistantApiService({DioClient? client}) : _client = client ?? DioClient();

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
    List<Map<String, dynamic>> calendarBusySlots = const [],
  }) async {
    final now = DateTime.now();
    final offset = now.timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    final hh = offset.inHours.abs().toString().padLeft(2, '0');
    final mm = (offset.inMinutes.abs() % 60).toString().padLeft(2, '0');
    final nowIso = '${now.toIso8601String().split('.').first}$sign$hh:$mm';

    final res = await _client.dio.post(ApiConfig.aiAssistantTurn, data: {
      'conversation_id': ?conversationId,
      'text': text,
      'input_mode': inputMode,
      'language_code': languageCode,
      'timezone': 'Asia/Kolkata',
      'now_iso': nowIso,
      'pending_draft': ?pendingDraft,
      if (calendarBusySlots.isNotEmpty) 'calendar_busy_slots': calendarBusySlots,
    });
    return AiTurnResponseModel.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<Map<String, dynamic>> fetchDailyBriefing({required String languageCode}) async {
    final res = await _client.dio.post(ApiConfig.aiAssistantBriefing, data: {
      'language_code': languageCode,
      'timezone': 'Asia/Kolkata',
      'now_iso': DateTime.now().toIso8601String(),
    });
    return Map<String, dynamic>.from(res.data as Map);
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
