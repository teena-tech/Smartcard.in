import 'package:smartcard_flutter/core/services/api_config.dart';
import 'package:smartcard_flutter/core/services/location_helper.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/presentation/view/ai_assistant_sheet.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/presentation/view/ai_hub_screen.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/services/reminder_notification_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smartcard_flutter/core/di/app_di.dart';
import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:smartcard_flutter/core/constants/app_fonts.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/core/utils/card_actions_helper.dart';
import 'package:smartcard_flutter/core/utils/permission_helper.dart';
import 'package:smartcard_flutter/core/widgets/global_bottom_nav.dart';
import 'package:smartcard_flutter/core/widgets/master_app_bar.dart';
import 'package:smartcard_flutter/core/widgets/premium_card_widget.dart';
import 'package:smartcard_flutter/core/widgets/profile_menu_bottom_sheet.dart';
import 'package:smartcard_flutter/core/widgets/lottie_loader.dart';
import 'package:smartcard_flutter/features/contacts_screen/presentation/view/widgets/nearby_directory_view.dart';
import 'package:smartcard_flutter/features/contacts_screen/presentation/view/widgets/sticky_location_header.dart';
import 'package:smartcard_flutter/features/home_screen/presentation/view/widgets/recent_activity_list.dart';
import 'package:smartcard_flutter/features/home_screen/presentation/view/widgets/recent_messages_list.dart';
import 'package:smartcard_flutter/features/home_screen/presentation/view/widgets/statistics_grid.dart';
import 'package:smartcard_flutter/features/smart_scanner_screen/presentation/view/smart_scanner_screen.dart';
import 'package:smartcard_flutter/features/profile_screen/presentation/view/profile_screen.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/presentation/view/smart_card_list_screen.dart';
import 'package:smartcard_flutter/features/manage_cards_screen/presentation/view/manage_card_screens.dart' as new_manage_cards;
import 'package:smartcard_flutter/features/my_cards_screen/presentation/view/mycards.dart' as my_cards_list;
import 'package:smartcard_flutter/features/contacts_screen/presentation/view/contacts_screen.dart';
import 'package:smartcard_flutter/features/messages_screen/presentation/view/messages_screen.dart';
import 'package:smartcard_flutter/features/support_screen/presentation/view/support_screen.dart';
import 'package:smartcard_flutter/features/support_chat_screen/presentation/view/support_chat_screen.dart';
import 'package:smartcard_flutter/features/settings_screen/presentation/view/settings_screen.dart';
import 'package:smartcard_flutter/features/about_screen/presentation/view/about_screen.dart';
import 'package:smartcard_flutter/core/utils/responsive.dart';
import 'package:smartcard_flutter/core/widgets/carousel_dot_indicator.dart';
import 'package:smartcard_flutter/features/home_screen/presentation/view/widgets/auto_loop_carousel.dart';
import 'package:smartcard_flutter/core/widgets/premium_upgrade_dialog.dart';
import 'package:share_plus/share_plus.dart';

import 'package:smartcard_flutter/core/services/reactive_contact_sync_service.dart';
import 'package:smartcard_flutter/core/services/app_update_service.dart';
import 'package:smartcard_flutter/core/services/dio_client.dart';

class HomeScreen extends ConsumerStatefulWidget {
  final int initialIndex;
  const HomeScreen({super.key, this.initialIndex = 0});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> with WidgetsBindingObserver {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  StreamSubscription<String>? _aiNotificationTapSub;

  Future<void> _openAiAssistantSheet({bool autoPlayBriefing = false}) async {
    if (!mounted) return;
    await AiAssistantSheet.show(
      context,
      autoPlayBriefing: autoPlayBriefing,
      onShareCard: () => ref.read(dashboardViewModelProvider.notifier).setIndex(9),
      onOpenQr: () => ref.read(dashboardViewModelProvider.notifier).setIndex(2),
      onViewCardStats: () => ref.read(dashboardViewModelProvider.notifier).setIndex(2),
      onSearchNearbyDirectory: (query, locationQuery) async {
        ref.read(dashboardViewModelProvider.notifier).setIndex(0);
        final nearbyVm = ref.read(nearbyDirectoryViewModelProvider.notifier);
        final locText = (locationQuery ?? '').trim();
        if (locText.isNotEmpty) {
          try {
            final results = await LocationHelper.searchLocationsByGeocoding(locText);
            if (results.isNotEmpty) {
              final first = results.first;
              nearbyVm.setSelectedLocation(
                BusinessLocationData(
                  latitude: first.latitude,
                  longitude: first.longitude,
                  address: first.address.isNotEmpty ? first.address : locText,
                  businessName: first.name.isNotEmpty ? first.name : locText,
                ),
              );
            }
          } catch (e) {
            debugPrint('AI nearby geocode skipped for "$locText": $e');
          }
        }
        nearbyVm.setSearchQuery(query.trim());
      },
    );
  }

  void _handleAiNotificationPayload(String? payload) {
    if (!mounted || payload == null) return;
    if (payload == ReminderNotificationService.dailyBriefingPayload) {
      _openAiAssistantSheet(autoPlayBriefing: true);
    }
  }

  // ignore: unused_element
  Future<void> _handleCreateNewCard() async {
    final authUser = ref.read(authViewModelProvider.notifier).currentUser;
    final cardVm = ref.read(cardViewModelProvider.notifier);
    final subVm = ref.read(subscriptionViewModelProvider.notifier);
    final userId = authUser?.id ?? '';

    if (userId.isNotEmpty && subVm.subscription == null) {
      await subVm.fetchSubscription(userId);
      if (!mounted) return;
    }

    final sub = subVm.subscription;
    bool isPremium = false;
    if (sub != null) {
      final mem = sub.membership.toUpperCase();
      if (sub.isActive || mem == 'PREMIUM' || mem == 'PAID' || mem != 'FREE') {
        isPremium = true;
      }
    } else if (authUser != null && userId.isNotEmpty) {
      isPremium = true;
    }

    if (!isPremium && cardVm.cards.isNotEmpty) {
      PremiumUpgradeDialog.show(context);
    } else {
      cardVm.handleAddMoreCard(context, masterProfile: authUser);
    }
  }

  Future<void> _checkForAppUpdate({bool forceCheck = false}) async {
    if (!mounted) return;
    try {
      await AppUpdateService.checkAndShowUpdateDialog(context, forceCheck: forceCheck);
    } catch (e) {
      debugPrint('HomeScreen _checkForAppUpdate error: $e');
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.initialIndex != 0) {
        ref.read(dashboardViewModelProvider.notifier).setIndex(widget.initialIndex);
      }

      final authViewModel = ref.read(authViewModelProvider.notifier);
      final user = authViewModel.currentUser;
      final userId = user?.id;
      if (!authViewModel.isAuthenticated || userId == null || userId.trim().isEmpty) {
        DioClient.triggerSessionExpiredRedirect();
        return;
      }
      ref.read(appLoadingProvider.notifier).run(() => Future.wait([
        ref.read(cardViewModelProvider.notifier).fetchCards(
          userId,
          fallbackName: user?.displayName,
          fallbackPhone: user?.phone ?? '',
          fallbackEmail: user?.email,
        ),
        ref.read(profileViewModelProvider.notifier).loadProfile(userId),
        ref.read(subscriptionViewModelProvider.notifier).fetchSubscription(userId),
        ref.read(contactViewModelProvider.notifier).loadContactsFromBackend(),
        ref.read(messageViewModelProvider.notifier).loadMessages(),
      ]));

      try {
        ReactiveContactSyncService().initialize(
          contactNotifier: ref.read(contactNotifierProvider.notifier),
          contactViewModel: ref.read(contactViewModelProvider.notifier),
          dashboardViewModel: ref.read(dashboardViewModelProvider.notifier),
        );
      } catch (e) {
        debugPrint('ReactiveContactSyncService init error: $e');
      }
      _checkForAppUpdate();

      // Wire scheduled Daily Morning Voice Briefing notification taps & cold-start launches
      final reminderService = ReminderNotificationService();
      reminderService.ensureInitialized().then((_) {
        if (!mounted) return;
        _aiNotificationTapSub?.cancel();
        _aiNotificationTapSub = reminderService.onNotificationTap.listen(_handleAiNotificationPayload);
        final pendingPayload = reminderService.consumePendingLaunchPayload();
        if (pendingPayload != null) {
          _handleAiNotificationPayload(pendingPayload);
        }
      });
    });
  }

  @override
  void dispose() {
    _aiNotificationTapSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      try {
        ReactiveContactSyncService().handleDatabaseChange(
          contactNotifier: ref.read(contactNotifierProvider.notifier),
          contactViewModel: ref.read(contactViewModelProvider.notifier),
          dashboardViewModel: ref.read(dashboardViewModelProvider.notifier),
        );
      } catch (e) {
        debugPrint('AppLifecycle sync error: $e');
      }
      _checkForAppUpdate();
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeViewModel = ref.watch(themeViewModelProvider);
    final colors = themeViewModel.colors;
    final dashboardViewModel = ref.watch(dashboardViewModelProvider);

    final List<Widget> pages = [
      HomeDashboardBody(
        onProfileTap: () => ProfileMenuBottomSheet.show(context),
        onScanTap: () => ref.read(dashboardViewModelProvider.notifier).setIndex(1),
        onShareTap: () async {
          final cardVm = ref.read(cardViewModelProvider.notifier);
          final profileVm = ref.read(profileViewModelProvider.notifier);
          final currentCard = cardVm.currentCard;
          final targetUserId = profileVm.user?.id ?? currentCard?.accountUserId.toString() ?? '';
          if (currentCard != null) {
            final url = currentCard.qrData.isNotEmpty ? currentCard.qrData : '${ApiConfig.publicWebBaseUrl}/profile/${currentCard.userId}';
            await SharePlus.instance.share(ShareParams(text: url));
            profileVm.incrementShareCount(targetUserId);
          } else if (cardVm.cards.isNotEmpty) {
            final card = cardVm.cards.first;
            final url = card.qrData.isNotEmpty ? card.qrData : '${ApiConfig.publicWebBaseUrl}/profile/${card.userId}';
            await SharePlus.instance.share(ShareParams(text: url));
            profileVm.incrementShareCount(targetUserId);
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('No card available to share.')),
            );
          }
        },
        isActive: dashboardViewModel.currentIndex == 0,
      ),
      const SmartScannerScreen(),
      const SmartCardListScreen(isTab: true),
      const ProfileBody(),
      const ContactsScreen(),
      const MessagesScreen(),
      const SupportScreen(),
      const SettingsScreen(),
      const AboutScreen(),
      const my_cards_list.MyCardsScreen(isStandalone: false),
      const new_manage_cards.ManageCardsScreen(isTab: true),
    ];

    return PopScope(
      canPop: dashboardViewModel.currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && dashboardViewModel.currentIndex != 0) {
          ref.read(dashboardViewModelProvider.notifier).setIndex(0);
        }
      },
      child: Scaffold(
        key: _scaffoldKey,
        extendBody: true,
        extendBodyBehindAppBar: true,
        backgroundColor: dashboardViewModel.currentIndex == 1
            ? Colors.black
            : colors.backgroundStart,
        // Dynamic AppBar based on selected tab
        appBar: MasterAppBar(
          titleText: _getTitle(dashboardViewModel.currentIndex),
          style: MasterHeaderStyle.gradient,
          showBackButton: false,
          showThemeToggle: false,
          onProfileTap: () => ProfileMenuBottomSheet.show(context),
        ),
        body: IndexedStack(
          index: dashboardViewModel.currentIndex,
          children: pages,
        ),
        floatingActionButton: (dashboardViewModel.currentIndex == 0 || dashboardViewModel.currentIndex == 4)
            ? Padding(
                padding: const EdgeInsets.only(bottom: 72),
                child: FloatingActionButton.extended(
                  heroTag: 'scard_ai_assistant_fab',
                  backgroundColor: AppColors.primaryRed,
                  foregroundColor: Colors.white,
                  icon: const Icon(Icons.mic_none_rounded),
                  label: const Text('AI Assistant', style: TextStyle(fontWeight: FontWeight.w600)),
                  onPressed: () => _openAiAssistantSheet(),
                ),
              )
            : null,
        bottomNavigationBar: const GlobalBottomNav(),
      ),
    );
  }
  String _getTitle(int index) {
    switch (index) {
      case 0: return 'Dashboard';
      case 1: return 'Scan';
      case 2: return 'MY CARDS';
      case 3: return 'My Profile';
      case 4: return 'Contacts';
      case 5: return 'Messages';
      case 6: return 'Support';
      case 7: return 'Settings';
      case 8: return 'About';
      case 9: return 'Share Card';
      case 10:
        return 'MY CARDS';
      default:
        return '';
    }
  }
}

class HomeDashboardBody extends ConsumerStatefulWidget {
  final VoidCallback onProfileTap;
  final VoidCallback onScanTap;
  final VoidCallback onShareTap;
  final bool isActive;

  const HomeDashboardBody({
    super.key,
    required this.onProfileTap,
    required this.onScanTap,
    required this.onShareTap,
    required this.isActive,
  });

  @override
  ConsumerState<HomeDashboardBody> createState() => _HomeDashboardBodyState();
}

class _HomeDashboardBodyState extends ConsumerState<HomeDashboardBody> {
  final TextEditingController _directorySearchController = TextEditingController();
  final FocusNode _directorySearchFocus = FocusNode();

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final authViewModel = ref.read(authViewModelProvider.notifier);
      if (authViewModel.isAuthenticated) {
        final user = authViewModel.currentUser;
        final userId = user?.id;
        if (userId == null || userId.isEmpty) return;

        AppLoadingService.instance.run(() => Future.wait([
          ref.read(cardViewModelProvider.notifier).fetchCards(
            userId,
            fallbackName: user?.displayName,
            fallbackPhone: user?.phone ?? '',
            fallbackEmail: user?.email,
          ),
          ref.read(profileViewModelProvider.notifier).loadProfile(userId),
          ref.read(subscriptionViewModelProvider.notifier).fetchSubscription(userId),
          ref.read(contactViewModelProvider.notifier).loadContactsFromBackend(),
          ref.read(messageViewModelProvider.notifier).loadMessages(),
        ]));

        // Start global polling so new admin messages are detected
        // even when the Messages tab is not open.
        final msgVm = ref.read(messageViewModelProvider.notifier);
        if (!msgVm.isPolling) {
          msgVm.startPolling();
        }
      }

      _syncDirectoryContactsIfPermitted();
    });
  }

  Future<void> _syncDirectoryContactsIfPermitted({bool forceMatch = false}) async {
    if (!mounted) return;
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }
    try {
      final permState = await PermissionHelper.checkContactsPermission();
      if (!mounted) return;
      final cp = ref.read(contactNotifierProvider.notifier);
      final vm = ref.read(contactViewModelProvider.notifier);

      if (permState == ContactPermissionState.granted) {
        await cp.checkPermission();
        if (!mounted) return;
        final phoneToName = <String, String>{};
        final phoneToDevId = <String, String>{};
        final devicePhones = <String>[];
        for (final c in cp.contacts) {
          final p = c.primaryPhone.trim();
          if (p.isEmpty) continue;
          devicePhones.add(p);
          final cleanDigits = p.replaceAll(RegExp(r'\D'), '');
          final p10 = cleanDigits.length >= 10
              ? cleanDigits.substring(cleanDigits.length - 10)
              : cleanDigits;
          if (c.id.isNotEmpty) {
            phoneToDevId[cleanDigits] = c.id;
            if (p10.isNotEmpty) phoneToDevId[p10] = c.id;
            phoneToDevId[p] = c.id;
          }
          if (c.displayName.trim().isNotEmpty) {
            phoneToName[cleanDigits] = c.displayName.trim();
            if (p10.isNotEmpty) phoneToName[p10] = c.displayName.trim();
            phoneToName[p] = c.displayName.trim();
          }
        }
        await vm.matchPhoneContactsWithServer(
          force: forceMatch || vm.smartCardContactsCount == 0,
          devicePhones: devicePhones.isNotEmpty ? devicePhones : null,
          phoneToNameMap: phoneToName.isNotEmpty ? phoneToName : null,
          phoneToDevIdMap: phoneToDevId.isNotEmpty ? phoneToDevId : null,
        );
      } else {
        await vm.matchPhoneContactsWithServer(force: forceMatch);
      }
      if (mounted) {
        ref.read(nearbyDirectoryViewModelProvider.notifier).recompute();
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    // Keep polling alive; it is a global Riverpod Notifier — do NOT stop it here.
    _directorySearchController.dispose();
    _directorySearchFocus.dispose();
    super.dispose();
  }

  Future<void> _handleRefresh() async {
    final authViewModel = ref.read(authViewModelProvider.notifier);
    if (authViewModel.isAuthenticated) {
      final user = authViewModel.currentUser;
      final userId = user?.id;
      if (userId != null && userId.isNotEmpty) {
        await Future.wait([
          ref.read(cardViewModelProvider.notifier).fetchCards(
            userId,
            fallbackName: user?.displayName,
            fallbackPhone: user?.phone ?? '',
            fallbackEmail: user?.email,
          ),
          ref.read(profileViewModelProvider.notifier).loadProfile(userId),
          ref.read(contactViewModelProvider.notifier).loadContactsFromBackend(),
          ref.read(messageViewModelProvider.notifier).loadMessages(),
        ]);
      }
    }
    await _syncDirectoryContactsIfPermitted(forceMatch: true);
  }

  Widget _buildDirectorySearchField(
    NearbyDirectoryState nearbyState,
    NearbyDirectoryViewModel nearbyVm, {
    required bool isDark,
    required bool isCompact,
  }) {
    if (_directorySearchController.text != nearbyState.searchQuery &&
        !_directorySearchFocus.hasFocus) {
      _directorySearchController.text = nearbyState.searchQuery;
    }

    return SizedBox(
      height: isCompact ? 38 : 40,
      child: TextField(
        key: const ValueKey<String>('dashboard_directory_search_field'),
        controller: _directorySearchController,
        focusNode: _directorySearchFocus,
        style: AppFonts.poppins(fontSize: isCompact ? 13 : 13.5),
        decoration: InputDecoration(
          hintText: 'Search contacts, name, or profession...',
          hintStyle: AppFonts.poppins(
            fontSize: isCompact ? 12 : 12.5,
            color: Colors.grey[500],
          ),
          prefixIcon: const Icon(Icons.search_rounded, size: 19),
          suffixIcon: (_directorySearchController.text.isNotEmpty ||
                  nearbyState.searchQuery.isNotEmpty)
              ? IconButton(
                  icon: const Icon(Icons.clear_rounded, size: 18),
                  onPressed: () {
                    _directorySearchController.clear();
                    nearbyVm.setSearchQuery('');
                  },
                )
              : null,
          filled: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
          fillColor: isDark
              ? Colors.grey.withValues(alpha: 0.16)
              : const Color(0xFFF8FAFC),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: Colors.grey.withValues(alpha: 0.25)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: Colors.grey.withValues(alpha: 0.25)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppColors.primaryRed, width: 1.3),
          ),
        ),
        onChanged: nearbyVm.setSearchQuery,
      ),
    );
  }

  Widget _buildGreetingHeader(AppColors colors, String displayName, {double horizontalPadding = 18.0}) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              'Hello, $displayName',
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
              style: AppFonts.poppins(
                fontSize: 19,
                fontWeight: FontWeight.w500,
                letterSpacing: -0.2,
                color: colors.text,
              ),
            ),
          ),
          const SizedBox(width: 8),
          const _WavingHandIcon(),
        ],
      ),
    );
  }

  Widget _buildQuickActionsRow(AppColors colors, {double horizontalPadding = 18.0}) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      child: Row(
        children: [
          _QuickActionCard(
            icon: Icons.edit_document,
            label: 'Manage Card',
            colors: colors,
            onTap: () {
              ref.read(dashboardViewModelProvider.notifier).setIndex(2);
            },
          ),
          _QuickActionCard(
            icon: Icons.qr_code_scanner,
            label: 'Scan',
            colors: colors,
            onTap: widget.onScanTap,
          ),
          _QuickActionCard(
            icon: Icons.share_outlined,
            label: 'Share',
            colors: colors,
            onTap: widget.onShareTap,
          ),
          _QuickActionCard(
            icon: Icons.auto_awesome_rounded,
            label: 'AI Secretary',
            colors: colors,
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AiHubScreen()),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCardCarouselSection(
    AppColors colors,
    CardState cardViewModel, {
    double viewportFraction = 0.9,
    double horizontalMargin = 20,
  }) {
    if (cardViewModel.isLoading && cardViewModel.cards.isEmpty) {
      return const SizedBox(
        height: 220,
        child: Center(child: LottieLoader(size: 76)),
      );
    }
    if (cardViewModel.cards.isEmpty) {
      return Container(
        margin: EdgeInsets.symmetric(horizontal: horizontalMargin),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: colors.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Center(
          child: Column(
            children: [
              Icon(
                Icons.credit_card_off_outlined,
                size: 54,
                color: colors.muted.withValues(alpha: 0.25),
              ),
              const SizedBox(height: 12),
              Text(
                'No Cards Available',
                style: AppFonts.poppins(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: colors.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Create your first digital smart card to start networking.',
                style: AppFonts.poppins(fontSize: 12, color: colors.muted),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const new_manage_cards.ManageCardsScreen(),
                    ),
                  );
                },
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Create Card'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryRed,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        SizedBox(
          height: 220,
          child: AutoLoopCarousel(
            itemCount: cardViewModel.cards.length,
            initialIndex: cardViewModel.currentIndex,
            viewportFraction: viewportFraction,
            autoScroll: widget.isActive,
            onPageChanged: (realIndex) {
              ref.read(cardViewModelProvider.notifier).setCurrentIndex(
                    realIndex,
                    loadDetails: false,
                  );
            },
            itemBuilder: (context, realIndex, virtualIndex) {
              final card = cardViewModel.cards[realIndex];
              void handleCardTap() {
                if (card.isSuspended) {
                  CardActionsHelper.confirmAndToggleSuspension(
                    context,
                    ref,
                    card: card,
                    cardIndex: realIndex,
                  );
                  return;
                }
                ref
                    .read(profileViewModelProvider.notifier)
                    .incrementCardViews(card.accountUserId.toString());
                ref.read(cardViewModelProvider.notifier).setCurrentIndex(realIndex);
                ref.read(dashboardViewModelProvider.notifier).setIndex(9);
              }

              return Stack(
                alignment: Alignment.center,
                children: [
                  PremiumCardWidget(
                    card: card,
                    onTap: handleCardTap,
                    onStatusTap: () => CardActionsHelper.confirmAndToggleSuspension(
                      context,
                      ref,
                      card: card,
                      cardIndex: realIndex,
                    ),
                  ),
                  if (card.isSuspended)
                    UnsuspendCardButton(
                      onPressed: () => CardActionsHelper.confirmAndToggleSuspension(
                        context,
                        ref,
                        card: card,
                        cardIndex: realIndex,
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        CarouselDotIndicator(
          count: cardViewModel.cards.length,
          currentIndex: cardViewModel.currentIndex,
          onDotTap: (index) => ref
              .read(cardViewModelProvider.notifier)
              .setCurrentIndex(index, loadDetails: false),
        ),
      ],
    );
  }

  Widget _buildRecentActivitySections(
    AppColors colors,
    MessageState messageViewModel,
    ContactState contactViewModel, {
    double horizontalPadding = 18.0,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Recent Messages',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.poppins(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: colors.text,
                  ),
                ),
              ),
              TextButton(
                onPressed: () {
                  ref.read(dashboardViewModelProvider.notifier).setIndex(5);
                },
                child: Text(
                  'View All',
                  style: AppFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryRed,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        messageViewModel.error != null
            ? Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: horizontalPadding,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: Colors.orange[700],
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Could not load messages: ${messageViewModel.error}. Pull to refresh.',
                        style: AppFonts.poppins(
                          fontSize: 13,
                          color: Colors.orange[700],
                        ),
                      ),
                    ),
                  ],
                ),
              )
            : RecentMessagesList(messages: messageViewModel.messages),
        const SizedBox(height: 24),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Recent Scans',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.poppins(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: colors.text,
                  ),
                ),
              ),
              TextButton(
                onPressed: () {
                  ref.read(dashboardViewModelProvider.notifier).setIndex(1);
                },
                child: Text(
                  'View All',
                  style: AppFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryRed,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        RecentActivityList(
          activities: contactViewModel.allContacts
              .where((c) => c.source != 'phone' && !c.id.startsWith('phone_'))
              .toList(),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final themeViewModel = ref.watch(themeViewModelProvider);
    final colors = themeViewModel.colors;
    final profileViewModel = ref.watch(profileViewModelProvider);
    final cardViewModel = ref.watch(cardViewModelProvider);
    final contactViewModel = ref.watch(contactViewModelProvider);
    final messageViewModel = ref.watch(messageViewModelProvider);
    final nearbyState = ref.watch(nearbyDirectoryViewModelProvider);
    final nearbyVm = ref.read(nearbyDirectoryViewModelProvider.notifier);
    final profile = profileViewModel.user;

    final authUser = ref.watch(authViewModelProvider).currentUser;
    final greetingName = (profile?.displayName.isNotEmpty == true)
        ? profile!.displayName
        : ((authUser?.displayName.isNotEmpty == true)
            ? authUser!.displayName
            : 'Teena Davis');

    final screenWidth = MediaQuery.sizeOf(context).width;
    final bool isCompact = screenWidth < 360;
    final bool isDesktop = Responsive.isDesktop(context);
    final bool isSearching = nearbyState.isDirectoryActive;

    final nearbyDirectorySection = NearbyDirectoryView(
      state: nearbyState,
      embedded: true,
      isDark: isDark,
      onRefresh: _handleRefresh,
      onUseGpsLocation: () => nearbyVm.refreshCurrentGpsLocation(),
      onRadiusChanged: (km) => nearbyVm.setRadiusKm(km),
      onClearSearch: () {
        _directorySearchController.clear();
        nearbyVm.clearSearchAndCategory();
      },
    );

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      behavior: HitTestBehavior.translucent,
      child: ResponsiveCenter(
        child: Column(
          children: [
            // Sticky Location + Radius + Full-Width Search Header pinned at very top of Dashboard
            Padding(
              padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
              child: StickyLocationHeader(
                locationLabel: nearbyState.locationLabel,
                isUsingCurrentGps: nearbyState.isUsingCurrentGps,
                isResolvingLocation: nearbyState.isResolvingLocation,
                radiusKm: nearbyState.radiusKm,
                isDark: isDark,
                showChangeLocationButton: false,
                onUseGpsLocation: () => nearbyVm.refreshCurrentGpsLocation(),
                onRadiusChanged: (km) => nearbyVm.setRadiusKm(km),
                searchField: _buildDirectorySearchField(
                  nearbyState,
                  nearbyVm,
                  isDark: isDark,
                  isCompact: isCompact,
                ),
              ),
            ),

            // Scrollable Dashboard Body
            Expanded(
              child: RefreshIndicator(
                onRefresh: _handleRefresh,
                color: AppColors.primaryRed,
                child: SingleChildScrollView(
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(top: 12, bottom: 104),
                  child: isSearching
                      ? (isDesktop
                          ? Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    flex: 7,
                                    child: nearbyDirectorySection,
                                  ),
                                  const SizedBox(width: 16),
                                  SizedBox(
                                    width: 340,
                                    child: NearbySearchAreaPanel(
                                      state: nearbyState,
                                      onUseGpsLocation: () =>
                                          nearbyVm.refreshCurrentGpsLocation(),
                                      onRadiusChanged: (km) =>
                                          nearbyVm.setRadiusKm(km),
                                      isDark: isDark,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : nearbyDirectorySection)
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildGreetingHeader(colors, greetingName),
                            const SizedBox(height: 14),
                            _buildQuickActionsRow(colors),
                            const SizedBox(height: 16),
                            _buildCardCarouselSection(colors, cardViewModel),
                            const SizedBox(height: 22),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 20),
                              child: Text(
                                'Statistics',
                                style: AppFonts.poppins(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: colors.text,
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            StatisticsGrid(
                              userId: profile?.id,
                              totalCards: cardViewModel.cards.length,
                              totalViews: profile?.cardViews ?? 0,
                              sharedCards: profile?.shareCount ?? 0,
                              scannedCards: contactViewModel.scannedContactsCount,
                            ),
                            const SizedBox(height: 20),
                            _buildRecentActivitySections(
                              colors,
                              messageViewModel,
                              contactViewModel,
                              horizontalPadding: 20,
                            ),
                          ],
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

class _ExpandableFAB extends ConsumerStatefulWidget {
  final VoidCallback onScanTap;
  final VoidCallback onCreateTap;

  const _ExpandableFAB({
    required this.onScanTap,
    required this.onCreateTap,
  });

  @override
  ConsumerState<_ExpandableFAB> createState() => _ExpandableFABState();
}

class _ExpandableFABState extends ConsumerState<_ExpandableFAB> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _expandAnimation;
  bool _isOpen = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      value: _isOpen ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 250),
      vsync: this,
    );
    _expandAnimation = CurvedAnimation(
      curve: Curves.fastOutSlowIn,
      reverseCurve: Curves.easeOutQuad,
      parent: _controller,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() {
      _isOpen = !_isOpen;
      if (_isOpen) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        _ExpandableFABAction(
          icon: Icons.chat,
          label: 'Support Chat',
          expandAnimation: _expandAnimation,
          onTap: () {
            _toggle();
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const SupportChatScreen()),
            );
          },
        ),
        const SizedBox(height: 16),
        FloatingActionButton(
          heroTag: 'main_fab',
          onPressed: _toggle,
          backgroundColor: AppColors.primaryRed,
          child: AnimatedIcon(
            icon: AnimatedIcons.menu_close,
            progress: _expandAnimation,
            color: Colors.white,
          ),
        ),
      ],
    );
  }
}

class _ExpandableFABAction extends ConsumerWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Animation<double> expandAnimation;

  const _ExpandableFABAction({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.expandAnimation,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SizeTransition(
      sizeFactor: expandAnimation,
      child: FadeTransition(
        opacity: expandAnimation,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.1), blurRadius: 8),
                ],
              ),
              child: Text(
                label,
                style: AppFonts.poppins(fontWeight: FontWeight.bold, color: Colors.black87),
              ),
            ),
            const SizedBox(width: 16),
            FloatingActionButton.small(
              heroTag: label, // ensure unique tags
              onPressed: onTap,
              backgroundColor: Colors.white,
              child: Icon(icon, color: AppColors.primaryRed),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickActionCard extends StatefulWidget {
  final IconData icon;
  final String label;
  final AppColors colors;
  final VoidCallback onTap;

  const _QuickActionCard({
    required this.icon,
    required this.label,
    required this.colors,
    required this.onTap,
  });

  @override
  State<_QuickActionCard> createState() => _QuickActionCardState();
}

class _QuickActionCardState extends State<_QuickActionCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 550),
    );
    _scaleAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 0.92)
            .chain(CurveTween(curve: Curves.easeOutQuad)),
        weight: 30,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.92, end: 1.06)
            .chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 40,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.06, end: 1.0)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 30,
      ),
    ]).animate(_controller);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _triggerTap() {
    _controller.forward(from: 0.0);
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final isAnimating = _controller.isAnimating;

          Widget iconWidget = Icon(
            widget.icon,
            color: AppColors.primaryRed,
            size: 28,
          );

          if (isAnimating) {
            iconWidget = ShaderMask(
              shaderCallback: (bounds) {
                final double shift = -1.5 + (_controller.value * 3.0);
                return LinearGradient(
                  begin: Alignment(shift - 0.4, -0.3),
                  end: Alignment(shift + 0.4, 0.3),
                  colors: const [
                    AppColors.primaryRed,
                    Color(0xFFFFD700), // Rich Gold
                    Color(0xFFFFFFFF), // Pure Silver shimmer
                    Color(0xFFE2E8F0), // Platinum Silver
                    Color(0xFFF59E0B), // Warm Gold
                    AppColors.primaryRed,
                  ],
                  stops: const [0.0, 0.22, 0.45, 0.65, 0.85, 1.0],
                ).createShader(bounds);
              },
              blendMode: BlendMode.srcATop,
              child: iconWidget,
            );
          }

          return ScaleTransition(
            scale: isAnimating ? _scaleAnimation : const AlwaysStoppedAnimation(1.0),
            child: InkWell(
              onTap: _triggerTap,
              borderRadius: BorderRadius.circular(16),
              splashColor: const Color(0xFFFFD700).withValues(alpha: 0.25),
              highlightColor: const Color(0xFFE2E8F0).withValues(alpha: 0.25),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 4),
                padding: const EdgeInsets.symmetric(vertical: 20),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF0F0),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isAnimating
                        ? const Color(0xFFFFD700).withValues(alpha: 0.7)
                        : const Color(0xFFFFB4B4),
                    width: isAnimating ? 1.5 : 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: isAnimating
                          ? const Color(0xFFFFD700).withValues(alpha: 0.15)
                          : Colors.black.withValues(alpha: 0.02),
                      blurRadius: isAnimating ? 8 : 4,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    iconWidget,
                    const SizedBox(height: 12),
                    Text(
                      widget.label,
                      textAlign: TextAlign.center,
                      style: AppFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryRed,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Animated waving hand icon rendered next to the Home screen greeting.
class _WavingHandIcon extends StatefulWidget {
  const _WavingHandIcon();

  @override
  State<_WavingHandIcon> createState() => _WavingHandIconState();
}

class _WavingHandIconState extends State<_WavingHandIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _rotation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();

    _rotation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 0.30), weight: 12),
      TweenSequenceItem(tween: Tween(begin: 0.30, end: -0.20), weight: 14),
      TweenSequenceItem(tween: Tween(begin: -0.20, end: 0.28), weight: 14),
      TweenSequenceItem(tween: Tween(begin: 0.28, end: -0.15), weight: 12),
      TweenSequenceItem(tween: Tween(begin: -0.15, end: 0.0), weight: 12),
      TweenSequenceItem(tween: ConstantTween(0.0), weight: 36),
    ]).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _rotation,
      builder: (context, child) {
        return Transform.rotate(
          angle: _rotation.value,
          alignment: const Alignment(0.55, 0.75),
          child: child,
        );
      },
      child: const Text(
        '👋',
        style: TextStyle(fontSize: 22, height: 1.0),
      ),
    );
  }
}
