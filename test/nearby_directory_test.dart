import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartcard_flutter/core/di/app_di.dart';
import 'package:smartcard_flutter/core/services/google_places_service.dart';
import 'package:smartcard_flutter/core/services/location_helper.dart';
import 'package:smartcard_flutter/core/widgets/global_bottom_nav.dart';
import 'package:smartcard_flutter/core/widgets/master_app_bar.dart';
import 'package:smartcard_flutter/features/contacts_screen/data/models/app_contact.dart';
import 'package:smartcard_flutter/features/contacts_screen/data/models/scanned_contact_model.dart';
import 'package:smartcard_flutter/features/home_screen/presentation/view/home_screen.dart';
import 'package:smartcard_flutter/features/profile_screen/data/models/user_model.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/data/models/card_model.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _TestHttpOverrides extends HttpOverrides {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = _TestHttpOverrides();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  // Search center: Edappally, Kochi (10.0261, 76.3125)
  const double centerLat = 10.0261;
  const double centerLng = 76.3125;

  ScannedContactModel makeContact({
    required String id,
    required String name,
    required String phone,
    String company = '',
    String designation = '',
    String address = '',
    String source = 'scanned',
    bool isMatched = false,
    String? matchedUserId,
    double? lat,
    double? lng,
  }) {
    return ScannedContactModel(
      id: id,
      name: name,
      company: company,
      designation: designation,
      phone: phone,
      email: '',
      website: '',
      address: address,
      socialLinks: const [],
      source: source,
      isMatched: isMatched,
      matchedUserId: matchedUserId,
      businessLocation: (lat != null && lng != null)
          ? BusinessLocationData(
              latitude: lat,
              longitude: lng,
              address: address,
              businessName: company.isNotEmpty ? company : name,
            )
          : null,
      createdAt: DateTime(2026, 12, 20),
    );
  }

  group('NearbyDirectoryViewModel Logic & Ranking Tests', () {
    test('Filters strictly by 10 km default, then 25 km and 50 km, ranking SmartCard users first', () {
      // ~3.5 km away (SmartCard business user)
      final smartNear = makeContact(
        id: 'sc_1',
        name: 'Arun Tech',
        phone: '9876500001',
        company: 'Pixel Studio',
        designation: 'UI Designer',
        address: 'Kadavanthra, Kochi',
        source: 'smart_card',
        isMatched: true,
        matchedUserId: 'u1',
        lat: 9.9950,
        lng: 76.2990,
      );

      // ~1.8 km away (Regular contact - closer in distance, MUST still be Priority 2 below SmartCards)
      final regularCloser = makeContact(
        id: 'phone_2',
        name: 'Babu Plumber',
        phone: '9876500002',
        company: 'Home Care',
        designation: 'Plumber',
        address: 'Palarivattom, Kochi',
        source: 'phone',
        lat: 10.0105,
        lng: 76.3065,
      );

      // ~7.2 km away (Regular contact)
      final regularMid = makeContact(
        id: 'phone_3',
        name: 'Chitra Bakery',
        phone: '9876500003',
        company: 'Fresh Bakes',
        designation: 'Bakery',
        address: 'Kakkanad, Kochi',
        source: 'phone',
        lat: 10.0159,
        lng: 76.3770,
      );

      // ~16 km away (SmartCard business user outside 10 km, inside 25 km)
      final smartAt16Km = makeContact(
        id: 'sc_4',
        name: 'Divya Dental',
        phone: '9876500004',
        company: 'Smile Clinic',
        designation: 'Dentist',
        address: 'Aluva Town',
        source: 'smart_card',
        isMatched: true,
        matchedUserId: 'u4',
        lat: 10.1650,
        lng: 76.3520,
      );

      // ~38 km away (Inside 50 km, outside 25 km)
      final regularAt38Km = makeContact(
        id: 'phone_5',
        name: 'Ebin Logistics',
        phone: '9876500005',
        company: 'Fast Freight',
        designation: 'Transport',
        address: 'Angamaly South',
        source: 'phone',
        lat: 10.3650,
        lng: 76.3850,
      );

      final candidates = NearbyDirectoryViewModel.buildDirectoryCandidates(
        directoryContacts: [
          regularCloser,
          smartNear,
          smartAt16Km,
          regularMid,
          regularAt38Km,
        ],
        deviceContacts: const [],
      );

      // 1. Default 10 km radius
      final res10 = NearbyDirectoryViewModel.filterAndRankEntries(
        candidates: candidates,
        centerLat: centerLat,
        centerLng: centerLng,
        radiusKm: 10.0,
      );

      expect(res10.smartCards.map((e) => e.contact.name).toList(), ['Arun Tech']);
      expect(
        res10.regular.map((e) => e.contact.name).toList(),
        ['Babu Plumber', 'Chitra Bakery'],
      );
      expect(res10.regular.first.distanceKm, lessThan(res10.regular.last.distanceKm));

      // 2. Expanded to 25 km includes Divya Dental (~16 km)
      final res25 = NearbyDirectoryViewModel.filterAndRankEntries(
        candidates: candidates,
        centerLat: centerLat,
        centerLng: centerLng,
        radiusKm: 25.0,
      );
      expect(
        res25.smartCards.map((e) => e.contact.name).toList(),
        ['Arun Tech', 'Divya Dental'],
      );
      expect(res25.regular.length, 2);

      // 3. Expanded to 50 km includes Ebin Logistics (~38 km)
      final res50 = NearbyDirectoryViewModel.filterAndRankEntries(
        candidates: candidates,
        centerLat: centerLat,
        centerLng: centerLng,
        radiusKm: 50.0,
      );
      expect(res50.regular.length, 3);
      expect(res50.regular.last.contact.name, 'Ebin Logistics');

      // 4. Category / keyword filtering
      final filteredDesigner = NearbyDirectoryViewModel.filterAndRankEntries(
        candidates: candidates,
        centerLat: centerLat,
        centerLng: centerLng,
        radiusKm: 50.0,
        searchQuery: 'Dentist',
      );
      expect(filteredDesigner.smartCards.length, 1);
      expect(filteredDesigner.smartCards.first.contact.name, 'Divya Dental');
      expect(filteredDesigner.regular, isEmpty);
    });

    test('Deduplicates SmartCard contact when also present in native device contacts', () {
      final smartCard = makeContact(
        id: 'matched_u99',
        name: 'Kiran Builders',
        phone: '+91 98950 12345',
        company: 'Kiran Infra',
        designation: 'Builder',
        source: 'phone',
        isMatched: true,
        matchedUserId: 'u99',
        lat: 10.0200,
        lng: 76.3100,
      );

      final nativeDup = AppContact(
        id: 'dev_99',
        displayName: 'Kiran Mobile',
        phones: [ContactPhone(number: '9895012345')],
      );

      final candidates = NearbyDirectoryViewModel.buildDirectoryCandidates(
        directoryContacts: [smartCard],
        deviceContacts: [nativeDup],
      );

      expect(candidates.length, 1);
      expect(candidates.first.isSmartCardUser, isTrue);
      expect(candidates.first.appContact?.id, 'dev_99');
    });

    test('GooglePlacesService parses contact fields, enforces 10 km radius, and falls back when contact fields are rejected', () async {
      int callCount = 0;
      final mockClient = MockClient((request) async {
        callCount++;
        final fieldMask = request.headers['X-Goog-FieldMask'] ?? '';
        if (callCount == 1 && fieldMask.contains('nationalPhoneNumber')) {
          return http.Response(
            jsonEncode({
              'error': {'message': 'Invalid field mask'}
            }),
            400,
          );
        }
        return http.Response(
          jsonEncode({
            'places': [
              {
                'id': 'place_near_1',
                'displayName': {'text': 'Kochi Plumbing Works'},
                'formattedAddress': 'Edappally, Kochi',
                'location': {'latitude': 10.0280, 'longitude': 76.3130},
                'types': ['plumber', 'point_of_interest'],
                'primaryTypeDisplayName': {'text': 'Plumber'},
                'rating': 4.6,
                'userRatingCount': 42,
                'nationalPhoneNumber': '0484 2345678',
                'websiteUri': 'https://kochiplumbing.example.com',
              },
              {
                'id': 'place_far_2',
                'displayName': {'text': 'Thrissur Plumber'},
                'formattedAddress': 'Thrissur',
                'location': {'latitude': 10.5276, 'longitude': 76.2144},
                'types': ['plumber'],
              },
            ],
          }),
          200,
        );
      });

      final service = GooglePlacesService(client: mockClient, apiKey: 'test-key');
      final results = await service.searchPlacesByText(
        query: 'Plumber',
        biasLat: centerLat,
        biasLng: centerLng,
        maxDistanceMeters: 10000.0,
        includeContactDetails: true,
      );

      // Retried cleanly on base field mask & strictly excluded >10 km result
      expect(callCount, 2);
      expect(results.length, 1);
      expect(results.first.name, 'Kochi Plumbing Works');
      expect(results.first.categoryLabel, 'Plumber');
      expect(results.first.phoneNumber, '0484 2345678');
      expect(results.first.websiteUrl, 'https://kochiplumbing.example.com');
    });

    test('dedupeGooglePlacesAgainstContacts filters duplicates matching phone or name+location', () {
      final smartCard = NearbyDirectoryEntry(
        contact: makeContact(
          id: 'sc_dup',
          name: 'Pixel Studio',
          phone: '9876500001',
          source: 'smart_card',
          isMatched: true,
          matchedUserId: 'u_dup',
          lat: 10.0200,
          lng: 76.3100,
        ),
        isSmartCardUser: true,
        distanceKm: 0.7,
        latitude: 10.0200,
        longitude: 76.3100,
        locationLabel: 'Edappally',
        category: 'Designer',
        hasExplicitMapLocation: true,
      );

      final places = [
        const NearbyPlaceItem(
          id: 'gp_dup_phone',
          name: 'Pixel Other Branch',
          address: 'Edappally',
          latitude: 10.0300,
          longitude: 76.3200,
          distanceMeters: 1200,
          phoneNumber: '+91 98765 00001',
        ),
        const NearbyPlaceItem(
          id: 'gp_unique',
          name: 'Quick Fix Plumbing',
          address: 'Palarivattom, Kochi',
          latitude: 10.0080,
          longitude: 76.3060,
          distanceMeters: 2100,
          primaryTypeLabel: 'Plumber',
        ),
      ];

      final filtered = NearbyDirectoryViewModel.dedupeGooglePlacesAgainstContacts(
        places: places,
        smartCards: [smartCard],
        regular: const [],
      );

      expect(filtered.map((p) => p.id).toList(), ['gp_unique']);
    });

    test('Category selection merges SmartCard categories and filters directory query cleanly', () {
      final smartCustom = makeContact(
        id: 'sc_custom',
        name: 'Asha Legal',
        phone: '9876599999',
        company: 'Asha Associates',
        designation: 'Patent Attorney',
        source: 'smart_card',
        isMatched: true,
        matchedUserId: 'u_custom',
        lat: 10.0210,
        lng: 76.3110,
      );

      final regularNonSmart = makeContact(
        id: 'reg_100',
        name: 'Regular Local Contact',
        phone: '9876577777',
        company: 'LocalMart',
        designation: 'Shopkeeper',
        source: 'phone',
        lat: 10.0230,
        lng: 76.3115,
      );

      final smartBusinessFallback = makeContact(
        id: 'sc_placeholder',
        name: 'Member Fallback',
        phone: '9876588888',
        company: '',
        designation: 'Business Card',
        source: 'smart_card',
        isMatched: true,
        matchedUserId: 'u_placeholder',
        lat: 10.0220,
        lng: 76.3120,
      );

      final dirtyGibberish = makeContact(
        id: 'sc_dirty',
        name: 'Dirty Contact',
        phone: '9876599999',
        company: 'Techie Hybrid Solutons',
        designation: ',Nnznn',
        source: 'smart_card',
        isMatched: true,
        matchedUserId: 'u_dirty',
        lat: 10.0225,
        lng: 76.3125,
      );

      final candidates = NearbyDirectoryViewModel.buildDirectoryCandidates(
        directoryContacts: [
          smartCustom,
          smartBusinessFallback,
          dirtyGibberish,
          regularNonSmart,
        ],
        deviceContacts: const [],
      );

      final categories = NearbyDirectoryViewModel.buildAvailableCategories(candidates);
      expect(categories.first, kSmartCardMemberCategory);
      expect(categories, contains('Plumber'));
      expect(categories, contains('Chartered Accountant'));
      expect(categories, contains('Patent Attorney'));
      expect(categories, isNot(contains('Business Card')));
      expect(categories, isNot(contains(',Nnznn')));
      expect(categories, isNot(contains('Techie Hybrid Solutons')));
      expect(ScannedContactModel.isGenericCategoryLabel(',Nnznn'), isTrue);
      expect(ScannedContactModel.isGenericCategoryLabel('Nnznn'), isTrue);
      expect(ScannedContactModel.isGenericCategoryLabel('CEO'), isFalse);
      expect(smartBusinessFallback.categoryLabel, isEmpty);

      final smartCardOnlyMatches = NearbyDirectoryViewModel.filterAndRankEntries(
        candidates: candidates,
        centerLat: centerLat,
        centerLng: centerLng,
        radiusKm: 10.0,
        selectedCategory: kSmartCardMemberCategory,
      );
      expect(smartCardOnlyMatches.smartCards.length, 3);
      expect(smartCardOnlyMatches.regular, isEmpty);

      final match = NearbyDirectoryViewModel.filterAndRankEntries(
        candidates: candidates,
        centerLat: centerLat,
        centerLng: centerLng,
        radiusKm: 10.0,
        selectedCategory: 'Patent Attorney',
      );
      expect(match.smartCards.length, 1);
      expect(match.smartCards.first.contact.name, 'Asha Legal');

      expect(
        NearbyDirectoryViewModel.combinedGoogleSearchQuery('', kSmartCardMemberCategory),
        isEmpty,
      );
      expect(
        NearbyDirectoryViewModel.combinedGoogleSearchQuery('', 'Plumber'),
        'Plumber',
      );
      expect(
        NearbyDirectoryViewModel.combinedGoogleSearchQuery('Kochi', 'Plumber'),
        'Plumber Kochi',
      );

      final regProfile = UserModel(
        id: 'reg1',
        firstName: 'Reena',
        lastName: 'Joy',
        address: 'Ravindran Road, Kadavanthra',
        district: 'Ernakulam',
        state: 'Kerala',
        pincode: '682020',
      );
      final regDefault = NearbyDirectoryViewModel.extractProfileDefaultLocation(
        user: regProfile,
      );
      expect(regDefault, isNotNull);
      expect(regDefault!.shortLabel, 'Ernakulam, Kerala');
      expect(regDefault.fullQuery, contains('682020'));

      final capsProfile = UserModel(
        id: 'reg2',
        firstName: 'Reena',
        lastName: 'Joy',
        address: 'Anuu Davis Vaikkom',
        district: 'ERNAKULAM',
        state: 'KERALA',
        pincode: '682024',
      );
      final capsDefault = NearbyDirectoryViewModel.extractProfileDefaultLocation(
        user: capsProfile,
        cardDetails: CardProfileDetails(
          city: 'Palakkad',
          district: 'Palakkad',
          state: 'Kerala',
          pincode: '678001',
        ),
      );
      expect(capsDefault, isNotNull);
      expect(capsDefault!.shortLabel, 'Ernakulam, Kerala');
      expect(capsDefault.postalQuery, contains('682024'));
      expect(capsDefault.fullQuery, contains('ERNAKULAM'));

      final cityProfile = UserModel(
        id: 'reg3',
        city: 'Kakkanad',
        district: 'ERNAKULAM',
        state: 'KERALA',
        pincode: '682030',
      );
      final cityDefault = NearbyDirectoryViewModel.extractProfileDefaultLocation(
        user: cityProfile,
      );
      expect(cityDefault, isNotNull);
      expect(cityDefault!.shortLabel, 'Kakkanad, Ernakulam');
    });
  });

  group('Dashboard Nearby Directory UI & Responsiveness Tests', () {
    late ContactNotifier contactNotifier;
    late ContactViewModel contactViewModel;
    late DashboardViewModel dashboardViewModel;
    late ThemeViewModel themeViewModel;
    late _QuietAuthViewModel authViewModel;
    late _QuietProfileViewModel profileViewModel;
    late _QuietCardViewModel cardViewModel;
    late _QuietMessageViewModel messageViewModel;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      GoogleFonts.config.allowRuntimeFetching = false;
      dotenv.loadFromString(
        envString:
            'USE_LOCAL_BACKEND=false\nBASE_URL=https://thesmartcards.in\nAPI_BASE_URL=https://thesmartcards.in/api\n',
      );
      contactNotifier = ContactNotifier();
      contactNotifier.setContactsForTesting([
        AppContact(
          id: '1',
          displayName: 'Regular User Nearby',
          company: 'Local Shop',
          jobTitle: 'Electrician',
          phones: [ContactPhone(number: '9876543210')],
        ),
      ]);
      contactViewModel = ContactViewModel();
      dashboardViewModel = DashboardViewModel();
      themeViewModel = ThemeViewModel();
      authViewModel = _QuietAuthViewModel();
      profileViewModel = _QuietProfileViewModel();
      cardViewModel = _QuietCardViewModel();
      messageViewModel = _QuietMessageViewModel();
    });

    Widget buildDashboardHarness(NearbyDirectoryViewModel nearbyVm) {
      return ProviderScope(
        overrides: [
          contactNotifierProvider.overrideWith(() => contactNotifier),
          contactViewModelProvider.overrideWith(() => contactViewModel),
          dashboardViewModelProvider.overrideWith(() => dashboardViewModel),
          themeViewModelProvider.overrideWith(() => themeViewModel),
          authViewModelProvider.overrideWith(() => authViewModel),
          profileViewModelProvider.overrideWith(() => profileViewModel),
          cardViewModelProvider.overrideWith(() => cardViewModel),
          messageViewModelProvider.overrideWith(() => messageViewModel),
          nearbyDirectoryViewModelProvider.overrideWith(() => nearbyVm),
        ],
        child: MaterialApp(
          home: Scaffold(
            extendBody: true,
            extendBodyBehindAppBar: true,
            appBar: const MasterAppBar(
              titleText: 'Dashboard',
              showBackButton: false,
              showThemeToggle: false,
            ),
            body: HomeDashboardBody(
              onProfileTap: () {},
              onScanTap: () {},
              onShareTap: () {},
              isActive: false,
            ),
            bottomNavigationBar: const GlobalBottomNav(),
          ),
        ),
      );
    }

    testWidgets('Renders sticky location header, 10 km badge, search bar cleanly on Mobile and Desktop',
        (tester) async {
      final nearbyVm = NearbyDirectoryViewModel();

      // Test Mobile viewport (390x844)
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(buildDashboardHarness(nearbyVm));
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('Dashboard'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('change_location_button')),
        findsNothing,
      );
      expect(find.text('Change Location'), findsNothing);
      expect(find.text('Change Location on Map'), findsNothing);
      expect(
        find.byKey(const ValueKey<String>('radius_filter_badge')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('category_filter_button')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('dashboard_directory_search_field')),
        findsOneWidget,
      );
      expect(
        find.text('Search contacts, name, or profession...'),
        findsOneWidget,
      );
      expect(find.text('10 km'), findsOneWidget);

      // Default Dashboard shows normal Dashboard sections and hides nearby directory list
      expect(find.text('Manage Card'), findsOneWidget);
      expect(find.text('Statistics'), findsOneWidget);
      expect(find.text('Contacts Nearby'), findsNothing);
      expect(find.text('No contacts found within 10 km.'), findsNothing);

      // Typing a query reveals filtered search results / 10 km empty state
      await tester.enterText(
        find.byKey(const ValueKey<String>('dashboard_directory_search_field')),
        'Plumber',
      );
      await tester.pump(const Duration(milliseconds: 250));

      expect(
        find.text('No contacts found within 10 km.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      // Test Desktop viewport (1280x900) with active search without overflow errors
      tester.view.physicalSize = const Size(1280, 900);
      final desktopVm = NearbyDirectoryViewModel();
      await tester.pumpWidget(buildDashboardHarness(desktopVm));
      await tester.pump(const Duration(milliseconds: 250));

      await tester.enterText(
        find.byKey(const ValueKey<String>('dashboard_directory_search_field')),
        'Plumber',
      );
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('Search Area'), findsOneWidget);
      expect(find.text('Change Location on Map'), findsNothing);
      expect(find.text('Change Location'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Displays registered profile location instead of pinned business card location',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final userWithBoth = UserModel(
        id: '1069',
        firstName: 'Reena Joy',
        lastName: '.S',
        email: 'reena@example.com',
        phone: '8086750402',
        address: 'Anuu Davis Vaikkom',
        pincode: '682024',
        district: 'ERNAKULAM',
        state: 'KERALA',
        businessLocation: const BusinessLocationData(
          latitude: 9.9718112,
          longitude: 76.3241089,
          address: 'Vyttila Hub',
          businessName: 'ANTZMEDIA SOLUTON',
          placeName: 'Vyttila Hub',
        ),
      );
      profileViewModel = _QuietProfileViewModel(userWithBoth);
      authViewModel = _QuietAuthViewModel(userWithBoth);

      final nearbyVm = NearbyDirectoryViewModel();
      await tester.pumpWidget(buildDashboardHarness(nearbyVm));
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('Ernakulam, Kerala'), findsOneWidget);
      expect(find.text('Vyttila Hub'), findsNothing);
      expect(find.text('Change Location'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Displays highlighted SmartCard section with Call, WhatsApp, View Card above regular list when searching',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final testVm = _PresetNearbyDirectoryViewModel(
        NearbyDirectoryState(
          locationLabel: 'Edappally, Kochi',
          radiusKm: 10.0,
          smartCardEntries: [
            NearbyDirectoryEntry(
              contact: makeContact(
                id: 'sc_10',
                name: 'Alpha Digital Studio',
                phone: '9876511111',
                company: 'Alpha Studio',
                designation: 'Branding Agency',
                address: 'Kadavanthra, Kochi',
                source: 'smart_card',
                isMatched: true,
                matchedUserId: '10',
                lat: 10.01,
                lng: 76.30,
              ),
              isSmartCardUser: true,
              distanceKm: 2.1,
              latitude: 10.01,
              longitude: 76.30,
              locationLabel: 'Kadavanthra, Kochi',
              category: 'Branding Agency',
              hasExplicitMapLocation: true,
            ),
          ],
          regularEntries: [
            NearbyDirectoryEntry(
              contact: makeContact(
                id: 'phone_20',
                name: 'Babu Hardware',
                phone: '9876522222',
                company: 'Babu Stores',
                designation: 'Hardware',
                address: 'Palarivattom, Kochi',
                source: 'phone',
                lat: 10.02,
                lng: 76.31,
              ),
              isSmartCardUser: false,
              distanceKm: 0.9,
              latitude: 10.02,
              longitude: 76.31,
              locationLabel: 'Palarivattom, Kochi',
              category: 'Hardware',
              hasExplicitMapLocation: false,
            ),
          ],
          googleBusinessPlaces: const [
            NearbyPlaceItem(
              id: 'gp_plumber_1',
              name: 'Metro Plumbing Services',
              address: 'NH Bypass, Vyttila, Kochi',
              latitude: 9.9670,
              longitude: 76.3180,
              distanceMeters: 3400,
              types: ['plumber'],
              primaryTypeLabel: 'Plumber',
              rating: 4.7,
              userRatingCount: 58,
              phoneNumber: '9847012345',
              websiteUrl: 'https://metroplumbing.example.com',
            ),
          ],
          totalDirectoryContacts: 2,
        ),
      );

      await tester.pumpWidget(buildDashboardHarness(testVm));
      await tester.pump(const Duration(milliseconds: 250));

      // Before searching, nearby results are hidden cleanly
      expect(find.text('SmartCard Business Users'), findsNothing);
      expect(find.text('Contacts Nearby'), findsNothing);
      expect(find.text('Google Maps Businesses'), findsNothing);

      // Enter 'Plumber' in Dashboard search field -> shows Priority 1/2/3 results!
      await tester.enterText(
        find.byKey(const ValueKey<String>('dashboard_directory_search_field')),
        'Plumber',
      );
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('SmartCard Business Users'), findsOneWidget);
      expect(find.text('SmartCard'), findsOneWidget);
      expect(find.text('Alpha Digital Studio'), findsOneWidget);
      expect(find.text('2.1 km'), findsOneWidget);
      expect(find.text('Call'), findsWidgets);
      expect(find.text('WhatsApp'), findsOneWidget);
      expect(find.text('View Card'), findsOneWidget);
      expect(find.text('Contacts Nearby'), findsOneWidget);
      expect(find.text('Babu Hardware'), findsOneWidget);
      expect(find.text('0.9 km'), findsOneWidget);

      // Priority 3: Google Maps Businesses (non-contacts) section
      expect(find.text('Google Maps Businesses'), findsOneWidget);
      expect(find.text('Metro Plumbing Services'), findsOneWidget);
      expect(find.text('Plumber'), findsWidgets);
      expect(find.text('★ 4.7 (58)'), findsOneWidget);
      expect(find.text('3.4 km'), findsOneWidget);
      expect(find.text('Website'), findsOneWidget);
      expect(find.text('Directions'), findsOneWidget);

      // Verify Priority 1 SmartCard > Priority 2 Contacts > Priority 3 Google Maps Businesses
      final smartY = tester.getTopLeft(find.text('Alpha Digital Studio')).dy;
      final regularY = tester.getTopLeft(find.text('Babu Hardware')).dy;
      final googleY = tester.getTopLeft(find.text('Metro Plumbing Services')).dy;
      expect(smartY, lessThan(regularY));
      expect(regularY, lessThan(googleY));
      expect(tester.takeException(), isNull);
    });
  });
}

class _PresetNearbyDirectoryViewModel extends NearbyDirectoryViewModel {
  final NearbyDirectoryState _preset;
  _PresetNearbyDirectoryViewModel(this._preset);

  @override
  NearbyDirectoryState build() => _preset;

  @override
  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  @override
  void setSelectedCategory(String? category) {
    final clean = category?.trim();
    final nextCat = (clean == null || clean.isEmpty) ? null : clean;
    state = state.copyWith(
      selectedCategory: nextCat,
      clearSelectedCategory: nextCat == null,
    );
  }
}

class _QuietAuthViewModel extends AuthViewModel {
  final UserModel? presetUser;
  _QuietAuthViewModel([this.presetUser]);

  @override
  AuthUiState build() => AuthUiState(
        status: AuthStatus.unauthenticated,
        currentUser: presetUser ??
            UserModel(
              id: '999',
              firstName: 'Teena',
              lastName: 'Davis',
              email: 'teena@example.com',
              phone: '8086750402',
            ),
      );
}

class _QuietProfileViewModel extends ProfileViewModel {
  final UserModel? presetUser;
  _QuietProfileViewModel([this.presetUser]);

  @override
  ProfileUiState build() => ProfileUiState(
        status: ProfileStatus.loaded,
        user: presetUser ??
            UserModel(
              id: '999',
              firstName: 'Teena',
              lastName: 'Davis',
              email: 'teena@example.com',
              phone: '8086750402',
            ),
      );
}

class _QuietCardViewModel extends CardViewModel {
  @override
  CardState build() => const CardState();
}

class _QuietMessageViewModel extends MessageViewModel {
  @override
  MessageState build() => const MessageState();
}
