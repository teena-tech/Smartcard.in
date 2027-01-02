import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/core/constants/app_fonts.dart';
import 'package:smartcard_flutter/core/di/app_di.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_language_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_turn_response_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/presentation/view/ai_settings_screen.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/presentation/view/ai_tasks_dashboard_screen.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/presentation/view/widgets/acoustic_waveform_bar.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/presentation/view/widgets/ai_action_redirect_card.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/presentation/view/widgets/ai_confirmation_card.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/presentation/view/widgets/conflict_resolution_card.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/presentation/view/widgets/pending_draft_card.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/presentation/viewmodel/ai_assistant_viewmodel.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/services/ai_app_navigator.dart';

class AiAssistantSheet extends ConsumerStatefulWidget {
  final VoidCallback? onShareCard;
  final VoidCallback? onOpenQr;
  final void Function(String query, String? locationQuery)? onSearchNearbyDirectory;
  final VoidCallback? onViewCardStats;
  final String? initialPrompt;
  final Map<String, dynamic>? initialDraft;
  final bool autoPlayBriefing;

  const AiAssistantSheet({
    super.key,
    this.onShareCard,
    this.onOpenQr,
    this.onSearchNearbyDirectory,
    this.onViewCardStats,
    this.initialPrompt,
    this.initialDraft,
    this.autoPlayBriefing = false,
  });

  static Future<void> show(
    BuildContext context, {
    VoidCallback? onShareCard,
    VoidCallback? onOpenQr,
    void Function(String query, String? locationQuery)? onSearchNearbyDirectory,
    VoidCallback? onViewCardStats,
    String? initialPrompt,
    Map<String, dynamic>? initialDraft,
    bool autoPlayBriefing = false,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AiAssistantSheet(
        onShareCard: onShareCard,
        onOpenQr: onOpenQr,
        onSearchNearbyDirectory: onSearchNearbyDirectory,
        onViewCardStats: onViewCardStats,
        initialPrompt: initialPrompt,
        initialDraft: initialDraft,
        autoPlayBriefing: autoPlayBriefing,
      ),
    );
  }

  @override
  ConsumerState<AiAssistantSheet> createState() => _AiAssistantSheetState();
}

class _AiAssistantSheetState extends ConsumerState<AiAssistantSheet> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  bool _hasTypedText = false;

  @override
  void initState() {
    super.initState();
    _textController.addListener(_onTextChanged);
    Future.microtask(() {
      final vm = ref.read(aiAssistantViewModelProvider.notifier);
      if (widget.autoPlayBriefing ||
          (widget.initialPrompt ?? '').trim().isNotEmpty ||
          (widget.initialDraft != null && widget.initialDraft!.isNotEmpty)) {
        vm.startWithContext(
          initialPrompt: widget.initialPrompt,
          initialDraft: widget.initialDraft,
          autoPlayBriefing: widget.autoPlayBriefing,
        );
      } else {
        vm.bootstrap();
      }
    });
  }

  void _onTextChanged() {
    final next = _textController.text.trim().isNotEmpty;
    if (next != _hasTypedText && mounted) {
      setState(() => _hasTypedText = next);
    }
  }

  @override
  void dispose() {
    _textController.removeListener(_onTextChanged);
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _sendTypedText(AiAssistantViewModel vm) {
    final val = _textController.text.trim();
    if (val.isEmpty) return;
    _textController.clear();
    vm.sendMessage(val, inputMode: 'text');
  }

  Future<void> _executeSmartCardAction(AiSmartCardAction action) async {
    await AiAppNavigator.execute(
      context,
      ref,
      action,
      popSheetFirst: true,
      onShareCard: widget.onShareCard,
      onOpenQr: widget.onOpenQr,
      onSearchNearbyDirectory: widget.onSearchNearbyDirectory,
      onViewCardStats: widget.onViewCardStats,
    );
  }

  Future<void> _refreshSmartCardAppState(List<String> scopes) async {
    final normalized = scopes.map((s) => s.toLowerCase()).toSet();
    final user = ref.read(authViewModelProvider.notifier).currentUser;
    final userId = (user?.id ?? '').trim();
    final futures = <Future<void>>[];

    if (userId.isNotEmpty &&
        (normalized.contains('cards') ||
            normalized.contains('theme') ||
            normalized.contains('directory'))) {
      futures.add(
        ref.read(cardViewModelProvider.notifier).fetchCards(
              userId,
              fallbackName: user?.displayName,
              fallbackPhone: user?.phone ?? '',
              fallbackEmail: user?.email,
            ),
      );
      ref.read(dashboardViewModelProvider.notifier).refresh();
    }
    if (userId.isNotEmpty && normalized.contains('profile')) {
      futures.add(ref.read(profileViewModelProvider.notifier).loadProfile(userId));
    }
    if (normalized.contains('contacts')) {
      futures.add(ref.read(contactViewModelProvider.notifier).loadContactsFromBackend());
      futures.add(ref.read(groupNotifierProvider.notifier).loadGroups());
    }
    if (futures.isNotEmpty) {
      await Future.wait(futures.map((f) => f.catchError((_) {})));
    }
    if (mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          backgroundColor: AppColors.callGreen,
          behavior: SnackBarBehavior.floating,
          content: Text(
            'SmartCard updated & synced live!',
            style: AppFonts.poppins(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12.5),
          ),
        ),
      );
    }
  }

  String _statusSubtitle(AiAssistantState state, AiLanguageOption activeLang) {
    if (state.isListening) return 'Listening in ${activeLang.nativeName}…';
    if (state.isSending || state.isConfirmingAction) return 'Analyzing details…';
    if (state.isSpeaking) return 'Speaking in ${activeLang.nativeName}…';
    if (state.pendingConfirmation != null) {
      return 'Review changes & tap Confirm to save';
    }
    if (state.activeConflict?.hasConflict == true) {
      return 'Conflict detected • Say a time or pick below';
    }
    if (state.pendingDraft != null) {
      return 'Capturing details • Answer or tap Save Now';
    }
    return 'Ready • ${activeLang.englishName}';
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(aiAssistantViewModelProvider);
    final vm = ref.read(aiAssistantViewModelProvider.notifier);
    final themeState = ref.watch(themeViewModelProvider);
    final colors = themeState.colors;
    final themeMode = themeState.themeMode;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final activeLang = vm.activeLanguage;

    ref.listen<AiAssistantState>(aiAssistantViewModelProvider, (prev, next) {
      if ((prev?.messages.length ?? 0) != next.messages.length) {
        _scrollToBottom();
      }
      if ((prev?.refreshNonce ?? 0) != next.refreshNonce && next.refreshNonce > 0) {
        _refreshSmartCardAppState(next.lastRefreshScopes);
      }
    });

    return PopScope(
      onPopInvokedWithResult: (_, _) {
        vm.stopVoice();
      },
      child: Container(
        height: MediaQuery.of(context).size.height * 0.88,
        padding: EdgeInsets.only(bottom: bottomInset),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [colors.backgroundStart, colors.backgroundEnd],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: themeMode == AppThemeMode.black
              ? Border(top: BorderSide(color: colors.border, width: 1.2))
              : null,
        ),
        child: Column(
          children: [
            // 1. SmartCard Crimson / Dark Header with Local/Cloud STT Badge & Live Status
            _buildHeader(context, state, vm, colors, themeMode, activeLang),

            // 2. Horizontal 10-Language Quick Switcher Strip
            _buildLanguageStrip(state, vm, colors, activeLang),

            // 3. Before -> After Data Mutation Confirmation Preview Card (ZERO silent DB writes)
            if (state.pendingConfirmation != null)
              AiConfirmationCard(
                confirmation: state.pendingConfirmation!,
                colors: colors,
                isBusy: state.isConfirmingAction,
                onConfirm: () => vm.confirmPendingAction('CONFIRM'),
                onCancel: () => vm.confirmPendingAction('CANCEL'),
                onEditManually: state.pendingConfirmation!.fallbackAction != null
                    ? () {
                        final fallback = state.pendingConfirmation!.fallbackAction!;
                        vm.clearPendingConfirmation();
                        _executeSmartCardAction(fallback);
                      }
                    : null,
              ),

            // 4. Active Conflict Resolution Card (Pinned — Voice + Tap controls)
            if (state.pendingConfirmation == null && state.activeConflict?.hasConflict == true)
              ConflictResolutionCard(
                conflictInfo: state.activeConflict!,
                proposedTitle: state.pendingDraft?['title']?.toString(),
                colors: colors,
                isBusy: state.isSending,
                onPickSlot: (slotIso) => vm.resolveConflictWithSlot(slotIso),
                onOverrideAnyway: () => vm.overrideConflictAndSave(),
                onCancel: () => vm.cancelPendingDraft(),
              ),

            // 5. Live Executive Pending Draft Preview Card (when capturing multi-turn details)
            if (state.pendingConfirmation == null &&
                state.pendingDraft != null &&
                state.activeConflict?.hasConflict != true)
              PendingDraftCard(
                draft: state.pendingDraft!,
                missingField: state.missingField,
                canSkip: state.canSkipDraft,
                isBusy: state.isSending,
                colors: colors,
                onSaveNow: () => vm.savePendingDraftNow(),
                onDiscard: () => vm.discardPendingDraft(),
              ),

            // 5. Chat Timeline OR Localized Sample Prompt Cards
            Expanded(
              child: state.messages.isEmpty
                  ? _buildEmptySamplePrompts(activeLang, colors, vm)
                  : _buildChatTimeline(state, colors),
            ),

            // 6. Contextual 1-Tap Quick Reply Chips
            if (state.quickReplies.isNotEmpty && !state.isSending)
              _buildQuickReplyChips(state, vm, colors),

            // 7. Live 24-Bar Acoustic Waveform & Partial Transcript / Thinking Banner
            if (state.isListening || state.isSending)
              _buildLiveVoiceOrThinkingCard(state, vm, colors, activeLang),

            // 8. Error Banner
            if (state.errorMessage != null && state.errorMessage!.trim().isNotEmpty)
              _buildErrorBanner(state.errorMessage!, colors),

            // 9. SmartCard Input Bar + Glowing Red Voice Mic Orb
            _buildComposerBar(state, vm, colors, activeLang),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    AiAssistantState state,
    AiAssistantViewModel vm,
    AppColors colors,
    AppThemeMode themeMode,
    AiLanguageOption activeLang,
  ) {
    final isLight = themeMode == AppThemeMode.light;
    final headerTextColor = Colors.white;
    final headerSubColor = isLight
        ? Colors.white.withValues(alpha: 0.9)
        : colors.muted;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 12),
      decoration: BoxDecoration(
        gradient: isLight
            ? const LinearGradient(
                colors: [AppColors.primaryRed, AppColors.primaryDark],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : null,
        color: isLight ? null : colors.menuBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: isLight
            ? null
            : Border(bottom: BorderSide(color: colors.border.withValues(alpha: 0.7))),
      ),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: isLight ? 0.45 : 0.25),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: isLight
                      ? LinearGradient(
                          colors: [
                            Colors.white.withValues(alpha: 0.28),
                            Colors.white.withValues(alpha: 0.12),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        )
                      : AppColors.primaryGradient,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: isLight ? 0.35 : 0.18),
                  ),
                ),
                child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            'Bheem AI',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppFonts.poppins(
                              color: headerTextColor,
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        const SizedBox(width: 7),
                        _buildSttModeBadge(state.onDeviceSttActive, isLight),
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(
                      _statusSubtitle(state, activeLang),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.poppins(
                        color: headerSubColor,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Tasks & Schedule',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.event_note_rounded, color: headerTextColor, size: 20),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const AiTasksDashboardScreen()),
                  );
                },
              ),
              IconButton(
                tooltip: state.isSpeaking ? 'Stop Voice' : 'Daily Briefing',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  state.isSpeaking
                      ? Icons.volume_off_rounded
                      : Icons.record_voice_over_rounded,
                  color: state.isSpeaking ? const Color(0xFFFDE68A) : headerTextColor,
                  size: 20,
                ),
                onPressed: () {
                  if (state.isSpeaking) {
                    vm.stopVoice();
                  } else {
                    vm.playDailyBriefing();
                  }
                },
              ),
              IconButton(
                tooltip: 'AI Voice & Briefing Settings',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.tune_rounded, color: headerTextColor, size: 20),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const AiSettingsScreen()),
                  );
                },
              ),
              IconButton(
                tooltip: 'Close',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.close_rounded, color: headerTextColor, size: 20),
                onPressed: () {
                  vm.stopVoice();
                  Navigator.of(context).pop();
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSttModeBadge(bool onDevice, bool onCrimsonHeader) {
    final bg = onDevice
        ? (onCrimsonHeader
            ? Colors.white.withValues(alpha: 0.22)
            : AppColors.callGreen.withValues(alpha: 0.22))
        : Colors.white.withValues(alpha: onCrimsonHeader ? 0.14 : 0.12);
    final fg = onDevice
        ? (onCrimsonHeader ? Colors.white : const Color(0xFF6EE7B7))
        : Colors.white.withValues(alpha: 0.9);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: fg.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            onDevice ? Icons.bolt_rounded : Icons.cloud_queue_rounded,
            color: fg,
            size: 11,
          ),
          const SizedBox(width: 3),
          Text(
            onDevice ? 'Local STT' : 'Cloud STT',
            style: AppFonts.poppins(
              color: fg,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLanguageStrip(
    AiAssistantState state,
    AiAssistantViewModel vm,
    AppColors colors,
    AiLanguageOption activeLang,
  ) {
    final langs = state.languages.isNotEmpty ? state.languages : AiLanguageOption.defaults;
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: colors.isDark ? colors.section : colors.card.withValues(alpha: 0.85),
        border: Border(
          bottom: BorderSide(color: colors.border.withValues(alpha: 0.6)),
        ),
      ),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        itemCount: langs.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, idx) {
          final lang = langs[idx];
          final selected = lang.code.toLowerCase() == activeLang.code.toLowerCase();
          return Material(
            color: selected ? AppColors.primaryRed : colors.panel,
            borderRadius: BorderRadius.circular(999),
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () => vm.selectLanguageQuick(lang),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 13),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: selected
                        ? AppColors.primaryRed
                        : colors.border.withValues(alpha: 0.7),
                  ),
                ),
                child: Text(
                  lang.nativeName,
                  style: AppFonts.poppins(
                    color: selected ? Colors.white : colors.text,
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildEmptySamplePrompts(
    AiLanguageOption activeLang,
    AppColors colors,
    AiAssistantViewModel vm,
  ) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      children: [
        // Greeting Card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: colors.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: colors.accentSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.assistant_rounded,
                  color: AppColors.primaryRed,
                  size: 19,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  activeLang.greeting,
                  style: AppFonts.poppins(
                    color: colors.text,
                    fontSize: 13.5,
                    height: 1.4,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Try saying in ${activeLang.nativeName}:',
          style: AppFonts.poppins(
            color: colors.muted,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        ...activeLang.samplePrompts.map((prompt) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: colors.card,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => vm.sendMessage(prompt, inputMode: 'text'),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: colors.border),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.mic_none_rounded,
                        color: AppColors.primaryRed,
                        size: 18,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '“$prompt”',
                          style: AppFonts.poppins(
                            color: colors.text,
                            fontSize: 13,
                            height: 1.35,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.arrow_forward_ios_rounded,
                        color: colors.muted,
                        size: 13,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildChatTimeline(AiAssistantState state, AppColors colors) {
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      itemCount: state.messages.length,
      itemBuilder: (context, index) {
        final msg = state.messages[index];
        return Align(
          alignment: msg.isUser ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            margin: const EdgeInsets.only(bottom: 10),
            constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.84,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: msg.isUser ? AppColors.primaryRed : colors.card,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(18),
                topRight: const Radius.circular(18),
                bottomLeft: Radius.circular(msg.isUser ? 18 : 4),
                bottomRight: Radius.circular(msg.isUser ? 4 : 18),
              ),
              border: msg.isUser ? null : Border.all(color: colors.border),
              boxShadow: colors.isDark
                  ? null
                  : [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  msg.text,
                  style: AppFonts.poppins(
                    color: msg.isUser ? Colors.white : colors.text,
                    fontSize: 13.5,
                    height: 1.4,
                  ),
                ),
                if (msg.savedTask != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: AppColors.callGreen.withValues(
                        alpha: colors.isDark ? 0.18 : 0.1,
                      ),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppColors.callGreen.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.check_circle_rounded,
                          color: AppColors.callGreen,
                          size: 16,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Saved: ${msg.savedTask!.title}',
                            style: AppFonts.poppins(
                              color: colors.isDark
                                  ? const Color(0xFF6EE7B7)
                                  : const Color(0xFF065F46),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (msg.effectiveActionButtons.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  ...msg.effectiveActionButtons.map(
                    (act) => Padding(
                      padding: const EdgeInsets.only(bottom: 7),
                      child: AiActionRedirectCard(
                        action: act,
                        colors: colors,
                        onTap: () => _executeSmartCardAction(act),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildQuickReplyChips(
    AiAssistantState state,
    AiAssistantViewModel vm,
    AppColors colors,
  ) {
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        itemCount: state.quickReplies.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, idx) {
          final chipText = state.quickReplies[idx];
          return ActionChip(
            label: Text(
              chipText,
              style: AppFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: colors.text,
              ),
            ),
            backgroundColor: colors.card,
            side: BorderSide(
              color: AppColors.primaryRed.withValues(alpha: colors.isDark ? 0.55 : 0.4),
            ),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
            onPressed: () => vm.sendMessage(chipText, inputMode: 'text'),
          );
        },
      ),
    );
  }

  Widget _buildLiveVoiceOrThinkingCard(
    AiAssistantState state,
    AiAssistantViewModel vm,
    AppColors colors,
    AiLanguageOption activeLang,
  ) {
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 6, 14, 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: colors.accentSoft,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.primaryRed.withValues(alpha: 0.35),
        ),
      ),
      child: state.isListening
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AcousticWaveformBar(
                  rmsStream: vm.rmsLevelStream,
                  fallbackLevel: state.soundLevel,
                  height: 36,
                  barCount: 24,
                ),
                const SizedBox(height: 8),
                Text(
                  state.liveTranscript.trim().isEmpty
                      ? 'Speak naturally in ${activeLang.nativeName}…'
                      : state.liveTranscript.trim(),
                  textAlign: TextAlign.center,
                  style: AppFonts.poppins(
                    color: colors.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: AppColors.primaryRed,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'Bheem AI is analyzing…',
                  style: AppFonts.poppins(
                    color: colors.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildErrorBanner(String error, AppColors colors) {
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 4, 14, 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.deleteRed.withValues(alpha: colors.isDark ? 0.2 : 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.deleteRed.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: AppColors.deleteRed, size: 17),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              error,
              style: AppFonts.poppins(
                color: colors.isDark ? colors.danger : const Color(0xFF991B1B),
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildComposerBar(
    AiAssistantState state,
    AiAssistantViewModel vm,
    AppColors colors,
    AiLanguageOption activeLang,
  ) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        decoration: BoxDecoration(
          color: colors.isDark ? colors.section : colors.card,
          border: Border(
            top: BorderSide(color: colors.border.withValues(alpha: 0.65)),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _textController,
                style: AppFonts.poppins(color: colors.text, fontSize: 13.5),
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _sendTypedText(vm),
                decoration: InputDecoration(
                  hintText: 'Type or speak (${activeLang.shortChip})…',
                  hintStyle: AppFonts.poppins(color: colors.muted, fontSize: 13),
                  filled: true,
                  fillColor: colors.panel,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide(color: colors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide(color: colors.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: const BorderSide(color: AppColors.primaryRed, width: 1.6),
                  ),
                  suffixIcon: _hasTypedText
                      ? IconButton(
                          tooltip: 'Send',
                          icon: const Icon(
                            Icons.send_rounded,
                            color: AppColors.primaryRed,
                            size: 20,
                          ),
                          onPressed: state.isSending ? null : () => _sendTypedText(vm),
                        )
                      : null,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Semantics(
              button: true,
              label: state.isListening ? 'Stop voice listening' : 'Start voice listening',
              child: GestureDetector(
                onTap: () => vm.toggleVoiceListening(),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: state.isListening
                        ? const LinearGradient(
                            colors: [AppColors.primaryDark, AppColors.primaryRed],
                          )
                        : AppColors.primaryGradient,
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primaryRed.withValues(
                          alpha: state.isListening ? 0.55 : 0.28,
                        ),
                        blurRadius: state.isListening ? 16 : 8,
                        spreadRadius: state.isListening ? 2 : 0,
                      ),
                    ],
                  ),
                  child: Icon(
                    state.isListening ? Icons.stop_rounded : Icons.mic_rounded,
                    color: Colors.white,
                    size: 26,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
