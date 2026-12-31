import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smartcard_flutter/core/services/dio_client.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/datasources/ai_assistant_api_service.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/datasources/ai_task_local_db.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_language_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_task_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_turn_response_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/services/calendar_conflict_service.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/services/reminder_notification_service.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/services/voice_io_service.dart';

class AiAssistantState {
  final List<AiChatMessage> messages;
  final List<AiTaskModel> tasks;
  final List<AiLanguageOption> languages;
  final AiUserPreferencesModel preferences;
  final List<String> quickReplies;
  final Map<String, dynamic>? pendingDraft;
  final int? conversationId;
  final bool isSending;
  final bool isLoadingTasks;
  final bool isListening;
  final String liveTranscript;
  final double soundLevel;
  final String? errorMessage;

  const AiAssistantState({
    this.messages = const [],
    this.tasks = const [],
    this.languages = AiLanguageOption.defaults,
    this.preferences = const AiUserPreferencesModel(),
    this.quickReplies = const [
      'Schedule a client meeting tomorrow',
      'Remind me to follow up',
      'What is on my schedule today?',
      'How many card views did I get this week?',
    ],
    this.pendingDraft,
    this.conversationId,
    this.isSending = false,
    this.isLoadingTasks = false,
    this.isListening = false,
    this.liveTranscript = '',
    this.soundLevel = 0.0,
    this.errorMessage,
  });

  AiAssistantState copyWith({
    List<AiChatMessage>? messages,
    List<AiTaskModel>? tasks,
    List<AiLanguageOption>? languages,
    AiUserPreferencesModel? preferences,
    List<String>? quickReplies,
    Map<String, dynamic>? pendingDraft,
    bool clearPendingDraft = false,
    int? conversationId,
    bool? isSending,
    bool? isLoadingTasks,
    bool? isListening,
    String? liveTranscript,
    double? soundLevel,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AiAssistantState(
      messages: messages ?? this.messages,
      tasks: tasks ?? this.tasks,
      languages: languages ?? this.languages,
      preferences: preferences ?? this.preferences,
      quickReplies: quickReplies ?? this.quickReplies,
      pendingDraft: clearPendingDraft ? null : (pendingDraft ?? this.pendingDraft),
      conversationId: conversationId ?? this.conversationId,
      isSending: isSending ?? this.isSending,
      isLoadingTasks: isLoadingTasks ?? this.isLoadingTasks,
      isListening: isListening ?? this.isListening,
      liveTranscript: liveTranscript ?? this.liveTranscript,
      soundLevel: soundLevel ?? this.soundLevel,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class AiAssistantViewModel extends Notifier<AiAssistantState> {
  final AiAssistantApiService _api = AiAssistantApiService();
  final AiTaskLocalDb _localDb = AiTaskLocalDb();
  final VoiceIoService _voice = VoiceIoService();
  final ReminderNotificationService _reminders = ReminderNotificationService();
  final CalendarConflictService _calendar = CalendarConflictService();

  bool _bootstrapped = false;

  @override
  AiAssistantState build() {
    ref.onDispose(() {
      _voice.dispose();
    });
    return const AiAssistantState();
  }

  Future<void> bootstrap() async {
    if (_bootstrapped) {
      await loadTasks();
      return;
    }
    _bootstrapped = true;

    final cached = await _localDb.loadCachedTasks();
    if (cached.isNotEmpty) {
      state = state.copyWith(tasks: cached);
    }

    try {
      final results = await Future.wait([
        _api.fetchLanguages(),
        _api.fetchPreferences(),
      ]);
      final langs = results[0] as List<AiLanguageOption>;
      final prefs = results[1] as AiUserPreferencesModel;
      final activeLang = AiLanguageOption.byCode(prefs.preferredLanguage);
      state = state.copyWith(
        languages: langs,
        preferences: prefs,
        messages: state.messages.isEmpty
            ? [AiChatMessage(isUser: false, text: activeLang.greeting, timestamp: DateTime.now())]
            : state.messages,
      );
      await _reminders.scheduleDailyBriefing(
        enabled: prefs.dailyBriefingEnabled,
        timeHHmmss: prefs.dailyBriefingTime,
        languageCode: prefs.preferredLanguage,
      );
    } catch (e) {
      debugPrint('AiAssistant bootstrap partial fallback: $e');
      if (state.messages.isEmpty) {
        final activeLang = AiLanguageOption.byCode(state.preferences.preferredLanguage);
        state = state.copyWith(
          messages: [AiChatMessage(isUser: false, text: activeLang.greeting, timestamp: DateTime.now())],
        );
      }
    }

    await loadTasks();
  }

  /// Seeds a pre-filled follow-up draft (e.g., right after scanning a QR or visiting card)
  /// or immediately triggers the daily voice briefing when launched from notification tap.
  Future<void> startWithContext({
    String? initialPrompt,
    Map<String, dynamic>? initialDraft,
    bool autoPlayBriefing = false,
  }) async {
    await bootstrap();
    if (initialDraft != null && initialDraft.isNotEmpty) {
      state = state.copyWith(pendingDraft: Map<String, dynamic>.from(initialDraft));
    }
    if (autoPlayBriefing) {
      await playDailyBriefing();
      return;
    }
    final prompt = (initialPrompt ?? '').trim();
    if (prompt.isNotEmpty) {
      await sendMessage(prompt, inputMode: 'text');
    }
  }

  Future<void> _flushOfflineSyncQueue() async {
    final ops = await _localDb.getPendingSyncOps();
    for (final op in ops) {
      try {
        if (op.opType == 'UPDATE_STATUS' && op.serverId != null) {
          await _api.updateTask(op.serverId!, op.payload);
        } else if (op.opType == 'DELETE' && op.serverId != null) {
          await _api.deleteTask(op.serverId!);
        } else if (op.opType == 'UPSERT') {
          await _api.createTask(AiTaskModel.fromJson(op.payload));
        }
        await _localDb.removeSyncOp(op.id);
      } catch (_) {
        break;
      }
    }
  }

  Future<void> loadTasks() async {
    state = state.copyWith(isLoadingTasks: true, clearError: true);
    try {
      await _flushOfflineSyncQueue();
      final tasks = await _api.fetchTasks();
      await _localDb.replaceAllTasks(tasks);
      for (final t in tasks.where((x) => x.status == 'PENDING').take(15)) {
        await _reminders.scheduleTaskReminder(t);
      }
      state = state.copyWith(tasks: tasks, isLoadingTasks: false);
    } catch (e) {
      final cached = await _localDb.loadCachedTasks();
      state = state.copyWith(
        tasks: cached,
        isLoadingTasks: false,
        errorMessage: DioClient.getErrorMessage(e, 'Could not sync AI tasks.'),
      );
    }
  }

  Future<void> toggleVoiceListening() async {
    if (state.isListening) {
      await _voice.stopListening();
      final pending = state.liveTranscript.trim();
      state = state.copyWith(isListening: false, liveTranscript: '', soundLevel: 0.0);
      if (pending.isNotEmpty) {
        await sendMessage(pending, inputMode: 'voice');
      }
      return;
    }

    state = state.copyWith(clearError: true, liveTranscript: '');
    final started = await _voice.startListening(
      localeId: state.preferences.preferredLanguage,
      onSoundLevel: (lvl) {
        state = state.copyWith(soundLevel: lvl.clamp(0.0, 12.0));
      },
      onResult: (partial, isFinal) {
        state = state.copyWith(liveTranscript: partial);
        if (isFinal) {
          final finalText = partial.trim();
          state = state.copyWith(isListening: false, liveTranscript: '', soundLevel: 0.0);
          if (finalText.isNotEmpty) {
            sendMessage(finalText, inputMode: 'voice');
          }
        }
      },
    );

    if (!started) {
      state = state.copyWith(
        isListening: false,
        errorMessage: 'Microphone permission or speech recognition is unavailable on this device.',
      );
    } else {
      state = state.copyWith(isListening: true);
    }
  }

  Future<void> stopVoice() async {
    await _voice.stopListening();
    await _voice.stopSpeaking();
    state = state.copyWith(isListening: false, liveTranscript: '', soundLevel: 0.0);
  }

  Future<void> previewVoice({
    String? text,
    String? languageCode,
    double? speechRate,
  }) async {
    final langCode = languageCode ?? state.preferences.preferredLanguage;
    final sample = (text ?? '').trim().isNotEmpty
        ? text!.trim()
        : AiLanguageOption.byCode(langCode).greeting;
    await _voice.speak(
      text: sample,
      languageCode: langCode,
      speechRate: speechRate ?? state.preferences.speechRate,
    );
  }

  Future<List<Map<String, dynamic>>> _collectCalendarBusySlots() async {
    try {
      final hasPerm = await _calendar.hasCalendarPermission();
      if (!hasPerm && !state.preferences.calendarSyncEnabled) return const [];
      return await _calendar
          .fetchBusySlots(requestIfNeeded: false)
          .timeout(const Duration(seconds: 2), onTimeout: () => const []);
    } catch (_) {
      return const [];
    }
  }

  Future<void> sendMessage(
    String rawText, {
    String inputMode = 'text',
    Map<String, dynamic>? draftOverride,
    bool speakReplyOverride = false,
  }) async {
    final text = rawText.trim();
    if (text.isEmpty || state.isSending) return;

    await _voice.stopSpeaking();
    final updatedMessages = [
      ...state.messages,
      AiChatMessage(isUser: true, text: text, timestamp: DateTime.now()),
    ];
    state = state.copyWith(messages: updatedMessages, isSending: true, clearError: true);

    try {
      final busySlots = await _collectCalendarBusySlots();
      final response = await _api.sendTurn(
        text: text,
        inputMode: inputMode,
        languageCode: state.preferences.preferredLanguage,
        conversationId: state.conversationId,
        pendingDraft: draftOverride ?? state.pendingDraft,
        calendarBusySlots: busySlots,
      );

      final assistantMsg = AiChatMessage(
        isUser: false,
        text: response.spokenReply.isNotEmpty ? response.spokenReply : 'Done.',
        timestamp: DateTime.now(),
        smartCardAction: response.smartCardAction,
        conflictInfo: response.conflictInfo,
        savedTask: response.savedTask,
      );

      final nextTasks = response.savedTask != null
          ? [
              response.savedTask!,
              ...state.tasks.where((t) => t.id != response.savedTask!.id),
            ]
          : state.tasks;

      if (response.savedTask != null) {
        await _reminders.scheduleTaskReminder(response.savedTask!);
        await _localDb.replaceAllTasks(nextTasks);
        if (state.preferences.calendarSyncEnabled && response.savedTask!.type == 'FIXED_EVENT') {
          await _calendar.syncEventToDeviceCalendar(response.savedTask!);
        }
      }

      state = state.copyWith(
        messages: [...state.messages, assistantMsg],
        tasks: nextTasks,
        conversationId: response.conversationId ?? state.conversationId,
        pendingDraft: response.draft,
        clearPendingDraft: response.draft == null,
        quickReplies: response.quickReplies,
        isSending: false,
      );

      final shouldSpeak =
          inputMode == 'voice' ||
          speakReplyOverride ||
          response.smartCardAction?.type == 'VIEW_CARD_STATS';

      if (shouldSpeak && assistantMsg.text.isNotEmpty) {
        await _voice.speak(
          text: assistantMsg.text,
          languageCode: state.preferences.preferredLanguage,
          speechRate: state.preferences.speechRate,
          onCompleted: () {
            if (inputMode == 'voice' &&
                state.preferences.autoListen &&
                (response.action == 'ASK_FOLLOW_UP' || response.action == 'RESOLVE_CONFLICT')) {
              toggleVoiceListening();
            }
          },
        );
      }
    } catch (e) {
      final msg = DioClient.getErrorMessage(e, 'Unable to reach SmartCard AI right now.');
      state = state.copyWith(
        isSending: false,
        errorMessage: msg,
        messages: [
          ...state.messages,
          AiChatMessage(isUser: false, text: msg, timestamp: DateTime.now()),
        ],
      );
    }
  }

  /// Resolves a calendar conflict by picking one of the suggested free ISO slots.
  Future<void> resolveConflictWithSlot(String slotIso) async {
    final draft = Map<String, dynamic>.from(state.pendingDraft ?? const {});
    draft['start_datetime'] = slotIso;
    draft['conflict_overridden'] = false;
    final dt = DateTime.tryParse(slotIso)?.toLocal();
    final label = dt != null
        ? '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}'
        : slotIso;
    await sendMessage(
      'Move it to $label ($slotIso) and save.',
      inputMode: 'text',
      draftOverride: draft,
    );
  }

  /// Overrides a detected calendar conflict and commits the appointment anyway.
  Future<void> overrideConflictAndSave() async {
    final draft = Map<String, dynamic>.from(state.pendingDraft ?? const {});
    draft['conflict_overridden'] = true;
    draft['conflict_reason'] = 'User confirmed conflict override';
    await sendMessage(
      'Override the calendar conflict and book this slot anyway.',
      inputMode: 'text',
      draftOverride: draft,
    );
  }

  /// Cancels the pending draft/conflict without saving.
  void cancelPendingDraft() {
    state = state.copyWith(
      clearPendingDraft: true,
      quickReplies: const [
        'Schedule a client meeting tomorrow',
        'Remind me to follow up',
        'What is on my schedule today?',
      ],
      messages: [
        ...state.messages,
        AiChatMessage(
          isUser: false,
          text: 'Cancelled. Let me know whenever you want to schedule something else.',
          timestamp: DateTime.now(),
        ),
      ],
    );
  }

  Future<void> playDailyBriefing() async {
    state = state.copyWith(isSending: true, clearError: true);
    try {
      final data = await _api.fetchDailyBriefing(
        languageCode: state.preferences.preferredLanguage,
      );
      final script = (data['spoken_script'] ?? 'You are all caught up for today.').toString();
      state = state.copyWith(
        isSending: false,
        messages: [
          ...state.messages,
          AiChatMessage(isUser: false, text: script, timestamp: DateTime.now()),
        ],
      );
      await _voice.speak(
        text: script,
        languageCode: state.preferences.preferredLanguage,
        speechRate: state.preferences.speechRate,
      );
    } catch (e) {
      state = state.copyWith(
        isSending: false,
        errorMessage: DioClient.getErrorMessage(e, 'Could not load daily briefing.'),
      );
    }
  }

  Future<void> toggleTaskCompleted(AiTaskModel task) async {
    if (task.id == null) return;
    final nextStatus = task.status == 'COMPLETED' ? 'PENDING' : 'COMPLETED';
    final optimistic = task.copyWith(status: nextStatus);
    final optimisticList = state.tasks.map((t) => t.id == task.id ? optimistic : t).toList();
    state = state.copyWith(tasks: optimisticList);
    await _localDb.replaceAllTasks(optimisticList);
    if (nextStatus == 'COMPLETED') {
      await _reminders.cancelTaskReminder(task.id!);
    } else {
      await _reminders.scheduleTaskReminder(optimistic);
    }
    try {
      final updated = await _api.updateTask(task.id!, {'status': nextStatus});
      final nextList = state.tasks.map((t) => t.id == task.id ? updated : t).toList();
      await _localDb.replaceAllTasks(nextList);
      state = state.copyWith(tasks: nextList);
    } catch (_) {
      await _localDb.enqueueSyncOp(
        opType: 'UPDATE_STATUS',
        serverId: task.id,
        payload: {'status': nextStatus},
      );
    }
  }

  Future<void> deleteTask(AiTaskModel task) async {
    if (task.id == null) return;
    final optimisticList = state.tasks.where((t) => t.id != task.id).toList();
    state = state.copyWith(tasks: optimisticList);
    await _localDb.replaceAllTasks(optimisticList);
    await _reminders.cancelTaskReminder(task.id!);
    try {
      await _api.deleteTask(task.id!);
    } catch (_) {
      await _localDb.enqueueSyncOp(opType: 'DELETE', serverId: task.id);
    }
  }

  Future<void> updateLanguage(String languageCode) async {
    await updatePreferences(state.preferences.copyWith(preferredLanguage: languageCode));
  }

  Future<bool> toggleCalendarSync(bool enabled) async {
    if (enabled) {
      final granted = await _calendar.requestCalendarPermission();
      if (!granted) {
        await updatePreferences(state.preferences.copyWith(calendarSyncEnabled: false));
        return false;
      }
    }
    await updatePreferences(state.preferences.copyWith(calendarSyncEnabled: enabled));
    return true;
  }

  Future<void> updatePreferences(AiUserPreferencesModel nextPrefs) async {
    state = state.copyWith(preferences: nextPrefs);
    await _reminders.scheduleDailyBriefing(
      enabled: nextPrefs.dailyBriefingEnabled,
      timeHHmmss: nextPrefs.dailyBriefingTime,
      languageCode: nextPrefs.preferredLanguage,
    );
    try {
      final saved = await _api.savePreferences(nextPrefs);
      state = state.copyWith(preferences: saved);
    } catch (_) {}
  }
}

final aiAssistantViewModelProvider =
    NotifierProvider<AiAssistantViewModel, AiAssistantState>(AiAssistantViewModel.new);
