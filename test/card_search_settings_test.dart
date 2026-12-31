import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartcard_flutter/core/di/app_di.dart';
import 'package:smartcard_flutter/core/services/location_helper.dart';
import 'package:smartcard_flutter/features/manage_cards_screen/presentation/view/manage_card_screens.dart';
import 'package:smartcard_flutter/features/manage_cards_screen/presentation/view/select_professions_screen.dart';
import 'package:smartcard_flutter/features/profile_screen/data/models/user_model.dart';
import 'package:smartcard_flutter/features/settings_screen/presentation/view/settings_screen.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/data/models/card_model.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/presentation/view/smart_card_list_screen.dart';
import 'package:smartcard_flutter/features/subscription_screen/data/models/subscription_model.dart';

class _TestHttpOverrides extends HttpOverrides {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = _TestHttpOverrides();

  final sampleUser = UserModel(
    id: '1069',
    firstName: 'Reena Joy',
    lastName: '.S',
    email: 'reena@example.com',
    phone: '8086750402',
    address: 'Ravindran Road',
    district: 'ERNAKULAM',
    state: 'KERALA',
    pincode: '682024',
  );

  final card1 = CardModel(
    userId: 201,
    cardId: 201,
    workProfileId: 201,
    accountUserId: 1069,
    cardNo: 1,
    name: 'Reena Joy .S',
    companyName: 'ANTZMEDIA SOLUTON',
    phone: '8086750402',
    email: 'reena@example.com',
    qrCode: '',
    isPrimary: true,
    tabLabel: 'ANTZMEDIA SOLUTON',
    captionName: 'ANTZMEDIA SOLUTON',
    designation: 'Business Card',
    businessLocation: const BusinessLocationData(
      latitude: 10.0261,
      longitude: 76.3125,
      address: 'Edappally, Ernakulam',
      businessName: 'ANTZMEDIA SOLUTON',
    ),
  );

  final card2 = CardModel(
    userId: 202,
    cardId: 202,
    workProfileId: 202,
    accountUserId: 1069,
    cardNo: 2,
    name: 'Reena Studios',
    companyName: 'Reena Photography',
    phone: '8086750402',
    email: 'studio@example.com',
    qrCode: '',
    isPrimary: false,
    tabLabel: 'Reena Photography',
    captionName: 'Reena Photography',
    designation: 'Photographer',
    businessLocation: const BusinessLocationData(
      latitude: 10.0270,
      longitude: 76.3130,
      address: 'Edappally, Ernakulam',
      businessName: 'Reena Photography',
    ),
  );

  final details = CardProfileDetails(
    firstName: 'Reena Joy',
    lastName: '.S',
    companyName: 'ANTZMEDIA SOLUTON',
    designation: 'Business Card',
    address: 'Ravindran Road, Kadavanthra',
    pincode: '682020',
    district: 'Ernakulam',
    state: 'Kerala',
    email: 'reena@example.com',
    phone: '8086750402',
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GoogleFonts.config.allowRuntimeFetching = false;
    dotenv.loadFromString(
      envString:
          'USE_LOCAL_BACKEND=false\nBASE_URL=https://thesmartcards.in\nAPI_BASE_URL=https://thesmartcards.in/api\n',
    );
  });

  group('CardSearchSettingsViewModel Persistence & Dashboard Integration', () {
    test('Persists card enable toggle and selected category cleanly', () async {
      final container = ProviderContainer(
        overrides: [
          authViewModelProvider.overrideWith(() => _StubAuthVm(sampleUser)),
          profileViewModelProvider.overrideWith(() => _StubProfileVm(sampleUser)),
        ],
      );
      addTearDown(container.dispose);

      container.read(cardSearchSettingsProvider);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final vm = container.read(cardSearchSettingsProvider.notifier);
      await vm.toggleCardSearch(201, true);
      await vm.setCardCategory(201, 'Real Estate');

      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('directory_card_search_settings_v1_1069');
      expect(raw, isNotNull);
      final decoded = jsonDecode(raw!) as Map<String, dynamic>;
      expect((decoded['201'] as Map)['isSearchEnabled'], isTrue);
      expect((decoded['201'] as Map)['category'], 'Real Estate');
    });

    test('Only enabled cards with chosen categories surface in 10 km Dashboard search', () {
      const settingsState = CardSearchSettingsState(
        userId: '1069',
        preferences: {
          201: CardSearchPreference(
            cardKey: 201,
            isSearchEnabled: true,
            category: 'Software Services',
          ),
          202: CardSearchPreference(
            cardKey: 202,
            isSearchEnabled: false,
            category: 'Photography',
          ),
        },
      );

      final ownContacts = NearbyDirectoryViewModel.buildOwnSearchableCardContacts(
        cards: [card1, card2],
        searchSettings: settingsState,
        ownerUser: sampleUser,
      );
      expect(ownContacts.length, 1);

      final candidates = NearbyDirectoryViewModel.buildDirectoryCandidates(
        directoryContacts: ownContacts,
        deviceContacts: const [],
        ownUserId: '1069',
      );
      expect(candidates.length, 1);

      final softwareResults = NearbyDirectoryViewModel.filterAndRankEntries(
        candidates: candidates,
        centerLat: 10.0261,
        centerLng: 76.3125,
        radiusKm: 10.0,
        selectedCategory: 'Software Services',
      );
      expect(softwareResults.smartCards.length, 1);
      expect(softwareResults.smartCards.first.contact.company, 'ANTZMEDIA SOLUTON');
      expect(softwareResults.smartCards.first.category, 'Software Services');

      final photoResults = NearbyDirectoryViewModel.filterAndRankEntries(
        candidates: candidates,
        centerLat: 10.0261,
        centerLng: 76.3125,
        radiusKm: 10.0,
        selectedCategory: 'Photography',
      );
      expect(photoResults.smartCards, isEmpty);
    });
  });

  group('MY CARDS Toggle -> Select Professions Details Flow', () {
    testWidgets(
        'MY CARDS Enable toggle navigates directly to SelectProfessionsScreen via animation flow',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authViewModelProvider.overrideWith(() => _StubAuthVm(sampleUser)),
            profileViewModelProvider.overrideWith(() => _StubProfileVm(sampleUser)),
            cardViewModelProvider.overrideWith(
              () => _StubCardVm([card1, card2], details),
            ),
            subscriptionViewModelProvider.overrideWith(() => _StubSubVm()),
          ],
          child: const MaterialApp(
            home: SmartCardListScreen(isTab: true),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));

      final toggleCard1 =
          find.byKey(const ValueKey<String>('card_search_enable_toggle_201'));
      final toggleCard2 =
          find.byKey(const ValueKey<String>('card_search_enable_toggle_202'));
      expect(toggleCard1, findsOneWidget);
      expect(toggleCard2, findsOneWidget);
      expect(find.text('Active'), findsNWidgets(2));
      expect(find.text('Enable'), findsNWidgets(2));

      await tester.tap(toggleCard1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));

      // Enabling triggers SelectProfessionsScreen directly
      expect(find.byType(SelectProfessionsScreen), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey<String>('select_professions_back_btn')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Enabled'), findsOneWidget);
      expect(find.text('Enable'), findsOneWidget);
      expect(find.byType(ManageCardsScreen), findsNothing);
    });

    testWidgets('Disabled card hides Professions, Categories and App Settings in Details',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authViewModelProvider.overrideWith(() => _StubAuthVm(sampleUser)),
            profileViewModelProvider.overrideWith(() => _StubProfileVm(sampleUser)),
            cardViewModelProvider.overrideWith(
              () => _StubCardVm([card1, card2], details),
            ),
            subscriptionViewModelProvider.overrideWith(() => _StubSubVm()),
            contactNotifierProvider.overrideWith(() => ContactNotifier()),
            contactViewModelProvider.overrideWith(() => ContactViewModel()),
            themeViewModelProvider.overrideWith(() => ThemeViewModel()),
          ],
          child: MaterialApp(
            home: ManageCardsScreen(initialCard: card1),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));

      expect(
        find.byKey(const ValueKey<String>('card_professions_section_201')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('card_details_categories_section_201')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('map_enable_search_link')),
        findsNothing,
      );
      expect(find.text('Profile Settings'), findsNothing);
    });

    testWidgets('Enabled card shows Professions in Details without Search Categories or quick-add pills',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      SharedPreferences.setMockInitialValues({
        'directory_card_search_settings_v1_1069': jsonEncode({
          '201': {
            'cardKey': 201,
            'isSearchEnabled': true,
          },
        }),
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authViewModelProvider.overrideWith(() => _StubAuthVm(sampleUser)),
            profileViewModelProvider.overrideWith(() => _StubProfileVm(sampleUser)),
            cardViewModelProvider.overrideWith(
              () => _StubCardVm([card1, card2], details),
            ),
            subscriptionViewModelProvider.overrideWith(() => _StubSubVm()),
            contactNotifierProvider.overrideWith(() => ContactNotifier()),
            contactViewModelProvider.overrideWith(() => ContactViewModel()),
            themeViewModelProvider.overrideWith(() => ThemeViewModel()),
          ],
          child: MaterialApp(
            home: ManageCardsScreen(initialCard: card1),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      // PROFESSIONS card renders cleanly without Search Categories, Categories card, or quick-add pills
      expect(
        find.byKey(const ValueKey<String>('card_professions_section_201')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('map_enable_search_link')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('card_details_categories_section_201')),
        findsNothing,
      );
      expect(find.text('Search Categories'), findsNothing);
      expect(find.text('Profile Settings'), findsNothing);
      expect(find.text('+ Doctor'), findsNothing);
      expect(find.text('+ Advocate'), findsNothing);
      expect(find.text('+ Architect'), findsNothing);
      expect(find.text('+ Photographer'), findsNothing);

      final addBtn =
          find.byKey(const ValueKey<String>('card_professions_add_btn_201'));
      await tester.ensureVisible(addBtn);
      await tester.tap(addBtn);
      await tester.pumpAndSettle();

      expect(find.byType(SettingsScreen), findsNothing);
      expect(find.byType(SelectProfessionsScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('SettingsScreen no longer renders Card Search Visibility section',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authViewModelProvider.overrideWith(() => _StubAuthVm(sampleUser)),
            profileViewModelProvider.overrideWith(() => _StubProfileVm(sampleUser)),
            cardViewModelProvider.overrideWith(
              () => _StubCardVm([card1, card2], details),
            ),
            subscriptionViewModelProvider.overrideWith(() => _StubSubVm()),
            themeViewModelProvider.overrideWith(() => ThemeViewModel()),
          ],
          child: const MaterialApp(
            home: Scaffold(body: SettingsScreen()),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('Card Search Visibility'), findsNothing);
      expect(find.text('Theme Mode'), findsOneWidget);
    });
  });
}

class _StubAuthVm extends AuthViewModel {
  final UserModel _user;
  _StubAuthVm(this._user);

  @override
  AuthUiState build() => AuthUiState(
        status: AuthStatus.authenticated,
        currentUser: _user,
      );
}

class _StubProfileVm extends ProfileViewModel {
  final UserModel _user;
  _StubProfileVm(this._user);

  @override
  ProfileUiState build() => ProfileUiState(
        status: ProfileStatus.loaded,
        user: _user,
      );

  @override
  Future<void> loadProfile(String userId) async {}
}

class _StubCardVm extends CardViewModel {
  final List<CardModel> _cards;
  final CardProfileDetails _details;

  _StubCardVm(this._cards, this._details);

  @override
  CardState build() => CardState(
        cards: _cards,
        currentIndex: 0,
        selectedCardDetails: _details,
        activeUserId: '1069',
      );

  @override
  Future<void> fetchCards(
    String userId, {
    String? fallbackName,
    String? fallbackPhone,
    String? fallbackEmail,
  }) async {}

  @override
  Future<void> setCurrentIndex(int index, {bool loadDetails = true}) async {}
}

class _StubSubVm extends SubscriptionViewModel {
  @override
  SubscriptionState build() => SubscriptionState(
        status: SubscriptionStatus.loaded,
        subscription: SubscriptionModel(
          membership: 'PREMIUM',
          subscriptionStart: '2026-01-01',
          subscriptionEnd: '2027-12-31',
          daysRemaining: 365,
          linkedCards: 2,
          isActive: true,
        ),
      );

  @override
  Future<void> fetchSubscription(String userId) async {}
}
