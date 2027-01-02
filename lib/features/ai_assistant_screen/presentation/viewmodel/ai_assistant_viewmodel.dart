import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:smartcard_flutter/core/services/dio_client.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/datasources/ai_assistant_api_service.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/datasources/ai_task_local_db.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_history_entry_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_language_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_task_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_turn_response_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/services/calendar_conflict_service.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/services/call_alert_bridge_service.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/services/voice_io_service.dart';

class AiAssistantState {
  final List<AiChatMessage> messages;
  final List<AiTaskModel> tasks;
  final List<AiHistoryEntryModel> history;
  final List<CalendarExternalEvent> externalEvents;
  final List<DeviceCalendarInfo> writableCalendars;
  final List<AiLanguageOption> languages;
  final AiUserPreferencesModel preferences;
  final List<String> quickReplies;
  final Map<String, dynamic>? pendingDraft;
  final String? missingField;
  final bool canSkipDraft;
  final AiConflictInfo? activeConflict;
  final AiPendingConfirmationModel? pendingConfirmation;
  final bool isConfirmingAction;
  final List<String> lastRefreshScopes;
  final int refreshNonce;
  final int? conversationId;
  final bool isSending;
  final bool isLoadingTasks;
  final bool isLoadingHistory;
  final bool isCalendarSyncing;
  final bool calendarPermissionGranted;
  final bool isListening;
  final bool isSpeaking;
  final bool onDeviceSttActive;
  final String liveTranscript;
  final double soundLevel;
  final String? errorMessage;

  const AiAssistantState({
    this.messages = const [],
    this.tasks = const [],
    this.history = const [],
    this.externalEvents = const [],
    this.writableCalendars = const [],
    this.languages = AiLanguageOption.defaults,
    this.preferences = const AiUserPreferencesModel(),
    this.quickReplies = const [],
    this.pendingDraft,
    this.missingField,
    this.canSkipDraft = false,
    this.activeConflict,
    this.pendingConfirmation,
    this.isConfirmingAction = false,
    this.lastRefreshScopes = const [],
    this.refreshNonce = 0,
    this.conversationId,
    this.isSending = false,
    this.isLoadingTasks = false,
    this.isLoadingHistory = false,
    this.isCalendarSyncing = false,
    this.calendarPermissionGranted = false,
    this.isListening = false,
    this.isSpeaking = false,
    this.onDeviceSttActive = false,
    this.liveTranscript = '',
    this.soundLevel = 0.0,
    this.errorMessage,
  });

  AiAssistantState copyWith({
    List<AiChatMessage>? messages,
    List<AiTaskModel>? tasks,
    List<AiHistoryEntryModel>? history,
    List<CalendarExternalEvent>? externalEvents,
    List<DeviceCalendarInfo>? writableCalendars,
    List<AiLanguageOption>? languages,
    AiUserPreferencesModel? preferences,
    List<String>? quickReplies,
    Map<String, dynamic>? pendingDraft,
    bool clearPendingDraft = false,
    String? missingField,
    bool clearMissingField = false,
    bool? canSkipDraft,
    AiConflictInfo? activeConflict,
    bool clearActiveConflict = false,
    AiPendingConfirmationModel? pendingConfirmation,
    bool clearPendingConfirmation = false,
    bool? isConfirmingAction,
    List<String>? lastRefreshScopes,
    int? refreshNonce,
    int? conversationId,
    bool? isSending,
    bool? isLoadingTasks,
    bool? isLoadingHistory,
    bool? isCalendarSyncing,
    bool? calendarPermissionGranted,
    bool? isListening,
    bool? isSpeaking,
    bool? onDeviceSttActive,
    String? liveTranscript,
    double? soundLevel,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AiAssistantState(
      messages: messages ?? this.messages,
      tasks: tasks ?? this.tasks,
      history: history ?? this.history,
      externalEvents: externalEvents ?? this.externalEvents,
      writableCalendars: writableCalendars ?? this.writableCalendars,
      languages: languages ?? this.languages,
      preferences: preferences ?? this.preferences,
      quickReplies: quickReplies ?? this.quickReplies,
      pendingDraft: clearPendingDraft ? null : (pendingDraft ?? this.pendingDraft),
      missingField: clearMissingField ? null : (missingField ?? this.missingField),
      canSkipDraft: clearPendingDraft ? false : (canSkipDraft ?? this.canSkipDraft),
      activeConflict: clearActiveConflict ? null : (activeConflict ?? this.activeConflict),
      pendingConfirmation: clearPendingConfirmation
          ? null
          : (pendingConfirmation ?? this.pendingConfirmation),
      isConfirmingAction: isConfirmingAction ?? this.isConfirmingAction,
      lastRefreshScopes: lastRefreshScopes ?? this.lastRefreshScopes,
      refreshNonce: refreshNonce ?? this.refreshNonce,
      conversationId: conversationId ?? this.conversationId,
      isSending: isSending ?? this.isSending,
      isLoadingTasks: isLoadingTasks ?? this.isLoadingTasks,
      isLoadingHistory: isLoadingHistory ?? this.isLoadingHistory,
      isCalendarSyncing: isCalendarSyncing ?? this.isCalendarSyncing,
      calendarPermissionGranted:
          calendarPermissionGranted ?? this.calendarPermissionGranted,
      isListening: isListening ?? this.isListening,
      isSpeaking: isSpeaking ?? this.isSpeaking,
      onDeviceSttActive: onDeviceSttActive ?? this.onDeviceSttActive,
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
  final CallAlertBridgeService _callAlerts = CallAlertBridgeService();
  final CalendarConflictService _calendar = CalendarConflictService();

  StreamSubscription<bool>? _speakingSub;
  StreamSubscription<bool>? _onDeviceSub;
  bool _bootstrapped = false;

  /// Smooth normalized (`0.0..1.0`) audio amplitude stream for the 24-bar acoustic waveform.
  Stream<double> get rmsLevelStream => _voice.rmsLevelStream;

  @override
  AiAssistantState build() {
    _speakingSub = _voice.isSpeakingStream.listen((speaking) {
      if (state.isSpeaking != speaking) {
        state = state.copyWith(isSpeaking: speaking);
      }
    });
    _onDeviceSub = _voice.onDeviceSttStream.listen((onDevice) {
      if (state.onDeviceSttActive != onDevice) {
        state = state.copyWith(onDeviceSttActive: onDevice);
      }
    });
    ref.onDispose(() {
      _speakingSub?.cancel();
      _onDeviceSub?.cancel();
      _voice.dispose();
    });
    return const AiAssistantState();
  }

  AiLanguageOption get activeLanguage {
    final code = state.preferences.preferredLanguage;
    return state.languages.firstWhere(
      (l) => l.code.toLowerCase() == code.toLowerCase(),
      orElse: () => AiLanguageOption.byCode(code),
    );
  }

  Future<void> bootstrap() async {
    if (_bootstrapped) {
      await loadTasks();
      return;
    }
    _bootstrapped = true;

    final cached = await _localDb.loadCachedTasks();
    final cachedHistory = await _localDb.loadCachedHistory();
    if (cached.isNotEmpty || cachedHistory.isNotEmpty) {
      state = state.copyWith(
        tasks: cached.isNotEmpty ? cached : state.tasks,
        history: cachedHistory.isNotEmpty ? cachedHistory : state.history,
      );
    }

    unawaited(_voice.ensureSttReady());

    try {
      final results = await Future.wait([
        _api.fetchLanguages(),
        _api.fetchPreferences(),
        _calendar.hasCalendarPermission(),
      ]);
      final langs = results[0] as List<AiLanguageOption>;
      final prefs = results[1] as AiUserPreferencesModel;
      final calPerm = results[2] as bool;
      state = state.copyWith(
        languages: langs,
        preferences: prefs,
        calendarPermissionGranted: calPerm,
      );
      await _callAlerts.scheduleDailyBriefingCall(prefs: prefs);
    } catch (e) {
      debugPrint('AiAssistant bootstrap partial fallback: $e');
    }

    await loadTasks();
  }

  Future<void> startWithContext({
    String? initialPrompt,
    Map<String, dynamic>? initialDraft,
    bool autoPlayBriefing = false,
  }) async {
    await bootstrap();
    if (initialDraft != null && initialDraft.isNotEmpty) {
      state = state.copyWith(
        pendingDraft: Map<String, dynamic>.from(initialDraft),
        canSkipDraft: true,
      );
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
        if ((op.opType == 'UPDATE_STATUS' || op.opType == 'UPDATE') &&
            op.serverId != null) {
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

  Future<void> refreshExternalCalendarEvents({bool requestPermission = false}) async {
    state = state.copyWith(isCalendarSyncing: true);
    try {
      final permitted = requestPermission
          ? await _calendar.requestCalendarPermission()
          : await _calendar.hasCalendarPermission();
      if (!permitted) {
        state = state.copyWith(
          calendarPermissionGranted: false,
          isCalendarSyncing: false,
          externalEvents: const [],
          writableCalendars: const [],
        );
        return;
      }

      final writable = await _calendar
          .getWritableCalendars(requestIfNeeded: false)
          .timeout(const Duration(seconds: 3), onTimeout: () => const []);

      String? targetCalId = state.preferences.selectedCalendarId;
      if ((targetCalId ?? '').trim().isEmpty && writable.isNotEmpty) {
        final primary = writable.first;
        targetCalId = primary.id;
        unawaited(
          updatePreferences(
            state.preferences.copyWith(
              selectedCalendarId: primary.id,
              selectedCalendarName: primary.displayName,
            ),
          ),
        );
      }

      final ext = await _calendar
          .fetchExternalEvents(
            preferredCalendarId: targetCalId,
            requestIfNeeded: false,
          )
          .timeout(const Duration(seconds: 4), onTimeout: () => const []);

      state = state.copyWith(
        calendarPermissionGranted: true,
        writableCalendars: writable,
        externalEvents: ext,
        isCalendarSyncing: false,
      );
    } catch (_) {
      state = state.copyWith(isCalendarSyncing: false);
    }
  }

  /// Selects a target writable calendar in Settings and persists it in PostgreSQL `ai_user_preferences`.
  Future<void> selectTargetCalendar(DeviceCalendarInfo calendar) async {
    await updatePreferences(
      state.preferences.copyWith(
        selectedCalendarId: calendar.id,
        selectedCalendarName: calendar.displayName,
        calendarSyncEnabled: true,
      ),
    );
    await refreshExternalCalendarEvents(requestPermission: false);
  }

  Future<void> loadTasks() async {
    state = state.copyWith(isLoadingTasks: true, clearError: true);
    try {
      await _flushOfflineSyncQueue();
      final tasks = await _api.fetchTasks();
      await _localDb.replaceAllTasks(tasks);
      state = state.copyWith(tasks: tasks, isLoadingTasks: false, clearError: true);
      for (final t in tasks.where((x) => x.status == 'PENDING').take(15)) {
        try {
          await _callAlerts.scheduleTaskCallAlert(task: t, prefs: state.preferences);
        } catch (_) {}
      }
    } catch (e) {
      final cached = await _localDb.loadCachedTasks();
      state = state.copyWith(
        tasks: cached,
        isLoadingTasks: false,
        errorMessage: DioClient.getErrorMessage(e, 'Could not sync AI tasks.'),
      );
    }

    unawaited(refreshExternalCalendarEvents(requestPermission: false));
    unawaited(loadHistory());
  }

  /// Loads cloud audit history from PostgreSQL `ai_task_history` with offline SQLite cache fallback.
  Future<void> loadHistory({String? action, String? search, int limit = 100}) async {
    state = state.copyWith(isLoadingHistory: true);
    try {
      final entries = await _api.fetchHistory(action: action, search: search, limit: limit);
      if ((action == null || action == 'ALL') && (search == null || search.trim().isEmpty)) {
        await _localDb.replaceAllHistory(entries);
      }
      state = state.copyWith(history: entries, isLoadingHistory: false);
    } catch (_) {
      final cached = await _localDb.loadCachedHistory();
      state = state.copyWith(
        history: cached.isNotEmpty ? cached : state.history,
        isLoadingHistory: false,
      );
    }
  }

  /// Reopens a completed task directly from the History audit log (`POST /api/v1/ai/tasks/:id/reopen`).
  Future<bool> reopenTaskById(int taskId) async {
    try {
      final reopened = await _api.reopenTask(taskId);
      final nextList = [
        reopened,
        ...state.tasks.where((t) => t.id != reopened.id),
      ];
      state = state.copyWith(tasks: nextList);
      await _localDb.replaceAllTasks(nextList);
      await _callAlerts.scheduleTaskCallAlert(task: reopened, prefs: state.preferences);
      unawaited(loadHistory());
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Instant zero-latency client-side conflict check for Add/Edit modal & pre-submit guard.
  LocalConflictMatch? checkLiveConflict(
    DateTime proposedStart,
    DateTime proposedEnd, {
    int? excludeTaskId,
  }) {
    return CalendarConflictService.detectConflict(
      proposedStart: proposedStart,
      proposedEnd: proposedEnd,
      existingTasks: state.tasks,
      externalEvents: state.externalEvents,
      excludeTaskId: excludeTaskId,
    );
  }

  /// Creates or edits a schedule task/event manually from the SmartCard AI Hub modal,
  /// with immediate optimistic UI update, SQLite offline queue fallback, reminders,
  /// and automatic device calendar sync for Fixed Events.
  Future<AiTaskModel?> saveManualTask(
    AiTaskModel draftTask, {
    bool isEdit = false,
  }) async {
    final now = DateTime.now();
    AiTaskModel prepared = draftTask.copyWith(
      clientUuid: draftTask.clientUuid ?? 'manual_${now.microsecondsSinceEpoch}',
      createdBy: isEdit ? draftTask.createdBy : 'MANUAL',
    );

    // Sync with device calendar on manual Create/Edit (including removing old event if switched to Todo).
    final existingCalEventId = (prepared.externalCalendarEventId ?? '').trim();
    if (prepared.type == 'FIXED_EVENT' &&
        prepared.startDatetime != null &&
        (state.preferences.calendarSyncEnabled || state.calendarPermissionGranted)) {
      final calEventId = await _calendar.syncEventToDeviceCalendar(
        prepared,
        preferredCalendarId: state.preferences.selectedCalendarId,
      );
      if (calEventId != null && calEventId.isNotEmpty) {
        prepared = prepared.copyWith(
          externalCalendarEventId: calEventId,
          calendarSynced: true,
        );
      }
    } else if (isEdit && prepared.type != 'FIXED_EVENT' && existingCalEventId.isNotEmpty) {
      await _calendar.deleteEvent(
        eventId: existingCalEventId,
        preferredCalendarId: state.preferences.selectedCalendarId,
      );
      prepared = prepared.copyWith(
        externalCalendarEventId: '',
        calendarSynced: false,
      );
    }

    // Optimistic list update + SQLite cache
    final optimisticList = isEdit && prepared.id != null
        ? state.tasks.map((t) => t.id == prepared.id ? prepared : t).toList()
        : [prepared, ...state.tasks];
    state = state.copyWith(tasks: optimisticList, clearError: true);
    await _localDb.replaceAllTasks(optimisticList);
    if (prepared.status != 'COMPLETED') {
      await _callAlerts.scheduleTaskCallAlert(task: prepared, prefs: state.preferences);
    }

    try {
      final saved = (isEdit && prepared.id != null)
          ? await _api.updateTask(prepared.id!, prepared.toJson())
          : await _api.createTask(prepared);

      final syncedList = isEdit && saved.id != null
          ? state.tasks.map((t) => t.id == saved.id ? saved : t).toList()
          : [
              saved,
              ...state.tasks.where(
                (t) => t.id != saved.id && t.clientUuid != prepared.clientUuid,
              ),
            ];
      state = state.copyWith(tasks: syncedList);
      await _localDb.replaceAllTasks(syncedList);
      if (saved.status != 'COMPLETED') {
        await _callAlerts.scheduleTaskCallAlert(task: saved, prefs: state.preferences);
      }
      unawaited(loadHistory());
      return saved;
    } catch (e) {
      await _localDb.enqueueSyncOp(
        opType: (isEdit && prepared.id != null) ? 'UPDATE' : 'UPSERT',
        serverId: prepared.id,
        payload: prepared.toJson(),
      );
      state = state.copyWith(
        errorMessage: 'Saved offline — will sync automatically when connected.',
      );
      return prepared;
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
      onSoundLevel: (normalized) {
        state = state.copyWith(soundLevel: normalized);
      },
      onError: (friendlyError) {
        state = state.copyWith(
          isListening: false,
          liveTranscript: '',
          soundLevel: 0.0,
          errorMessage: friendlyError,
        );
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
      state = state.copyWith(
        isListening: true,
        onDeviceSttActive: _voice.onDeviceSttActive,
      );
    }
  }

  Future<void> stopVoice() async {
    await _voice.stopListening();
    await _voice.stopSpeaking();
    state = state.copyWith(
      isListening: false,
      isSpeaking: false,
      liveTranscript: '',
      soundLevel: 0.0,
    );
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
    if (state.externalEvents.isNotEmpty) {
      return state.externalEvents.take(20).map((e) => e.toBusySlotJson()).toList();
    }
    try {
      final hasPerm = await _calendar.hasCalendarPermission();
      if (!hasPerm && !state.preferences.calendarSyncEnabled) return const [];
      return await _calendar
          .fetchBusySlots(
            preferredCalendarId: state.preferences.selectedCalendarId,
            requestIfNeeded: false,
          )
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
      final effectiveDraft = draftOverride ?? state.pendingDraft;

      // Zero-latency pre-submit client-side conflict check when a concrete non-overridden slot is proposed.
      if (effectiveDraft != null &&
          effectiveDraft['conflict_overridden'] != true &&
          state.activeConflict == null &&
          (effectiveDraft['start_datetime'] ?? '').toString().trim().isNotEmpty) {
        final propStart = DateTime.tryParse(effectiveDraft['start_datetime'].toString())?.toLocal();
        if (propStart != null) {
          final dur = int.tryParse((effectiveDraft['duration_minutes'] ?? '30').toString()) ?? 30;
          final propEnd = DateTime.tryParse((effectiveDraft['end_datetime'] ?? '').toString())
                  ?.toLocal() ??
              propStart.add(Duration(minutes: dur));
          final localClash = checkLiveConflict(
            propStart,
            propEnd,
            excludeTaskId: int.tryParse((effectiveDraft['target_task_id'] ?? '').toString()),
          );
          if (localClash != null && draftOverride != null && inputMode == 'voice') {
            final info = localClash.toAiConflictInfo();
            final spoken = await _api.fetchConflictPrompt(
                  languageCode: state.preferences.preferredLanguage,
                  proposedTitle: effectiveDraft['title']?.toString() ?? 'your event',
                  conflictInfo: info,
                ) ??
                'You already have "${localClash.conflictingTitle}" at that time. Should I move it, keep both, or cancel?';
            state = state.copyWith(
              isSending: false,
              pendingDraft: effectiveDraft,
              activeConflict: info,
              messages: [
                ...state.messages,
                AiChatMessage(
                  isUser: false,
                  text: spoken,
                  timestamp: DateTime.now(),
                  conflictInfo: info,
                ),
              ],
            );
            await _voice.speak(
              text: spoken,
              languageCode: state.preferences.preferredLanguage,
              speechRate: state.preferences.speechRate,
              onCompleted: () => toggleVoiceListening(),
            );
            return;
          }
        }
      }

      final activeConflictJson = state.activeConflict?.hasConflict == true
          ? state.activeConflict!.toJson()
          : null;
      final pendingTitle = effectiveDraft?['title']?.toString();

      final response = await _api.sendTurn(
        text: text,
        inputMode: inputMode,
        languageCode: state.preferences.preferredLanguage,
        conversationId: state.conversationId,
        pendingDraft: effectiveDraft,
        activeConflict: activeConflictJson,
        pendingEventTitle: pendingTitle,
        pendingConfirmationToken: state.pendingConfirmation?.confirmationToken,
        calendarBusySlots: busySlots,
        externalCalendarEvents: busySlots,
      );

      final hasNewConflict =
          response.action == 'RESOLVE_CONFLICT' &&
          response.conflictInfo != null &&
          response.conflictInfo!.hasConflict &&
          response.savedTask == null &&
          response.conflictResolution != 'CANCEL';

      String spokenText = response.spokenReply.isNotEmpty ? response.spokenReply : 'Done.';
      if (hasNewConflict && inputMode == 'voice') {
        final localizedClash = await _api.fetchConflictPrompt(
          languageCode: state.preferences.preferredLanguage,
          proposedTitle: response.draft?['title']?.toString() ?? pendingTitle ?? 'your event',
          conflictInfo: response.conflictInfo!,
        );
        if (localizedClash != null && localizedClash.isNotEmpty) {
          spokenText = localizedClash;
        }
      }

      AiTaskModel? syncedSavedTask = response.savedTask;
      if (syncedSavedTask != null) {
        await _callAlerts.scheduleTaskCallAlert(
          task: syncedSavedTask,
          prefs: state.preferences,
        );

        // Two-way voice Create/Reschedule calendar sync + persist returned external_calendar_event_id back to PostgreSQL!
        if ((state.preferences.calendarSyncEnabled || state.calendarPermissionGranted) &&
            syncedSavedTask.type == 'FIXED_EVENT' &&
            syncedSavedTask.startDatetime != null) {
          final calEventId = await _calendar.syncEventToDeviceCalendar(
            syncedSavedTask,
            preferredCalendarId: state.preferences.selectedCalendarId,
          );
          if (calEventId != null && calEventId.isNotEmpty) {
            syncedSavedTask = syncedSavedTask.copyWith(
              externalCalendarEventId: calEventId,
              calendarSynced: true,
            );
            if (syncedSavedTask.id != null) {
              try {
                syncedSavedTask = await _api.updateTask(syncedSavedTask.id!, {
                  'external_calendar_event_id': calEventId,
                  'calendar_synced': true,
                });
              } catch (_) {}
            }
            unawaited(refreshExternalCalendarEvents(requestPermission: false));
          }
        }
      }

      // Two-way voice Delete calendar sync: remove external calendar event if a task was deleted via voice.
      if (response.action == 'DELETE_TASK' && !response.confirmRequired) {
        final targetId = int.tryParse((response.draft?['target_task_id'] ?? '').toString());
        final deletedMatch = targetId != null
            ? state.tasks.where((t) => t.id == targetId).firstOrNull
            : null;
        if (deletedMatch != null && (deletedMatch.externalCalendarEventId ?? '').trim().isNotEmpty) {
          await _calendar.deleteEvent(
            eventId: deletedMatch.externalCalendarEventId!.trim(),
            preferredCalendarId: state.preferences.selectedCalendarId,
          );
          unawaited(refreshExternalCalendarEvents(requestPermission: false));
        }
        if (deletedMatch?.id != null) {
          await _callAlerts.cancelTaskCallAlert(deletedMatch!.id!);
        }
      }

      final assistantMsg = AiChatMessage(
        isUser: false,
        text: spokenText,
        timestamp: DateTime.now(),
        smartCardAction: response.smartCardAction,
        actionButtons: response.actionButtons,
        conflictInfo: hasNewConflict ? response.conflictInfo : null,
        savedTask: syncedSavedTask,
      );

      final nextTasks = syncedSavedTask != null
          ? [
              syncedSavedTask,
              ...state.tasks.where((t) => t.id != syncedSavedTask!.id),
            ]
          : state.tasks;

      if (syncedSavedTask != null) {
        await _localDb.replaceAllTasks(nextTasks);
        unawaited(loadHistory());
      }

      final shouldClearDraft =
          response.draft == null ||
          response.savedTask != null ||
          response.conflictResolution == 'CANCEL' ||
          response.pendingConfirmation != null;

      final voiceConfirmedData =
          response.action == 'DATA_UPDATE_CONFIRMED' ||
          response.confirmedAction?.isConfirmed == true;
      final voiceCancelledData = response.action == 'DATA_UPDATE_CANCELLED';
      final nextRefreshScopes = voiceConfirmedData
          ? (response.refreshScopes.isNotEmpty
              ? response.refreshScopes
              : (response.confirmedAction?.refreshScopes ?? const ['cards', 'profile']))
          : state.lastRefreshScopes;
      final nextRefreshNonce = voiceConfirmedData ? state.refreshNonce + 1 : state.refreshNonce;

      state = state.copyWith(
        messages: [...state.messages, assistantMsg],
        tasks: nextTasks,
        conversationId: response.conversationId ?? state.conversationId,
        pendingDraft: shouldClearDraft ? null : response.draft,
        clearPendingDraft: shouldClearDraft,
        missingField: shouldClearDraft ? null : response.missingField,
        clearMissingField: shouldClearDraft || response.missingField == null,
        canSkipDraft: shouldClearDraft ? false : response.canSkip,
        activeConflict: hasNewConflict ? response.conflictInfo : null,
        clearActiveConflict: !hasNewConflict,
        pendingConfirmation: response.pendingConfirmation,
        clearPendingConfirmation:
            response.pendingConfirmation == null &&
            (voiceConfirmedData || voiceCancelledData || state.pendingConfirmation != null),
        lastRefreshScopes: nextRefreshScopes,
        refreshNonce: nextRefreshNonce,
        quickReplies: response.quickReplies,
        isSending: false,
      );

      final hasCardStatsAction =
          response.smartCardAction?.type == 'VIEW_CARD_STATS' ||
          response.actionButtons.any((a) => a.type == 'VIEW_CARD_STATS');

      final shouldSpeak =
          inputMode == 'voice' ||
          speakReplyOverride ||
          hasNewConflict ||
          hasCardStatsAction;

      if (shouldSpeak && assistantMsg.text.isNotEmpty) {
        await _voice.speak(
          text: assistantMsg.text,
          languageCode: state.preferences.preferredLanguage,
          speechRate: state.preferences.speechRate,
          onCompleted: () {
            final shouldAutoListenNext =
                (inputMode == 'voice' && hasNewConflict) ||
                (inputMode == 'voice' &&
                    state.preferences.autoListen &&
                    (response.action == 'ASK_FOLLOW_UP' ||
                        response.action == 'RESOLVE_CONFLICT'));
            if (shouldAutoListenNext) {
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

  Future<AiConfirmActionResult?> confirmPendingAction(String decision) async {
    final pending = state.pendingConfirmation;
    if (pending == null || state.isConfirmingAction) return null;

    state = state.copyWith(isConfirmingAction: true, clearError: true);
    try {
      final result = await _api.confirmDataAction(
        confirmationToken: pending.confirmationToken,
        decision: decision,
        languageCode: state.preferences.preferredLanguage,
      );
      final reply = result.spokenReply.trim().isNotEmpty
          ? result.spokenReply.trim()
          : (result.isConfirmed ? 'Changes saved to your SmartCard.' : 'Cancelled.');

      state = state.copyWith(
        isConfirmingAction: false,
        clearPendingConfirmation: true,
        quickReplies: const [],
        lastRefreshScopes: result.isConfirmed
            ? (result.refreshScopes.isNotEmpty ? result.refreshScopes : pending.refreshScopes)
            : state.lastRefreshScopes,
        refreshNonce: result.isConfirmed ? state.refreshNonce + 1 : state.refreshNonce,
        messages: [
          ...state.messages,
          AiChatMessage(isUser: false, text: reply, timestamp: DateTime.now()),
        ],
      );

      unawaited(
        _voice.speak(
          text: reply,
          languageCode: state.preferences.preferredLanguage,
          speechRate: state.preferences.speechRate,
        ),
      );
      return result;
    } catch (e) {
      final msg = DioClient.getErrorMessage(e, 'Could not complete confirmation.');
      state = state.copyWith(
        isConfirmingAction: false,
        clearPendingConfirmation: true,
        errorMessage: msg,
      );
      return null;
    }
  }

  void clearPendingConfirmation() {
    state = state.copyWith(clearPendingConfirmation: true);
  }

  Future<void> savePendingDraftNow() async {
    if (state.pendingDraft == null || state.isSending) return;
    await sendMessage(
      'Save now',
      inputMode: 'text',
      draftOverride: state.pendingDraft,
    );
  }

  void discardPendingDraft({bool appendConfirmation = false}) {
    state = state.copyWith(
      clearPendingDraft: true,
      clearMissingField: true,
      clearActiveConflict: true,
      quickReplies: const [],
      messages: appendConfirmation
          ? [
              ...state.messages,
              AiChatMessage(
                isUser: false,
                text: 'Cancelled. Let me know whenever you want to schedule something else.',
                timestamp: DateTime.now(),
              ),
            ]
          : state.messages,
    );
  }

  Future<void> resolveConflictWithSlot(String slotIso) async {
    final draft = Map<String, dynamic>.from(state.pendingDraft ?? const {});
    draft['start_datetime'] = slotIso;
    draft['conflict_overridden'] = false;
    final dt = DateTime.tryParse(slotIso)?.toLocal();
    final label = dt != null
        ? '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}'
        : slotIso;
    await sendMessage(
      'Move it to $label',
      inputMode: 'text',
      draftOverride: draft,
    );
  }

  Future<void> overrideConflictAndSave() async {
    final draft = Map<String, dynamic>.from(state.pendingDraft ?? const {});
    draft['conflict_overridden'] = true;
    draft['conflict_reason'] = state.activeConflict?.conflictingTitle != null
        ? 'Overrode overlap with ${state.activeConflict!.conflictingTitle}'
        : 'User confirmed conflict override';
    await sendMessage(
      'Keep both and override the conflict.',
      inputMode: 'text',
      draftOverride: draft,
    );
  }

  void cancelPendingDraft() {
    discardPendingDraft(appendConfirmation: true);
  }

  Future<void> selectLanguageQuick(AiLanguageOption lang) async {
    if (state.preferences.preferredLanguage.toLowerCase() == lang.code.toLowerCase()) {
      return;
    }
    await _voice.stopSpeaking();
    await updateLanguage(lang.code);
  }

  Future<void> playDailyBriefing() async {
    state = state.copyWith(isSending: true, clearError: true);
    try {
      final extSlots = state.externalEvents.take(10).map((e) => e.toBusySlotJson()).toList();
      final data = await _api.fetchDailyBriefing(
        languageCode: state.preferences.preferredLanguage,
        externalCalendarEvents: extSlots,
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

  /// Generates a focused incoming call-alert reminder script for [task] (or daily call briefing
  /// when [task] is null) and launches the full-screen native Android [SmartCardCallAlertActivity].
  /// Gracefully falls back to speaking directly via [VoiceIoService] on iOS/Web.
  Future<String?> triggerCallAlertPreview(AiTaskModel? task) async {
    state = state.copyWith(isSending: true, clearError: true);
    final timeLabel = task?.startDatetime != null
        ? DateFormat('h:mm a').format(task!.startDatetime!)
        : DateFormat('h:mm a').format(DateTime.now());
    final langCode = state.preferences.preferredLanguage;
    String script;

    try {
      final data = await _api.fetchCallAlertScript(
        languageCode: langCode,
        focusEventTitle: task?.title,
        focusEventTime: task?.startDatetime != null ? timeLabel : null,
      );
      script = (data['spoken_script'] ?? '').toString().trim();
    } catch (_) {
      script = '';
    }

    if (script.isEmpty) {
      if (task != null) {
        script = langCode.toLowerCase().startsWith('ta')
            ? 'வணக்கம்! உங்கள் சந்திப்பு "${task.title}" $timeLabel மணிக்கு தொடங்குகிறது.'
            : 'Hello! Upcoming SmartCard AI reminder: "${task.title}" starts at $timeLabel.';
      } else {
        script = langCode.toLowerCase().startsWith('ta')
            ? 'வணக்கம்! உங்கள் இன்றைய SmartCard AI அட்டவணை சுருக்கம் தயாராக உள்ளது.'
            : 'Good day! Your SmartCard AI daily voice briefing is ready.';
      }
    }

    state = state.copyWith(isSending: false);

    final launchedNative = await _callAlerts.previewCallAlert(
      alertType: task != null
          ? CallAlertBridgeService.typeEventReminder
          : CallAlertBridgeService.typeDailyBriefing,
      title: task?.title ?? 'Daily Voice Briefing',
      timeLabel: timeLabel,
      script: script,
      languageCode: langCode,
      speechRate: state.preferences.speechRate,
      taskId: task?.id ?? -1,
    );

    if (!launchedNative) {
      await _voice.speak(
        text: script,
        languageCode: langCode,
        speechRate: state.preferences.speechRate,
      );
      return script;
    }
    return null;
  }

  Future<void> toggleTaskCompleted(AiTaskModel task) async {
    if (task.id == null) return;
    final nextStatus = task.status == 'COMPLETED' ? 'PENDING' : 'COMPLETED';
    final optimistic = task.copyWith(status: nextStatus);
    final optimisticList = state.tasks.map((t) => t.id == task.id ? optimistic : t).toList();
    state = state.copyWith(tasks: optimisticList);
    await _localDb.replaceAllTasks(optimisticList);
    if (nextStatus == 'COMPLETED') {
      await _callAlerts.cancelTaskCallAlert(task.id!);
    } else {
      await _callAlerts.scheduleTaskCallAlert(task: optimistic, prefs: state.preferences);
    }
    try {
      final updated = nextStatus == 'PENDING'
          ? await _api.reopenTask(task.id!)
          : await _api.updateTask(task.id!, {'status': nextStatus});
      final nextList = state.tasks.map((t) => t.id == task.id ? updated : t).toList();
      await _localDb.replaceAllTasks(nextList);
      state = state.copyWith(tasks: nextList);
      unawaited(loadHistory());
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
    await _callAlerts.cancelTaskCallAlert(task.id!);
    if ((task.externalCalendarEventId ?? '').trim().isNotEmpty) {
      await _calendar.deleteEvent(
        eventId: task.externalCalendarEventId!.trim(),
        preferredCalendarId: state.preferences.selectedCalendarId,
      );
      unawaited(refreshExternalCalendarEvents(requestPermission: false));
    }
    try {
      await _api.deleteTask(task.id!);
      unawaited(loadHistory());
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
        state = state.copyWith(calendarPermissionGranted: false);
        return false;
      }
      state = state.copyWith(calendarPermissionGranted: true);
      unawaited(refreshExternalCalendarEvents(requestPermission: false));
    }
    await updatePreferences(state.preferences.copyWith(calendarSyncEnabled: enabled));
    return true;
  }

  Future<void> updatePreferences(AiUserPreferencesModel nextPrefs) async {
    state = state.copyWith(preferences: nextPrefs);
    await _callAlerts.scheduleDailyBriefingCall(prefs: nextPrefs);
    try {
      final saved = await _api.savePreferences(nextPrefs);
      state = state.copyWith(preferences: saved);
    } catch (_) {}
  }
}

final aiAssistantViewModelProvider =
    NotifierProvider<AiAssistantViewModel, AiAssistantState>(AiAssistantViewModel.new);
