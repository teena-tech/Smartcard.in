import 'package:smartcard_flutter/core/services/api_config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smartcard_flutter/core/di/app_di.dart';
import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/core/constants/app_fonts.dart';
import 'package:smartcard_flutter/core/utils/card_actions_helper.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/data/models/card_model.dart';
import 'package:smartcard_flutter/core/utils/app_haptics.dart';
import 'package:smartcard_flutter/core/widgets/premium_card_widget.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/presentation/view/widgets/digital_corporate_card_widget.dart';
import 'package:smartcard_flutter/core/widgets/premium_upgrade_dialog.dart';
import 'package:smartcard_flutter/core/utils/card_expansion_route.dart';
import 'package:smartcard_flutter/features/customize_menu_screen/presentation/view/customize_menu_screen.dart';
import 'package:smartcard_flutter/features/home_screen/presentation/view/home_screen.dart';
import 'package:smartcard_flutter/features/manage_cards_screen/presentation/view/select_professions_screen.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/presentation/view/widgets/my_cards_enable_guide_overlay.dart';
import 'package:smartcard_flutter/core/widgets/master_app_bar.dart';
import 'package:smartcard_flutter/core/widgets/global_bottom_nav.dart';
import 'package:smartcard_flutter/features/manage_cards_screen/presentation/view/manage_card_screens.dart' as new_manage_cards;

class SmartCardListScreen extends ConsumerStatefulWidget {
  final bool isTab;
  const SmartCardListScreen({super.key, this.isTab = false});

  /// Resets the first-time MY CARDS guide flag for testing/replaying the 10s coach-mark.
  static Future<void> resetGuideForTesting() =>
      MyCardsEnableGuideOverlay.resetGuideForTesting();

  @override
  ConsumerState<SmartCardListScreen> createState() => _SmartCardListScreenState();
}

class _SmartCardListScreenState extends ConsumerState<SmartCardListScreen> {
  final ScrollController _listScrollController = ScrollController();
  final GlobalKey _guideTargetCardKey = GlobalKey();
  final GlobalKey _guideTargetToggleKey = GlobalKey();

  bool _showEnableGuide = false;
  bool _checkingGuide = false;
  bool _guideDismissedOrChecked = false;
  int? _guideTargetCardKeyValue;
  int? _guideTargetOriginalIndex;

  @override
  void dispose() {
    _listScrollController.dispose();
    super.dispose();
  }

  void _maybeTriggerFirstTimeGuide({
    required bool isVisible,
    required int targetIndex,
    required int targetCardKey,
  }) {
    if (!isVisible ||
        targetIndex < 0 ||
        targetCardKey <= 0 ||
        _showEnableGuide ||
        _checkingGuide ||
        _guideDismissedOrChecked) {
      return;
    }

    _checkingGuide = true;
    MyCardsEnableGuideOverlay.hasSeenGuide().then((seen) {
      if (!mounted) return;
      _checkingGuide = false;
      if (seen) {
        _guideDismissedOrChecked = true;
        return;
      }
      // Verify the screen is still actively visible before consuming the 10s guide.
      final stillVisible = !widget.isTab ||
          ref.read(dashboardViewModelProvider).currentIndex == 2;
      if (!stillVisible) return;

      setState(() {
        _showEnableGuide = true;
        _guideTargetCardKeyValue = targetCardKey;
        _guideTargetOriginalIndex = targetIndex;
      });
    });
  }

  void _handleToggleCardSearch({
    required int cardKey,
    required int originalIndex,
    required bool enabled,
  }) {
    final cardViewModel = ref.read(cardViewModelProvider.notifier);
    final searchVm = ref.read(cardSearchSettingsProvider.notifier);
    searchVm.toggleCardSearch(cardKey, enabled);
    if (enabled && mounted) {
      cardViewModel.setCurrentIndex(originalIndex);
      final existingProfessions =
          ref.read(cardProfessionsProvider).professionsForKey(cardKey);
      SelectProfessionsScreen.open(
        context,
        cardKey: cardKey,
        initialSelected: existingProfessions,
      );
    }
  }

  void _openCardProfileDetail(CardModel card, int index) {
    try {
      final cardViewModel = ref.read(cardViewModelProvider.notifier);
      if (index >= 0) {
        cardViewModel.setCurrentIndex(index);
      }

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => new_manage_cards.ManageCardsScreen(initialCard: card),
        ),
      );
    } catch (e, stack) {
      debugPrint('🚨 Error in _openCardProfileDetail: $e\n$stack');
    }
  }

  Future<void> _handleCreateNewCard() async {
    final authUser = ref.read(authViewModelProvider.notifier).currentUser;
    final cardViewModel = ref.read(cardViewModelProvider.notifier);
    final subscriptionViewModel = ref.read(subscriptionViewModelProvider.notifier);
    final cards = cardViewModel.cards;
    final userId = authUser?.id ?? '';

    if (userId.isNotEmpty && subscriptionViewModel.subscription == null) {
      await subscriptionViewModel.fetchSubscription(userId);
      if (!mounted) return;
    }

    final sub = subscriptionViewModel.subscription;
    bool isPremium = false;
    if (sub != null) {
      final mem = sub.membership.toUpperCase();
      if (sub.isActive || mem == 'PREMIUM' || mem == 'PAID' || mem != 'FREE') {
        isPremium = true;
      }
    } else if (authUser != null && userId.isNotEmpty) {
      // Logged in user fallback
      isPremium = true;
    }

    if (!isPremium && cards.isNotEmpty) {
      PremiumUpgradeDialog.show(context);
    } else {
      cardViewModel.handleAddMoreCard(context, masterProfile: authUser);
    }
  }



  /// Non-Editable Preview Sheet: Shows full interactive card preview without customize controls
  void _showOrganizationNonEditablePreview(BuildContext context, CardModel card) {
    AppHaptics.selection();
    final ws = ref.read(workspaceProvider);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.88,
        ),
        decoration: const BoxDecoration(
          color: Color(0xFF0A1220),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            Container(
              width: 44,
              height: 4,
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            // Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0284C7).withValues(alpha: 0.25),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.remove_red_eye_rounded, color: Color(0xFF38BDF8), size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Organization Card Preview',
                          style: AppFonts.poppins(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          'Non-Editable Visual Identity & Theme',
                          style: AppFonts.poppins(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFF7DD3FC),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white70),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
            ),
            const Divider(color: Colors.white12, height: 1),
            // Content
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
                children: [
                  // Notice
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F1E36),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFF0284C7).withValues(alpha: 0.4)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.lock_rounded, color: Color(0xFF38BDF8), size: 18),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Card styling, theme colors, and layout are centrally locked by ${card.companyName.isNotEmpty ? card.companyName : ws.organizationName} to maintain brand guidelines. Visual modifications are read-only.',
                            style: AppFonts.poppins(
                              fontSize: 11,
                              color: const Color(0xFFBAE6FD),
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Digital Card presentation with flip
                  DigitalCorporateCardWidget(
                    card: card,
                    showLockDetails: true,
                  ),
                ],
              ),
            ),
            // Bottom Action
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF38BDF8),
                        side: const BorderSide(color: Color(0xFF0284C7)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                      icon: const Icon(Icons.open_in_new, size: 16),
                      label: Text('Open Live URL', style: AppFonts.poppins(fontWeight: FontWeight.bold)),
                      onPressed: () async {
                        final uri = Uri.parse(card.qrData);
                        if (await canLaunchUrl(uri)) {
                          await launchUrl(uri, mode: LaunchMode.externalApplication);
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0284C7),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                      onPressed: () => Navigator.pop(ctx),
                      child: Text('Done', style: AppFonts.poppins(fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCardActionButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    BorderRadius? borderRadius,
  }) {
    const actionColor = AppColors.primaryRed;
    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: borderRadius,
          onTap: onTap,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, color: actionColor, size: 15),
                    const SizedBox(width: 5),
                    Text(
                      label,
                      style: AppFonts.poppins(
                        color: actionColor,
                        fontWeight: FontWeight.w500,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionDivider() {
    return Container(
      width: 1,
      height: 18,
      color: const Color(0xFF64748B).withValues(alpha: 0.32),
    );
  }

  Widget _buildSearchEnableToggle({
    required int cardKey,
    required bool isEnabled,
    required ValueChanged<bool> onChanged,
    GlobalKey? switchKey,
  }) {
    return Semantics(
      toggled: isEnabled,
      button: true,
      label: isEnabled
          ? 'Search enabled for this card'
          : 'Enable card for category search',
      child: GestureDetector(
        key: ValueKey<String>('card_search_enable_toggle_$cardKey'),
        behavior: HitTestBehavior.opaque,
        onTap: () {
          AppHaptics.selection();
          onChanged(!isEnabled);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: isEnabled ? 0.54 : 0.42),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isEnabled
                  ? const Color(0xFF4ADE80).withValues(alpha: 0.72)
                  : Colors.white.withValues(alpha: 0.24),
              width: 0.9,
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  isEnabled ? 'Enabled' : 'Enable',
                  style: AppFonts.poppins(
                    color: isEnabled ? const Color(0xFF86EFAC) : Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 6),
                AnimatedContainer(
                  key: switchKey,
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  width: 28,
                  height: 16,
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    color: isEnabled
                        ? const Color(0xFF22C55E)
                        : Colors.white.withValues(alpha: 0.30),
                  ),
                  child: AnimatedAlign(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    alignment:
                        isEnabled ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      width: 12,
                      height: 12,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCreateNewCardBanner() {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: _handleCreateNewCard,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFFE2E6EC),
                Color(0xFFF3F5F8),
                Color(0xFFD9DEE6),
              ],
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: AppColors.primaryRed.withValues(alpha: 0.85),
              width: 1.4,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              SizedBox(
                width: 52,
                height: 52,
                child: Lottie.asset(
                  'assets/lottie/create_card.json',
                  fit: BoxFit.contain,
                  repeat: true,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Create New Card',
                      style: AppFonts.poppins(
                        color: AppColors.primaryRed,
                        fontSize: 17,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Tap to design your new digital business card',
                      style: AppFonts.poppins(
                        color: AppColors.primaryRed.withValues(alpha: 0.78),
                        fontSize: 11.5,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.primaryRed,
                size: 24,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cardViewModel = ref.read(cardViewModelProvider.notifier);
    final cardState = ref.watch(cardViewModelProvider);
    final searchSettings = ref.watch(cardSearchSettingsProvider);
    final sub = ref.watch(subscriptionViewModelProvider).subscription;
    final isUserPremium = sub != null &&
        (sub.isActive || sub.membership.toUpperCase() == 'PREMIUM');
    final allCards = cardState.cards;
    final bool isScreenVisible =
        !widget.isTab || ref.watch(dashboardViewModelProvider).currentIndex == 2;

    // Pick strictly ONE card to attach the first-time guide GlobalKeys onto.
    int resolvedGuideIndex = -1;
    int resolvedGuideCardKey = 0;
    for (int i = 0; i < allCards.length; i++) {
      final c = allCards[i];
      final canEdit = c.isPrimary || isUserPremium;
      final eligible = !c.isSuspended && canEdit && !c.isOrganization;
      if (!eligible) continue;
      if (resolvedGuideIndex == -1 || c.isPrimary) {
        resolvedGuideIndex = i;
        resolvedGuideCardKey = CardSearchSettingsState.keyForCard(c);
        if (c.isPrimary) break;
      }
    }

    if (isScreenVisible && resolvedGuideIndex >= 0 && !_showEnableGuide) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _maybeTriggerFirstTimeGuide(
          isVisible: isScreenVisible,
          targetIndex: resolvedGuideIndex,
          targetCardKey: resolvedGuideCardKey,
        );
      });
    }

    Widget body = Builder(
      builder: (context) => Stack(
        children: [
          Container(
            width: double.infinity,
            height: double.infinity,
            decoration: const BoxDecoration(
              image: DecorationImage(
                image: AssetImage('assets/images/login.png'),
                fit: BoxFit.cover,
              ),
            ),
            child: Column(
              children: [
                // ── Card List View ───────────────────────────────────────
                Expanded(
                  child: allCards.isEmpty
                      ? Padding(
                          padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
                          child: Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.credit_card_off_outlined,
                                size: 72,
                                color: Colors.grey.withValues(alpha: 0.25),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'No Smart Cards Yet',
                                style: AppFonts.poppins(
                                  color: const Color(0xFF1E293B),
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Tap "Create New Card" below to get started.',
                                style: AppFonts.poppins(
                                  color: const Color(0xFF64748B),
                                  fontSize: 14,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                        )
                      : ListView.builder(
                          controller: _listScrollController,
                          padding: EdgeInsets.fromLTRB(
                            16,
                            MediaQuery.paddingOf(context).top + 16,
                            16,
                            MediaQuery.paddingOf(context).bottom + 36,
                          ),
                          itemCount: allCards.length + 1,
                          itemBuilder: (_, index) {
                            // End of list item: Create new card CTA
                            if (index == allCards.length) {
                              return Padding(
                                padding: const EdgeInsets.only(top: 4.0, bottom: 8.0),
                                child: _buildCreateNewCardBanner(),
                              );
                            }

                            final card = allCards[index];
                            final originalIndex = index;
                            final canEditCard = card.isPrimary || isUserPremium;
                            final int cardKey = CardSearchSettingsState.keyForCard(card);
                            final bool isSearchEnabled =
                                searchSettings.preferenceForKey(cardKey).isSearchEnabled;
                            final bool showSearchToggle =
                                !card.isSuspended && canEditCard && !card.isOrganization;
                            final bool isGuideTarget = index == resolvedGuideIndex;

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 20),
                              child: GestureDetector(
                                onTap: () {
                                  _openCardProfileDetail(card, originalIndex >= 0 ? originalIndex : index);
                                },
                                child: Stack(
                                  key: isGuideTarget ? _guideTargetCardKey : null,
                                  alignment: Alignment.center,
                                  children: [
                                    PremiumCardWidget(
                                      card: card,
                                      margin: EdgeInsets.zero,
                                      topLeftAction: showSearchToggle
                                          ? _buildSearchEnableToggle(
                                              cardKey: cardKey,
                                              switchKey: isGuideTarget
                                                  ? _guideTargetToggleKey
                                                  : null,
                                              isEnabled: isSearchEnabled,
                                              onChanged: (enabled) =>
                                                  _handleToggleCardSearch(
                                                cardKey: cardKey,
                                                originalIndex: originalIndex >= 0
                                                    ? originalIndex
                                                    : index,
                                                enabled: enabled,
                                              ),
                                            )
                                          : null,
                                onTap: () {
                                  _openCardProfileDetail(card, originalIndex >= 0 ? originalIndex : index);
                                },
                                onStatusTap: () => CardActionsHelper.confirmAndToggleSuspension(
                                  context,
                                  ref,
                                  card: card,
                                  cardIndex: originalIndex >= 0 ? originalIndex : index,
                                ),
                                bottomActions: (!canEditCard && !card.isOrganization || card.isSuspended)
                                    ? null
                                    : Row(
                                        children: [
                                          _buildCardActionButton(
                                            icon: card.isOrganization
                                                ? Icons.lock_outline_rounded
                                                : Icons.assignment_outlined,
                                            label: 'Details',
                                            borderRadius: const BorderRadius.only(
                                              bottomLeft: Radius.circular(19),
                                            ),
                                            onTap: () {
                                              _openCardProfileDetail(
                                                card,
                                                originalIndex >= 0 ? originalIndex : index,
                                              );
                                            },
                                          ),
                                          _buildActionDivider(),
                                          _buildCardActionButton(
                                            icon: card.isOrganization
                                                ? Icons.visibility_outlined
                                                : Icons.palette_rounded,
                                            label: 'Customize',
                                            onTap: () async {
                                              if (card.isOrganization) {
                                                _showOrganizationNonEditablePreview(context, card);
                                              } else {
                                                cardViewModel.setCurrentIndex(
                                                  originalIndex >= 0 ? originalIndex : index,
                                                );
                                                if (context.mounted) {
                                                  await Navigator.push(
                                                    context,
                                                    CardExpansionPageRoute(
                                                      page: const CustomizeMenuScreen(),
                                                    ),
                                                  );
                                                  if (!context.mounted) return;
                                                  final authVm = ref.read(authViewModelProvider.notifier);
                                                  if (authVm.currentUser?.id != null) {
                                                    final userModel = authVm.currentUser!;
                                                    cardViewModel.fetchCards(
                                                      userModel.id!,
                                                      fallbackName: userModel.displayName,
                                                      fallbackPhone: userModel.phone ?? '',
                                                      fallbackEmail: userModel.email,
                                                    );
                                                  }
                                                }
                                              }
                                            },
                                          ),
                                          _buildActionDivider(),
                                          _buildCardActionButton(
                                            icon: Icons.remove_red_eye_rounded,
                                            label: 'Preview',
                                            borderRadius: const BorderRadius.only(
                                              bottomRight: Radius.circular(19),
                                            ),
                                            onTap: () async {
                                              cardViewModel.setCurrentIndex(
                                                originalIndex >= 0 ? originalIndex : index,
                                              );
                                              ref.read(profileViewModelProvider.notifier).incrementCardViews(
                                                    card.accountUserId.toString(),
                                                  );
                                              String liveLink = card.profileUrl ??
                                                  '${ApiConfig.publicWebBaseUrl}/profile/${card.workProfileId}';
                                              final dbQr = card.qrCode ?? '';
                                              if (dbQr.isNotEmpty) {
                                                try {
                                                  final dbUri = Uri.parse(dbQr);
                                                  final scVal = dbUri.queryParameters['sc'];
                                                  if (scVal != null && scVal.isNotEmpty) {
                                                    liveLink = '${ApiConfig.publicWebBaseUrl}/?sc=$scVal';
                                                  } else if (dbQr.startsWith('http://') ||
                                                      dbQr.startsWith('https://')) {
                                                    liveLink = dbQr;
                                                  }
                                                } catch (_) {}
                                              }
                                              try {
                                                final uri = Uri.parse(liveLink);
                                                if (await canLaunchUrl(uri)) {
                                                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                                                }
                                              } catch (_) {}
                                            },
                                          ),
                                        ],
                                      ),
                              ),

                              // Central Unsuspend Button or Premium Upgrade Badge
                              if (card.isSuspended)
                                UnsuspendCardButton(
                                  onPressed: () => CardActionsHelper.confirmAndToggleSuspension(
                                    context,
                                    ref,
                                    card: card,
                                    cardIndex: originalIndex >= 0 ? originalIndex : index,
                                  ),
                                )
                              else if (!canEditCard && !card.isOrganization)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.85),
                                    borderRadius: BorderRadius.circular(25),
                                    border: Border.all(color: Colors.amber.withValues(alpha: 0.6), width: 1.5),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.lock, color: Colors.amber, size: 18),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Upgrade to Premium to Edit',
                                        style: AppFonts.poppins(
                                          color: Colors.amber,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          if (allCards.isEmpty)
            Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                0,
                16,
                MediaQuery.paddingOf(context).bottom + 36,
              ),
              child: _buildCreateNewCardBanner(),
            ),
        ],
      ),
    ),
          if (_showEnableGuide && isScreenVisible && resolvedGuideIndex >= 0)
            Positioned.fill(
              child: MyCardsEnableGuideOverlay(
                targetCardKey: _guideTargetCardKey,
                targetToggleKey: _guideTargetToggleKey,
                scrollController: _listScrollController,
                onDismissed: () {
                  if (!mounted) return;
                  setState(() {
                    _showEnableGuide = false;
                    _guideDismissedOrChecked = true;
                  });
                },
                onTargetTap: () {
                  final targetKey =
                      _guideTargetCardKeyValue ?? resolvedGuideCardKey;
                  final targetIdx =
                      _guideTargetOriginalIndex ?? resolvedGuideIndex;
                  final currentlyEnabled = searchSettings
                      .preferenceForKey(targetKey)
                      .isSearchEnabled;
                  _handleToggleCardSearch(
                    cardKey: targetKey,
                    originalIndex: targetIdx,
                    enabled: !currentlyEnabled,
                  );
                },
              ),
            ),
        ],
      ),
    );

    if (widget.isTab) return body;

    return Scaffold(
      extendBody: true,
      extendBodyBehindAppBar: true,
      backgroundColor: Colors.transparent,
      appBar: MasterAppBar(
        titleText: 'MY CARDS',
        style: MasterHeaderStyle.gradient,
        onBackTap: () {
          if (Navigator.canPop(context)) {
            Navigator.pop(context);
          } else {
            Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(builder: (_) => const HomeScreen()),
              (route) => false,
            );
          }
        },
      ),
      bottomNavigationBar: const GlobalBottomNav(),
      body: body,
    );
  }
}

class AnimatedHeartbeatIcon extends ConsumerStatefulWidget {
  const AnimatedHeartbeatIcon({super.key});

  @override
  ConsumerState<AnimatedHeartbeatIcon> createState() => _AnimatedHeartbeatIconState();
}

class _AnimatedHeartbeatIconState extends ConsumerState<AnimatedHeartbeatIcon> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..repeat(reverse: true);
    _animation = Tween<double>(begin: 1.0, end: 1.25).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: _animation,
      child: const Icon(
        Icons.workspace_premium,
        size: 24,
        color: Colors.amber,
      ),
    );
  }
}
