import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/core/constants/app_fonts.dart';
import 'package:smartcard_flutter/core/di/app_di.dart';
import 'package:smartcard_flutter/core/services/location_helper.dart';
import 'package:smartcard_flutter/core/widgets/premium_upgrade_dialog.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/data/models/ai_turn_response_model.dart';
import 'package:smartcard_flutter/features/ai_assistant_screen/presentation/view/ai_hub_screen.dart';
import 'package:smartcard_flutter/features/business_card_scanner_screen/presentation/view/business_card_scanner_screen.dart';
import 'package:smartcard_flutter/features/contact_detail_screen/presentation/view/contact_detail_screen.dart';
import 'package:smartcard_flutter/features/contact_form_screen/presentation/view/contact_form_screen.dart';
import 'package:smartcard_flutter/features/customize_ai_screen/presentation/view/customize_ai_screen.dart';
import 'package:smartcard_flutter/features/customize_menu_screen/presentation/view/customize_menu_screen.dart';
import 'package:smartcard_flutter/features/customize_theme_screen/presentation/view/customize_theme_screen.dart';
import 'package:smartcard_flutter/features/groups_screen/presentation/view/groups_screen.dart';
import 'package:smartcard_flutter/features/manage_card_edit_all_screen/presentation/view/manage_card_edit_all_screen.dart';
import 'package:smartcard_flutter/features/manage_cards_screen/presentation/view/manage_card_screens.dart';
import 'package:smartcard_flutter/features/manage_cards_screen/presentation/view/select_professions_screen.dart';
import 'package:smartcard_flutter/features/qr_scanner_screen/presentation/view/qr_scanner_screen.dart';
import 'package:smartcard_flutter/features/subscription_screen/presentation/view/subscription_screen.dart';

/// Centralized deep-link router for all 21 Bheem AI [AiSmartCardAction] buttons.
/// Safely closes the active AI bottom sheet, switches any of the 11 Home tabs,
/// or pushes targeted SmartCard screens with pre-selected cards, sections, or tabs.
class AiAppNavigator {
  AiAppNavigator._();

  static IconData iconForAction(String type) {
    switch (type.trim().toUpperCase()) {
      case 'NAVIGATE_DASHBOARD':
        return Icons.home_rounded;
      case 'NAVIGATE_EDIT_CARD':
        return Icons.edit_note_rounded;
      case 'NAVIGATE_EDIT_PROFILE':
        return Icons.person_outline_rounded;
      case 'NAVIGATE_MY_CARDS':
        return Icons.badge_outlined;
      case 'NAVIGATE_CREATE_CARD':
        return Icons.add_card_rounded;
      case 'NAVIGATE_CHANGE_THEME':
        return Icons.palette_outlined;
      case 'OPEN_QR':
        return Icons.qr_code_2_rounded;
      case 'SHARE_CARD':
        return Icons.share_rounded;
      case 'OPEN_SCANNER':
        return Icons.qr_code_scanner_rounded;
      case 'NAVIGATE_CONTACTS':
        return Icons.contacts_rounded;
      case 'NAVIGATE_ADD_CONTACT':
        return Icons.person_add_alt_1_rounded;
      case 'OPEN_CONTACT_CARD':
        return Icons.contact_page_outlined;
      case 'CALL_CONTACT':
        return Icons.call_rounded;
      case 'WHATSAPP_CONTACT':
        return Icons.chat_rounded;
      case 'SEARCH_NEARBY_DIRECTORY':
        return Icons.location_searching_rounded;
      case 'NAVIGATE_MESSAGES':
        return Icons.mail_outline_rounded;
      case 'NAVIGATE_SUBSCRIPTION':
        return Icons.workspace_premium_outlined;
      case 'NAVIGATE_SUPPORT':
        return Icons.support_agent_rounded;
      case 'NAVIGATE_SETTINGS':
        return Icons.settings_outlined;
      case 'NAVIGATE_AI_HUB':
        return Icons.calendar_month_rounded;
      case 'VIEW_CARD_STATS':
        return Icons.bar_chart_rounded;
      default:
        return Icons.arrow_outward_rounded;
    }
  }

  static String titleForAction(AiSmartCardAction action) {
    final explicit = (action.label ?? '').trim();
    if (explicit.isNotEmpty) return explicit;
    switch (action.type.trim().toUpperCase()) {
      case 'NAVIGATE_DASHBOARD':
        return 'Open Dashboard';
      case 'NAVIGATE_EDIT_CARD':
        return 'Edit Professional Card';
      case 'NAVIGATE_EDIT_PROFILE':
        return 'Edit Personal Profile';
      case 'NAVIGATE_MY_CARDS':
        return 'View My Cards';
      case 'NAVIGATE_CREATE_CARD':
        return 'Create New Card';
      case 'NAVIGATE_CHANGE_THEME':
        return 'Customize Card Theme';
      case 'OPEN_QR':
        return 'Show My QR Code';
      case 'SHARE_CARD':
        return 'Share SmartCard';
      case 'OPEN_SCANNER':
        return 'Open Card Scanner';
      case 'NAVIGATE_CONTACTS':
        return 'Open Contacts';
      case 'NAVIGATE_ADD_CONTACT':
        return 'Add New Contact';
      case 'OPEN_CONTACT_CARD':
        return 'Open Contact';
      case 'CALL_CONTACT':
        return 'Call Contact';
      case 'WHATSAPP_CONTACT':
        return 'Message on WhatsApp';
      case 'SEARCH_NEARBY_DIRECTORY':
        return 'Search Nearby Directory';
      case 'NAVIGATE_MESSAGES':
        return 'Open Messages';
      case 'NAVIGATE_SUBSCRIPTION':
        return 'Plans & NFC Orders';
      case 'NAVIGATE_SUPPORT':
        return 'Open Support';
      case 'NAVIGATE_SETTINGS':
        return 'App Settings';
      case 'NAVIGATE_AI_HUB':
        return 'Open Bheem AI Hub';
      case 'VIEW_CARD_STATS':
        return 'View Card Analytics';
      default:
        return 'Open in SmartCard';
    }
  }

  static String subtitleForAction(AiSmartCardAction action) {
    final explicit = (action.subtitle ?? '').trim();
    if (explicit.isNotEmpty) return explicit;
    switch (action.type.trim().toUpperCase()) {
      case 'NAVIGATE_DASHBOARD':
        return 'Home overview & nearby directory';
      case 'NAVIGATE_EDIT_CARD':
        switch ((action.section ?? '').trim().toLowerCase()) {
          case 'company':
            return 'Jump to Manage Card → Company & Designation';
          case 'contact':
            return 'Jump to Manage Card → Work Phone & Email';
          case 'social':
            return 'Jump to Manage Card → Social Links';
          case 'gallery':
            return 'Jump to Manage Card → Photo Gallery';
          case 'videos':
            return 'Jump to Manage Card → Videos';
          case 'search_settings':
            return 'Jump to Manage Card → Directory Visibility';
          case 'professions':
            return 'Select up to 5 Professions for search';
          default:
            return 'Update company, designation, social & media';
        }
      case 'NAVIGATE_EDIT_PROFILE':
        return 'Update personal name, email, photo & address';
      case 'NAVIGATE_MY_CARDS':
        return 'Switch cards, preview QR & check stats';
      case 'NAVIGATE_CREATE_CARD':
        return 'Add an additional business card';
      case 'NAVIGATE_CHANGE_THEME':
        switch ((action.subMode ?? '').trim().toLowerCase()) {
          case 'templates':
            return 'Choose a professional card template';
          case 'background':
          case 'solid':
          case 'ai_style':
            return 'Customize card background, colors & overlay';
          default:
            return 'Templates, backgrounds & colors';
        }
      case 'OPEN_QR':
        return 'Display or download your SmartCard QR';
      case 'SHARE_CARD':
        return 'Share card link via WhatsApp or apps';
      case 'OPEN_SCANNER':
        switch ((action.scannerMode ?? '').trim().toLowerCase()) {
          case 'qr':
            return 'Launch QR code scanner directly';
          case 'visiting_card':
            return 'Scan physical paper visiting card (OCR)';
          default:
            return 'Scan SmartCard QR or physical visiting cards';
        }
      case 'NAVIGATE_CONTACTS':
        switch ((action.tab ?? '').trim().toLowerCase()) {
          case 'smart_cards':
            return 'Open Contacts → Matched Smart Cards';
          case 'scans':
            return 'Open Contacts → Scanned Cards';
          case 'favorites':
            return 'Open Contacts → Starred Favorites';
          case 'groups':
            return 'Open Contacts → Contact Groups';
          default:
            return 'Contacts, Smart Cards, Scans & Groups';
        }
      case 'NAVIGATE_ADD_CONTACT':
        final name = (action.contactName ?? '').trim();
        return name.isNotEmpty ? 'Pre-filled form for $name' : 'Create & save a new contact';
      case 'OPEN_CONTACT_CARD':
        final name = (action.contactName ?? '').trim();
        return name.isNotEmpty ? 'View $name details & actions' : 'Open saved contact details';
      case 'CALL_CONTACT':
        return (action.phone ?? '').trim().isNotEmpty
            ? 'Confirm before calling ${action.phone!.trim()}'
            : 'Confirm phone call';
      case 'WHATSAPP_CONTACT':
        return (action.phone ?? '').trim().isNotEmpty
            ? 'Confirm WhatsApp chat with ${action.phone!.trim()}'
            : 'Open WhatsApp chat';
      case 'SEARCH_NEARBY_DIRECTORY':
        final q = (action.searchQuery ?? '').trim();
        final loc = (action.locationQuery ?? '').trim();
        if (q.isNotEmpty && loc.isNotEmpty) return 'Search "$q" near $loc';
        if (q.isNotEmpty) return 'Search "$q" on Directory';
        return 'Discover businesses near you';
      case 'NAVIGATE_MESSAGES':
        return 'View inbox & admin notifications';
      case 'NAVIGATE_SUBSCRIPTION':
        return 'Upgrade plan or manage NFC card orders';
      case 'NAVIGATE_SUPPORT':
        return 'Live support chat & FAQs';
      case 'NAVIGATE_SETTINGS':
        return 'Theme mode, account & app preferences';
      case 'NAVIGATE_AI_HUB':
        switch ((action.tab ?? '').trim().toLowerCase()) {
          case 'history':
            return 'View Bheem AI task audit history';
          case 'settings':
            return 'Languages, voice speed & morning briefing';
          default:
            return '2-track schedule, reminders & briefings';
        }
      case 'VIEW_CARD_STATS':
        return 'Inspect card views, shares & scan totals';
      default:
        return 'Open directly in SmartCard';
    }
  }

  static Future<void> execute(
    BuildContext context,
    WidgetRef ref,
    AiSmartCardAction action, {
    bool popSheetFirst = true,
    VoidCallback? onShareCard,
    VoidCallback? onOpenQr,
    void Function(String query, String? locationQuery)? onSearchNearbyDirectory,
    VoidCallback? onViewCardStats,
  }) async {
    final type = action.type.trim().toUpperCase();
    if (type.isEmpty || type == 'NONE') return;

    // External communication actions always confirm inside the sheet before launching.
    if (type == 'CALL_CONTACT') {
      await _confirmAndCall(context, ref, action);
      return;
    }
    if (type == 'WHATSAPP_CONTACT') {
      await _confirmAndWhatsApp(context, ref, action);
      return;
    }

    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (popSheetFirst && navigator.canPop()) {
      navigator.pop();
    }

    // Helper to safely pop back to HomeScreen root tab shell before switching tab index.
    void switchHomeTab(int tabIndex) {
      ref.read(dashboardViewModelProvider.notifier).setIndex(tabIndex);
      if (navigator.mounted) {
        navigator.popUntil((route) => route.isFirst);
      }
    }

    switch (type) {
      case 'NAVIGATE_DASHBOARD':
        switchHomeTab(0);
        return;

      case 'NAVIGATE_EDIT_CARD':
        final cardVm = ref.read(cardViewModelProvider.notifier);
        if (action.cardId != null) {
          await cardVm.setCurrentCardById(action.cardId.toString());
        }
        final section = (action.section ?? '').trim().toLowerCase();
        if (section == 'professions') {
          final activeCard = cardVm.currentCard;
          final rawKey = activeCard?.workProfileId ?? activeCard?.cardId;
          final cardKey = int.tryParse((rawKey ?? '').toString()) ?? 0;
          if (cardKey > 0 && navigator.mounted) {
            await SelectProfessionsScreen.open(navigator.context, cardKey: cardKey);
            return;
          }
        }
        if ((section == 'company' || section == 'contact' || section == 'social' || section == 'all') &&
            cardVm.selectedCardDetails != null &&
            navigator.mounted) {
          await navigator.push(
            MaterialPageRoute(builder: (_) => const ManageCardEditAllScreen()),
          );
          return;
        }
        if (action.cardId != null && navigator.mounted) {
          await navigator.push(
            MaterialPageRoute(
              builder: (_) => ManageCardsScreen(
                isTab: false,
                initialCard: cardVm.currentCard,
              ),
            ),
          );
          return;
        }
        switchHomeTab(10);
        return;

      case 'NAVIGATE_EDIT_PROFILE':
        switchHomeTab(3);
        return;

      case 'NAVIGATE_MY_CARDS':
        switchHomeTab(2);
        return;

      case 'NAVIGATE_CREATE_CARD':
        await _openCreateCardFlow(navigator, ref);
        return;

      case 'NAVIGATE_CHANGE_THEME':
        if (!navigator.mounted) return;
        final subMode = (action.subMode ?? '').trim().toLowerCase();
        Widget target;
        if (subMode == 'templates') {
          target = const CustomizeThemeScreen();
        } else if (subMode == 'background' || subMode == 'solid' || subMode == 'ai_style') {
          target = const CustomizeAiScreen();
        } else {
          target = const CustomizeMenuScreen();
        }
        await navigator.push(MaterialPageRoute(builder: (_) => target));
        return;

      case 'OPEN_QR':
        if (onOpenQr != null) {
          onOpenQr();
        } else {
          switchHomeTab(2);
        }
        return;

      case 'SHARE_CARD':
        if (onShareCard != null) {
          onShareCard();
        } else {
          switchHomeTab(9);
        }
        return;

      case 'OPEN_SCANNER':
        final mode = (action.scannerMode ?? '').trim().toLowerCase();
        if (mode == 'qr' && navigator.mounted) {
          await navigator.push(MaterialPageRoute(builder: (_) => const QrScannerScreen()));
          return;
        }
        if (mode == 'visiting_card' && navigator.mounted) {
          await navigator.push(
            MaterialPageRoute(builder: (_) => const BusinessCardScannerScreen()),
          );
          return;
        }
        switchHomeTab(1);
        return;

      case 'NAVIGATE_CONTACTS':
        final tab = (action.tab ?? 'all').trim().toLowerCase();
        if (tab == 'groups' && navigator.mounted) {
          await navigator.push(MaterialPageRoute(builder: (_) => const GroupsScreen()));
          return;
        }
        ref.read(dashboardViewModelProvider.notifier).requestContactsTab(tab);
        switchHomeTab(4);
        return;

      case 'NAVIGATE_ADD_CONTACT':
        if (!navigator.mounted) return;
        await navigator.push(
          MaterialPageRoute(
            builder: (_) => ContactFormScreen(
              initialName: action.contactName,
              initialPhone: action.phone,
            ),
          ),
        );
        return;

      case 'OPEN_CONTACT_CARD':
        final contactVm = ref.read(contactViewModelProvider.notifier);
        final all = contactVm.allContacts;
        final targetId = action.contactId?.toString();
        final targetPhone = (action.phone ?? '').replaceAll(RegExp(r'\D'), '');
        final targetName = (action.contactName ?? '').trim().toLowerCase();
        final match = all.where((c) {
          if (targetId != null && c.id == targetId) return true;
          if (targetPhone.length >= 7) {
            final p = c.phone.replaceAll(RegExp(r'\D'), '');
            if (p.endsWith(targetPhone.substring(targetPhone.length - 7))) return true;
          }
          if (targetName.isNotEmpty && c.name.toLowerCase().contains(targetName)) return true;
          return false;
        }).firstOrNull;
        if (match != null && navigator.mounted) {
          await navigator.push(
            MaterialPageRoute(builder: (_) => ContactDetailScreen(contact: match)),
          );
          return;
        }
        if (targetName.isNotEmpty) {
          contactVm.setSearchQuery(action.contactName!.trim());
        }
        switchHomeTab(4);
        return;

      case 'SEARCH_NEARBY_DIRECTORY':
        final query = (action.searchQuery ?? '').trim();
        final loc = action.locationQuery?.trim();
        if (onSearchNearbyDirectory != null && query.isNotEmpty) {
          onSearchNearbyDirectory(query, (loc != null && loc.isNotEmpty) ? loc : null);
          return;
        }
        switchHomeTab(0);
        await _applyNearbySearch(ref, query, loc);
        return;

      case 'NAVIGATE_MESSAGES':
        switchHomeTab(5);
        return;

      case 'NAVIGATE_SUBSCRIPTION':
        if (!navigator.mounted) return;
        await navigator.push(MaterialPageRoute(builder: (_) => const SubscriptionScreen()));
        return;

      case 'NAVIGATE_SUPPORT':
        switchHomeTab(6);
        return;

      case 'NAVIGATE_SETTINGS':
        switchHomeTab(7);
        return;

      case 'NAVIGATE_AI_HUB':
        if (!navigator.mounted) return;
        final tab = (action.tab ?? 'schedule').trim().toLowerCase();
        final idx = tab == 'history' ? 1 : (tab == 'settings' ? 2 : 0);
        await navigator.push(
          MaterialPageRoute(builder: (_) => AiHubScreen(initialTabIndex: idx)),
        );
        return;

      case 'VIEW_CARD_STATS':
        if (onViewCardStats != null) {
          onViewCardStats();
        } else {
          switchHomeTab(2);
        }
        return;

      default:
        messenger?.showSnackBar(
          SnackBar(content: Text('Action ${action.type} is ready.')),
        );
    }
  }

  static Future<void> _openCreateCardFlow(NavigatorState navigator, WidgetRef ref) async {
    final authUser = ref.read(authViewModelProvider.notifier).currentUser;
    final cardVm = ref.read(cardViewModelProvider.notifier);
    final subVm = ref.read(subscriptionViewModelProvider.notifier);
    final userId = authUser?.id ?? '';

    if (userId.isNotEmpty && subVm.subscription == null) {
      await subVm.fetchSubscription(userId);
    }
    if (!navigator.mounted) return;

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
      PremiumUpgradeDialog.show(navigator.context);
    } else {
      await cardVm.handleAddMoreCard(navigator.context, masterProfile: authUser);
    }
  }

  static Future<void> _applyNearbySearch(
    WidgetRef ref,
    String query,
    String? locationQuery,
  ) async {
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
        debugPrint('Bheem AI nearby geocode skipped for "$locText": $e');
      }
    }
    if (query.isNotEmpty) {
      nearbyVm.setSearchQuery(query);
    }
  }

  static Future<void> _confirmAndCall(
    BuildContext context,
    WidgetRef ref,
    AiSmartCardAction action,
  ) async {
    final phone = (action.phone ?? '').trim();
    if (phone.isEmpty) return;
    final colors = ref.read(themeViewModelProvider).colors;
    final targetLabel = (action.contactName ?? '').trim().isNotEmpty
        ? '${action.contactName!.trim()} ($phone)'
        : phone;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          'Confirm Phone Call',
          style: AppFonts.poppins(
            color: colors.text,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          'Place a call to $targetLabel?',
          style: AppFonts.poppins(color: colors.muted, fontSize: 13.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancel', style: AppFonts.poppins(color: colors.muted)),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.callGreen),
            onPressed: () => Navigator.of(ctx).pop(true),
            icon: const Icon(Icons.call_rounded, size: 16),
            label: Text('Call Now', style: AppFonts.poppins(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await launchUrl(Uri(scheme: 'tel', path: phone));
    }
  }

  static Future<void> _confirmAndWhatsApp(
    BuildContext context,
    WidgetRef ref,
    AiSmartCardAction action,
  ) async {
    final phone = (action.phone ?? '').trim();
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return;
    final colors = ref.read(themeViewModelProvider).colors;
    final targetLabel = (action.contactName ?? '').trim().isNotEmpty
        ? '${action.contactName!.trim()} ($phone)'
        : phone;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          'Open WhatsApp',
          style: AppFonts.poppins(
            color: colors.text,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          'Start a WhatsApp chat with $targetLabel?',
          style: AppFonts.poppins(color: colors.muted, fontSize: 13.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancel', style: AppFonts.poppins(color: colors.muted)),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.callGreen),
            onPressed: () => Navigator.of(ctx).pop(true),
            icon: const Icon(Icons.chat_rounded, size: 16),
            label: Text('Open WhatsApp', style: AppFonts.poppins(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await launchUrl(
        Uri.parse('https://wa.me/$digits'),
        mode: LaunchMode.externalApplication,
      );
    }
  }
}
