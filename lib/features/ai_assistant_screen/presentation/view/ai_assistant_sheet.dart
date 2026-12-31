import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_language_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_turn_response_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/presentation/view/ai_settings_screen.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/presentation/view/ai_tasks_dashboard_screen.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/presentation/view/widgets/conflict_resolution_card.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/presentation/viewmodel/ai_assistant_viewmodel.dart';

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

  @override
  void initState() {
    super.initState();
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

  @override
  void dispose() {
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

  Future<void> _executeSmartCardAction(AiSmartCardAction action) async {
    switch (action.type) {
      case 'SHARE_CARD':
        Navigator.of(context).pop();
        widget.onShareCard?.call();
        return;
      case 'OPEN_QR':
        Navigator.of(context).pop();
        widget.onOpenQr?.call();
        return;
      case 'SEARCH_NEARBY_DIRECTORY':
        final query = (action.searchQuery ?? '').trim();
        final loc = action.locationQuery?.trim();
        Navigator.of(context).pop();
        if (query.isNotEmpty) {
          widget.onSearchNearbyDirectory?.call(query, (loc != null && loc.isNotEmpty) ? loc : null);
        }
        return;
      case 'VIEW_CARD_STATS':
        Navigator.of(context).pop();
        widget.onViewCardStats?.call();
        return;
      case 'CALL_CONTACT':
        if ((action.phone ?? '').trim().isNotEmpty) {
          final uri = Uri(scheme: 'tel', path: action.phone!.trim());
          await launchUrl(uri);
        }
        return;
      case 'WHATSAPP_CONTACT':
        if ((action.phone ?? '').trim().isNotEmpty) {
          final digits = action.phone!.replaceAll(RegExp(r'\D'), '');
          final uri = Uri.parse('https://wa.me/$digits');
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        }
        return;
      default:
        return;
    }
  }

  IconData _iconForSmartCardAction(String type) {
    switch (type) {
      case 'SEARCH_NEARBY_DIRECTORY':
        return Icons.location_searching_rounded;
      case 'VIEW_CARD_STATS':
        return Icons.bar_chart_rounded;
      case 'SHARE_CARD':
        return Icons.share_rounded;
      case 'OPEN_QR':
        return Icons.qr_code_rounded;
      case 'CALL_CONTACT':
        return Icons.call_rounded;
      case 'WHATSAPP_CONTACT':
        return Icons.chat_rounded;
      default:
        return Icons.flash_on;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(aiAssistantViewModelProvider);
    final vm = ref.read(aiAssistantViewModelProvider.notifier);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final activeLang = AiLanguageOption.byCode(state.preferences.preferredLanguage);

    ref.listen<AiAssistantState>(aiAssistantViewModelProvider, (prev, next) {
      if ((prev?.messages.length ?? 0) != next.messages.length) {
        _scrollToBottom();
      }
    });

    return Container(
      height: MediaQuery.of(context).size.height * 0.84,
      padding: EdgeInsets.only(bottom: bottomInset),
      decoration: const BoxDecoration(
        color: Color(0xFFFDF8F8),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          // Drag handle + Top Bar
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 12),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [AppColors.primaryRed, Color(0xFFB71C1C)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              children: [
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                Row(
                  children: [
                    const CircleAvatar(
                      radius: 18,
                      backgroundColor: Colors.white24,
                      child: Icon(Icons.auto_awesome, color: Colors.white, size: 20),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'SmartCard AI Assistant',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          Text(
                            '${activeLang.nativeName} • Voice & Text Secretary',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.85),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Tasks & Schedule',
                      icon: const Icon(Icons.event_note, color: Colors.white, size: 21),
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const AiTasksDashboardScreen()),
                        );
                      },
                    ),
                    IconButton(
                      tooltip: 'Daily Briefing',
                      icon: const Icon(Icons.record_voice_over, color: Colors.white, size: 20),
                      onPressed: () => vm.playDailyBriefing(),
                    ),
                    IconButton(
                      tooltip: 'AI Voice & Briefing Settings',
                      icon: const Icon(Icons.tune_rounded, color: Colors.white, size: 21),
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const AiSettingsScreen()),
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Live Listening Indicator
          if (state.isListening)
            Container(
              width: double.infinity,
              color: AppColors.primaryRed.withValues(alpha: 0.08),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  const Icon(Icons.graphic_eq, color: AppColors.primaryRed, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      state.liveTranscript.isEmpty ? 'Listening...' : state.liveTranscript,
                      style: const TextStyle(
                        color: AppColors.primaryRed,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // Chat Timeline
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              itemCount: state.messages.length + (state.isSending ? 1 : 0),
              itemBuilder: (context, index) {
                if (index >= state.messages.length) {
                  return const Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primaryRed),
                      ),
                    ),
                  );
                }

                final msg = state.messages[index];
                return Align(
                  alignment: msg.isUser ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.84),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: msg.isUser ? AppColors.primaryRed : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: msg.isUser ? null : Border.all(color: Colors.grey.shade200),
                      boxShadow: [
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
                          style: TextStyle(
                            color: msg.isUser ? Colors.white : Colors.black87,
                            fontSize: 13.5,
                            height: 1.35,
                          ),
                        ),
                        if (msg.conflictInfo != null && msg.conflictInfo!.hasConflict)
                          ConflictResolutionCard(
                            conflictInfo: msg.conflictInfo!,
                            isBusy: state.isSending,
                            onPickSlot: (slotIso) => vm.resolveConflictWithSlot(slotIso),
                            onOverrideAnyway: () => vm.overrideConflictAndSave(),
                            onCancel: () => vm.cancelPendingDraft(),
                          ),
                        if (msg.savedTask != null) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.green.shade50,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Colors.green.shade200),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.check_circle, color: Colors.green.shade700, size: 16),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    'Saved: ${msg.savedTask!.title}',
                                    style: TextStyle(
                                      color: Colors.green.shade900,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (msg.smartCardAction != null && msg.smartCardAction!.type != 'NONE') ...[
                          const SizedBox(height: 8),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primaryRed,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                            icon: Icon(_iconForSmartCardAction(msg.smartCardAction!.type), size: 15),
                            label: Text(msg.smartCardAction!.label ?? msg.smartCardAction!.type),
                            onPressed: () => _executeSmartCardAction(msg.smartCardAction!),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),

          // Quick Reply Chips
          if (state.quickReplies.isNotEmpty)
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: state.quickReplies.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, idx) {
                  final chipText = state.quickReplies[idx];
                  return ActionChip(
                    label: Text(chipText, style: const TextStyle(fontSize: 12)),
                    backgroundColor: Colors.white,
                    side: BorderSide(color: AppColors.primaryRed.withValues(alpha: 0.35)),
                    onPressed: () => vm.sendMessage(chipText, inputMode: 'text'),
                  );
                },
              ),
            ),

          // Input Bar + Voice Orb Button
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _textController,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (val) {
                        if (val.trim().isNotEmpty) {
                          _textController.clear();
                          vm.sendMessage(val, inputMode: 'text');
                        }
                      },
                      decoration: InputDecoration(
                        hintText: 'Ask or schedule anything...',
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.grey.shade900,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.send, size: 18),
                    onPressed: () {
                      final val = _textController.text.trim();
                      if (val.isNotEmpty) {
                        _textController.clear();
                        vm.sendMessage(val, inputMode: 'text');
                      }
                    },
                  ),
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: () => vm.toggleVoiceListening(),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: state.isListening ? Colors.red.shade900 : AppColors.primaryRed,
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primaryRed.withValues(alpha: state.isListening ? 0.5 : 0.25),
                            blurRadius: state.isListening ? 14 : 6,
                          ),
                        ],
                      ),
                      child: Icon(
                        state.isListening ? Icons.stop : Icons.mic,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
