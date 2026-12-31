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
import 'package:smartcard_flutter/core/services/profession_service.dart';
import 'package:smartcard_flutter/features/manage_cards_screen/presentation/view/manage_card_screens.dart';
import 'package:smartcard_flutter/features/manage_cards_screen/presentation/view/select_professions_screen.dart';
import 'package:smartcard_flutter/features/profile_screen/data/models/user_model.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/data/models/card_model.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/presentation/view/smart_card_list_screen.dart';
import 'package:smartcard_flutter/features/subscription_screen/data/models/subscription_model.dart';

class _TestHttpOverrides extends HttpOverrides {}

class _FakeProfessionService extends ProfessionService {
  List<ProfessionItem> catalogToReturn;
  Object? fetchError;
  Object? saveError;
  final List<List<int>> savedCalls = [];
  List<ProfessionItem> storedCardProfessions = [];

  _FakeProfessionService({
    List<ProfessionItem>? catalog,
  }) : catalogToReturn = catalog ?? kDefaultProfessionsCatalog;

  @override
  Future<ProfessionCatalogResult> fetchProfessions({
    String? query,
    String? category,
    bool forceRefresh = false,
  }) async {
    if (fetchError != null) {
      throw fetchError!;
    }
    final q = (query ?? '').trim().toLowerCase();
    final filtered = q.isEmpty
        ? catalogToReturn
        : catalogToReturn
            .where((p) =>
                p.name.toLowerCase().contains(q) ||
                p.category.toLowerCase().contains(q) ||
                (p.subtitle ?? '').toLowerCase().contains(q))
            .toList();
    return ProfessionCatalogResult(professions: filtered);
  }

  @override
  Future<List<ProfessionItem>> fetchCardProfessions({
    required String userId,
    required int cardId,
  }) async {
    return storedCardProfessions;
  }

  @override
  Future<List<ProfessionItem>> saveCardProfessions({
    required String userId,
    required int cardId,
    required List<int> professionIds,
  }) async {
    if (saveError != null) {
      throw saveError!;
    }
    savedCalls.add(List<int>.from(professionIds));
    storedCardProfessions = [
      for (int i = 0; i < professionIds.length; i++)
        catalogToReturn
            .firstWhere((p) => p.id == professionIds[i])
            .copyWith(position: i + 1),
    ];
    return storedCardProfessions;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = _TestHttpOverrides();

  final sampleUser = UserModel(
    id: '1069',
    firstName: 'Kunju',
    lastName: 'Wjaiiz',
    email: 'kunju@example.com',
    phone: '8086750402',
    address: 'Vyttila Hub',
    district: 'ERNAKULAM',
    state: 'KERALA',
    pincode: '680734',
  );

  final card1 = CardModel(
    userId: 201,
    cardId: 201,
    workProfileId: 201,
    accountUserId: 1069,
    cardNo: 1,
    name: 'Kunju Wjaiiz',
    companyName: '',
    phone: '8086750402',
    email: 'kunju@example.com',
    qrCode: '',
    isPrimary: true,
    tabLabel: 'Card 1',
    captionName: 'Kunju Wjaiiz',
    designation: 'Software Consultant',
    businessLocation: const BusinessLocationData(
      latitude: 9.9675,
      longitude: 76.3186,
      address: 'Vyttila Hub, Ernakulam',
      businessName: 'Vyttila Hub',
    ),
  );

  final orgCard = CardModel(
    userId: 301,
    cardId: 301,
    workProfileId: 301,
    accountUserId: 1069,
    cardNo: 2,
    name: 'Enterprise Staff',
    companyName: 'Acme Corp',
    phone: '8086750402',
    email: 'corp@example.com',
    qrCode: '',
    isPrimary: false,
    tabLabel: 'Acme Corp',
    captionName: 'Acme Corp',
    isOrganization: true,
  );

  final details = CardProfileDetails(
    firstName: 'Kunju',
    lastName: 'Wjaiiz',
    companyName: '',
    designation: 'Software Consultant',
    address: 'THRISSUR, KERALA',
    pincode: '680734',
    district: 'Thrissur',
    state: 'Kerala',
    email: 'kunju@example.com',
    phone: '8086750402',
    businessLocation: const BusinessLocationData(
      latitude: 9.9675,
      longitude: 76.3186,
      address: 'Vyttila Hub',
      businessName: 'Vyttila Hub',
    ),
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GoogleFonts.config.allowRuntimeFetching = false;
    dotenv.loadFromString(
      envString:
          'USE_LOCAL_BACKEND=false\nBASE_URL=https://thesmartcards.in\nAPI_BASE_URL=https://thesmartcards.in/api\n',
    );
  });

  group('CardProfessionsViewModel & Directory Search Sync', () {
    test('Enforces 2-3 selection limits, saves to backend mock & SharedPreferences',
        () async {
      final fakeService = _FakeProfessionService();
      final container = ProviderContainer(
        overrides: [
          authViewModelProvider.overrideWith(() => _StubAuthVm(sampleUser)),
          profileViewModelProvider.overrideWith(() => _StubProfileVm(sampleUser)),
          cardViewModelProvider
              .overrideWith(() => _StubCardVm([card1], details)),
          cardProfessionsProvider
              .overrideWith(() => CardProfessionsViewModel(fakeService)),
        ],
      );
      addTearDown(container.dispose);

      container.read(cardProfessionsProvider);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      final vm = container.read(cardProfessionsProvider.notifier);

      // Too few (<2) rejected cleanly
      final tooFew = await vm.saveProfessionsForCard(
        201,
        [kDefaultProfessionsCatalog[0]],
      );
      expect(tooFew.success, isFalse);
      expect(tooFew.error, contains('at least 2'));
      expect(fakeService.savedCalls, isEmpty);

      // Valid 3 professions persist cleanly
      final selected3 = kDefaultProfessionsCatalog.take(3).toList();
      final okRes = await vm.saveProfessionsForCard(201, selected3);
      expect(okRes.success, isTrue);
      expect(fakeService.savedCalls.single, [1, 2, 3]);

      final state = container.read(cardProfessionsProvider);
      expect(state.professionsForKey(201).length, 3);

      // Verify SharedPreferences persistence
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('card_professions_v1_1069');
      expect(raw, isNotNull);
      final decoded = jsonDecode(raw!) as Map<String, dynamic>;
      expect((decoded['201'] as List).length, 3);

      // Adding a 4th inline hits max limit
      final fourthRes = await vm.addInlineProfession(
        201,
        kDefaultProfessionsCatalog[3],
      );
      expect(fourthRes.hitMaxLimit, isTrue);
      expect(fourthRes.added, isFalse);
    });

    test('NearbyDirectoryViewModel indexes selected card professions into search & categories',
        () {
      const settingsState = CardSearchSettingsState(
        userId: '1069',
        preferences: {
          201: CardSearchPreference(
            cardKey: 201,
            isSearchEnabled: true,
          ),
        },
      );
      final profState = CardProfessionsState(
        userId: '1069',
        professionsByCard: {
          201: [
            kDefaultProfessionsCatalog[0], // Software Engineer
            kDefaultProfessionsCatalog[1], // Web Designer
          ],
        },
      );

      final ownContacts = NearbyDirectoryViewModel.buildOwnSearchableCardContacts(
        cards: [card1],
        searchSettings: settingsState,
        cardProfessions: profState,
        ownerUser: sampleUser,
      );
      expect(ownContacts.length, 1);
      expect(
        ownContacts.first.corporateTags,
        containsAll(['Software Engineer', 'Web Designer']),
      );

      final candidates = NearbyDirectoryViewModel.buildDirectoryCandidates(
        directoryContacts: ownContacts,
        deviceContacts: const [],
        ownUserId: '1069',
      );
      final cats = NearbyDirectoryViewModel.buildAvailableCategories(candidates);
      expect(cats, containsAll(['Software Engineer', 'Web Designer']));

      final matched = NearbyDirectoryViewModel.filterAndRankEntries(
        candidates: candidates,
        centerLat: 9.9675,
        centerLng: 76.3186,
        radiusKm: 10.0,
        searchQuery: 'Web Designer',
      );
      expect(matched.smartCards.length, 1);
    });
  });

  group('Manage Card PROFESSIONS Card & SelectProfessionsScreen Flow', () {
    testWidgets(
        'Disabled card hides PROFESSIONS & Search Categories; Enabled shows PROFESSIONS without quick-add pills',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final fakeService = _FakeProfessionService();

      // 1. Disabled card must NOT show PROFESSIONS or Search Categories
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authViewModelProvider.overrideWith(() => _StubAuthVm(sampleUser)),
            profileViewModelProvider.overrideWith(() => _StubProfileVm(sampleUser)),
            cardViewModelProvider
                .overrideWith(() => _StubCardVm([card1, orgCard], details)),
            cardProfessionsProvider
                .overrideWith(() => CardProfessionsViewModel(fakeService)),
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

      expect(
        find.byKey(const ValueKey<String>('card_professions_section_201')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('map_enable_search_link')),
        findsNothing,
      );

      // 2. Enabled card shows PROFESSIONS directly below MAP LOCATION without quick-add pills or Search Categories
      SharedPreferences.setMockInitialValues({
        'directory_card_search_settings_v1_1069': jsonEncode({
          '201': {'cardKey': 201, 'isSearchEnabled': true},
        }),
      });

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            authViewModelProvider.overrideWith(() => _StubAuthVm(sampleUser)),
            profileViewModelProvider.overrideWith(() => _StubProfileVm(sampleUser)),
            cardViewModelProvider
                .overrideWith(() => _StubCardVm([card1, orgCard], details)),
            cardProfessionsProvider
                .overrideWith(() => CardProfessionsViewModel(fakeService)),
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

      expect(
        find.byKey(const ValueKey<String>('card_professions_section_201')),
        findsOneWidget,
      );
      expect(find.text('PROFESSIONS'), findsOneWidget);
      expect(find.text('Select 2-3 Professions'), findsOneWidget);
      expect(find.text('0/3 Selected (Select 2-3)'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('map_enable_search_link')),
          findsNothing);
      expect(find.text('Search Categories'), findsNothing);
      expect(find.text('+ Doctor'), findsNothing);
      expect(find.text('+ Advocate'), findsNothing);
      expect(find.text('+ Architect'), findsNothing);
      expect(find.text('+ Photographer'), findsNothing);

      // Inline search still works cleanly to add up to 3
      final inlineSearch = find.byKey(
        const ValueKey<String>('card_professions_inline_search_201'),
      );
      await Scrollable.ensureVisible(
        inlineSearch.evaluate().first,
        alignment: 0.35,
      );
      await tester.pump(const Duration(milliseconds: 100));

      await tester.enterText(inlineSearch, 'Software Engineer');
      await tester.pump(const Duration(milliseconds: 150));
      final swTile = find.text('Software Engineer').last;
      await Scrollable.ensureVisible(swTile.evaluate().first, alignment: 0.45);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(swTile);
      await tester.pump(const Duration(milliseconds: 150));

      await tester.enterText(inlineSearch, 'Web Designer');
      await tester.pump(const Duration(milliseconds: 150));
      final webTile = find.text('Web Designer').last;
      await Scrollable.ensureVisible(webTile.evaluate().first, alignment: 0.45);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(webTile);
      await tester.pump(const Duration(milliseconds: 200));

      expect(fakeService.savedCalls.length, 1);
      expect(find.text('2/3 Selected'), findsOneWidget);

      await Scrollable.ensureVisible(
        inlineSearch.evaluate().first,
        alignment: 0.35,
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.enterText(inlineSearch, 'Architect');
      await tester.pump(const Duration(milliseconds: 150));
      final archTile = find.text('Architect').last;
      await Scrollable.ensureVisible(archTile.evaluate().first, alignment: 0.45);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(archTile);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('3/3 Selected (Maximum 3)'), findsOneWidget);

      // Organization card hides PROFESSIONS section
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            authViewModelProvider.overrideWith(() => _StubAuthVm(sampleUser)),
            profileViewModelProvider.overrideWith(() => _StubProfileVm(sampleUser)),
            cardViewModelProvider
                .overrideWith(() => _StubCardVm([card1, orgCard], details)),
            cardProfessionsProvider
                .overrideWith(() => CardProfessionsViewModel(fakeService)),
            subscriptionViewModelProvider.overrideWith(() => _StubSubVm()),
            contactNotifierProvider.overrideWith(() => ContactNotifier()),
            contactViewModelProvider.overrideWith(() => ContactViewModel()),
            themeViewModelProvider.overrideWith(() => ThemeViewModel()),
          ],
          child: MaterialApp(
            home: ManageCardsScreen(initialCard: orgCard),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      expect(
        find.byKey(const ValueKey<String>('card_professions_section_301')),
        findsNothing,
      );
    });

    testWidgets(
        'Enabling card toggle on MY CARDS animates to SelectProfessionsScreen & saves back',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final fakeService = _FakeProfessionService();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authViewModelProvider.overrideWith(() => _StubAuthVm(sampleUser)),
            profileViewModelProvider.overrideWith(() => _StubProfileVm(sampleUser)),
            cardViewModelProvider
                .overrideWith(() => _StubCardVm([card1], details)),
            cardProfessionsProvider
                .overrideWith(() => CardProfessionsViewModel(fakeService)),
            subscriptionViewModelProvider.overrideWith(() => _StubSubVm()),
            themeViewModelProvider.overrideWith(() => ThemeViewModel()),
          ],
          child: const MaterialApp(
            home: SmartCardListScreen(isTab: true),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));

      await tester.tap(
        find.byKey(const ValueKey<String>('card_search_enable_toggle_201')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));

      // Navigated directly to SelectProfessionsScreen via animated transition
      expect(find.byType(SelectProfessionsScreen), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('profession_option_1')));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byKey(const ValueKey<String>('profession_option_2')));
      await tester.pump(const Duration(milliseconds: 150));

      await tester.tap(
        find.byKey(const ValueKey<String>('select_professions_confirm_btn')),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 450));

      expect(fakeService.savedCalls.single, [1, 2]);
      expect(find.byType(SelectProfessionsScreen), findsNothing);
      expect(find.text('Enabled'), findsOneWidget);
    });

    testWidgets(
        'SelectProfessionsScreen handles search, 2-3 limits, backend save & PageRouteBuilder pop',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final fakeService = _FakeProfessionService();

      SharedPreferences.setMockInitialValues({
        'directory_card_search_settings_v1_1069': jsonEncode({
          '201': {'cardKey': 201, 'isSearchEnabled': true},
        }),
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authViewModelProvider.overrideWith(() => _StubAuthVm(sampleUser)),
            profileViewModelProvider.overrideWith(() => _StubProfileVm(sampleUser)),
            cardViewModelProvider
                .overrideWith(() => _StubCardVm([card1], details)),
            cardProfessionsProvider
                .overrideWith(() => CardProfessionsViewModel(fakeService)),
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

      final addBtn = find.byKey(const ValueKey<String>('card_professions_add_btn_201'));
      await tester.ensureVisible(addBtn);
      await tester.tap(addBtn);
      await tester.pumpAndSettle();

      expect(find.byType(SelectProfessionsScreen), findsOneWidget);
      expect(find.text('Select Professions'), findsOneWidget);
      expect(
        find.text('Select 2 to 3 professions that fit you (Max 3)'),
        findsOneWidget,
      );
      expect(find.text('Select at least 2 professions (0/3)'), findsOneWidget);

      // Select 1st profession -> confirm button still disabled
      await tester.tap(find.byKey(const ValueKey<String>('profession_option_1')));
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('Selected (1 of 3)'), findsOneWidget);
      expect(find.text('Select at least 2 professions (1/3)'), findsOneWidget);

      // Select 2nd & 3rd -> Confirm enabled cleanly
      await tester.tap(find.byKey(const ValueKey<String>('profession_option_2')));
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('Confirm Professions (2 Selected)'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('profession_option_3')));
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('Selected (3 of 3)'), findsOneWidget);
      expect(find.text('Confirm Professions (3 Selected)'), findsOneWidget);

      // Attempting 4th shows max-3 SnackBar
      await tester.tap(find.byKey(const ValueKey<String>('profession_option_4')));
      await tester.pump(const Duration(milliseconds: 150));
      expect(
        find.text('You can select a maximum of 3 professions'),
        findsOneWidget,
      );

      // Debounced search filter
      await tester.enterText(
        find.byKey(const ValueKey<String>('select_professions_search_field')),
        'Doctor',
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Doctor / Medical Specialist'), findsOneWidget);
      expect(find.text('Civil Engineer'), findsNothing);

      // Clear search & save
      await tester.tap(find.byKey(const ValueKey<String>('select_professions_confirm_btn')));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      expect(fakeService.savedCalls.last, [1, 2, 3]);
      expect(find.byType(SelectProfessionsScreen), findsNothing);
      expect(find.text('Software Engineer'), findsOneWidget);
      expect(find.text('Web Designer'), findsOneWidget);
      expect(find.text('Business Consultant'), findsOneWidget);
      expect(find.text('3/3 Selected (Maximum 3)'), findsOneWidget);
    });

    testWidgets('SelectProfessionsScreen displays error state & Retry when catalog fails',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final failingService = _FakeProfessionService()
        ..fetchError = Exception('Network offline');

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authViewModelProvider.overrideWith(() => _StubAuthVm(sampleUser)),
            profileViewModelProvider.overrideWith(() => _StubProfileVm(sampleUser)),
            cardViewModelProvider
                .overrideWith(() => _StubCardVm([card1], details)),
            cardProfessionsProvider
                .overrideWith(() => CardProfessionsViewModel(failingService)),
          ],
          child: const MaterialApp(
            home: SelectProfessionsScreen(cardKey: 201),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('Could not load professions'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      // Recover after retry
      failingService.fetchError = null;
      await tester.tap(find.text('Retry'));
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('Software Engineer'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Marketing Manager'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Marketing Manager'), findsOneWidget);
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
          linkedCards: 1,
          isActive: true,
        ),
      );

  @override
  Future<void> fetchSubscription(String userId) async {}
}
