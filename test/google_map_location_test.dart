import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smartcard_flutter/core/services/google_places_service.dart';
import 'package:smartcard_flutter/core/services/location_helper.dart';
import 'package:smartcard_flutter/features/contacts_screen/data/models/contact_model.dart';
import 'package:smartcard_flutter/features/my_cards_screen/presentation/view/mycards.dart';
import 'package:smartcard_flutter/features/profile_screen/data/models/user_model.dart';
import 'package:smartcard_flutter/features/profile_screen/presentation/view/google_map_location_screen.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/data/models/card_model.dart';

void main() {
  group('BusinessLocationData', () {
    test('serializes exact PUT /api/v1/users/:userId/profile payload', () {
      const data = BusinessLocationData(
        latitude: 10.0261,
        longitude: 76.3125,
        address: 'Edappally, Kochi, Kerala',
        businessName: 'ANTZMEDIA SOLUTON',
      );

      expect(data.toPayload(), {
        'businessLocation': {
          'latitude': 10.0261,
          'longitude': 76.3125,
          'address': 'Edappally, Kochi, Kerala',
          'businessName': 'ANTZMEDIA SOLUTON',
        },
      });
      expect(data.formattedCoordinates, '10.0261° N, 76.3125° E');
      expect(
        data.summaryDisplay,
        'Edappally, Kochi (10.0261° N, 76.3125° E)',
      );
    });

    test('parses nested and snake_case backend payloads cleanly', () {
      final parsed = BusinessLocationData.fromJson({
        'business_location': {
          'latitude': '10.0261',
          'longitude': 76.3125,
          'address': 'Edappally, Kochi, 682024',
          'business_name': 'ANTZMEDIA SOLUTON',
        },
      });

      expect(parsed, isNotNull);
      expect(parsed!.latitude, 10.0261);
      expect(parsed.longitude, 76.3125);
      expect(parsed.businessName, 'ANTZMEDIA SOLUTON');
      expect(parsed.summaryDisplay, 'Edappally, Kochi (10.0261° N, 76.3125° E)');
    });

    test('serializes and parses placeId, placeName, and googleReviewUrl cleanly', () {
      const withPlace = BusinessLocationData(
        latitude: 10.0261,
        longitude: 76.3125,
        address: 'Edappally, Kochi',
        businessName: 'ANTZMEDIA SOLUTON',
        placeId: 'places/ChIJ123456789',
        placeName: 'Antz Media Solutions',
      );

      final payload = withPlace.toPayload();
      expect(payload['businessLocation'], {
        'latitude': 10.0261,
        'longitude': 76.3125,
        'address': 'Edappally, Kochi',
        'businessName': 'ANTZMEDIA SOLUTON',
        'placeId': 'ChIJ123456789',
        'placeName': 'Antz Media Solutions',
        'googleReviewUrl': 'https://search.google.com/local/writereview?placeid=ChIJ123456789',
      });

      final roundTrip = BusinessLocationData.fromJson({
        'business_location': {
          'latitude': 10.0261,
          'longitude': 76.3125,
          'address': 'Edappally, Kochi',
          'business_name': 'ANTZMEDIA SOLUTON',
          'place_id': 'ChIJ123456789',
          'place_name': 'Antz Media Solutions',
        },
      });
      expect(roundTrip?.placeId, 'ChIJ123456789');
      expect(roundTrip?.placeName, 'Antz Media Solutions');
      expect(
        roundTrip?.googleReviewUrl,
        'https://search.google.com/local/writereview?placeid=ChIJ123456789',
      );
      expect(BusinessLocationData.normalizePlaceId('geo_10.0_76.3'), isNull);
    });

    test('integrates cleanly with UserModel and CardProfileDetails', () {
      final user = UserModel.fromJson({
        'id': '42',
        'first_name': 'Reena',
        'last_name': 'Joy',
        'businessLocation': {
          'latitude': 10.0261,
          'longitude': 76.3125,
          'address': 'Edappally, Kochi',
          'businessName': 'Antz Media',
        },
      });
      expect(user.businessLocation?.latitude, 10.0261);

      final cardDetails = CardProfileDetails.fromJson({
        'user': {'first_name': 'Reena'},
        'work': {
          'company_name': 'ANTZMEDIA SOLUTON',
          'businessLocation': {
            'latitude': 10.0261,
            'longitude': 76.3125,
            'address': 'Edappally, Kochi',
            'businessName': 'ANTZMEDIA SOLUTON',
          },
        },
      });
      expect(cardDetails.businessLocation?.summaryDisplay,
          'Edappally, Kochi (10.0261° N, 76.3125° E)');
    });
  });

  group('LocationHelper nearby filter & scan metadata', () {
    test('strictly filters Haversine <= 100m, dedupes, and sorts closest first', () {
      const centerLat = 10.0261;
      const centerLng = 76.3125;

      final candidates = <NearbyPlaceItem>[
        const NearbyPlaceItem(
          id: 'p1',
          name: 'Cafe Close',
          address: 'Main Rd',
          latitude: 10.0263,
          longitude: 76.3125,
          distanceMeters: 0,
        ),
        const NearbyPlaceItem(
          id: 'p1',
          name: 'Cafe Close Duplicate',
          address: 'Main Rd',
          latitude: 10.0263,
          longitude: 76.3125,
          distanceMeters: 0,
        ),
        const NearbyPlaceItem(
          id: 'p2',
          name: 'Distant Mall',
          address: 'Far Rd',
          latitude: 10.0285,
          longitude: 76.3125,
          distanceMeters: 0,
        ),
      ];

      final filtered = LocationHelper.filterAndDedupeNearbyPlaces(
        places: candidates,
        centerLat: centerLat,
        centerLng: centerLng,
      );

      expect(filtered.length, 1);
      expect(filtered.first.id, 'p1');
      expect(filtered.first.distanceMeters, lessThanOrEqualTo(100.0));
    });

    test('strictly enforces 100 km search radius and rejects distant places like South Africa', () {
      const kochiLat = 10.0261;
      const kochiLng = 76.3125;

      final candidates = <NearbyPlaceItem>[
        const NearbyPlaceItem(
          id: 'thrissur',
          name: 'Thrissur Round',
          address: 'Thrissur, Kerala',
          latitude: 10.5276,
          longitude: 76.2144,
          distanceMeters: 0,
        ),
        const NearbyPlaceItem(
          id: 'edappally',
          name: 'Edappally Toll',
          address: 'Edappally, Kochi',
          latitude: 10.0280,
          longitude: 76.3100,
          distanceMeters: 0,
        ),
        const NearbyPlaceItem(
          id: 'tvm',
          name: 'Thiruvananthapuram',
          address: 'Kerala (~185 km)',
          latitude: 8.5241,
          longitude: 76.9366,
          distanceMeters: 0,
        ),
        const NearbyPlaceItem(
          id: 'za',
          name: 'South Africa',
          address: 'South Africa',
          latitude: -30.5595,
          longitude: 22.9375,
          distanceMeters: 0,
        ),
      ];

      final filtered = LocationHelper.filterAndDedupeNearbyPlaces(
        places: candidates,
        centerLat: kochiLat,
        centerLng: kochiLng,
        maxDistanceMeters: LocationHelper.maxSearchRadiusMeters,
      );

      expect(filtered.map((e) => e.id).toList(), ['edappally', 'thrissur']);
      expect(
        filtered.every(
          (e) => e.distanceMeters <= LocationHelper.maxSearchRadiusMeters,
        ),
        isTrue,
      );
      expect(LocationHelper.formatDistance(420), '420 m');
      expect(LocationHelper.formatDistance(12460), '12.5 km');
    });

    test('GooglePlacesService.searchPlacesByText sends 100 km rectangle restriction and filters >100 km results', () async {
      late Map<String, dynamic> capturedBody;
      final mockClient = MockClient((http.Request request) async {
        capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'places': [
              {
                'id': 'near_1',
                'displayName': {'text': 'Aluva Metro'},
                'formattedAddress': 'Aluva, Kochi',
                'location': {'latitude': 10.1098, 'longitude': 76.3496},
              },
              {
                'id': 'far_1',
                'displayName': {'text': 'South Africa'},
                'formattedAddress': 'South Africa',
                'location': {'latitude': -30.5595, 'longitude': 22.9375},
              },
            ],
          }),
          200,
        );
      });

      final service = GooglePlacesService(
        client: mockClient,
        apiKey: 'test-places-key',
      );
      final results = await service.searchPlacesByText(
        query: 'Aluva',
        biasLat: 10.0261,
        biasLng: 76.3125,
      );

      expect(capturedBody['locationRestriction'], isA<Map<String, dynamic>>());
      expect(results.length, 1);
      expect(results.first.name, 'Aluva Metro');
      expect(results.first.distanceMeters, lessThanOrEqualTo(100000.0));
    });

    test('composes scan metadata with and without GPS', () {
      const device = ScanDeviceInfo(
        platform: 'Android',
        model: 'Pixel 8',
        osVersion: 'Android 15 (SDK 35)',
        appVersion: '1.0.7+28',
      );
      final ts = DateTime.utc(2026, 12, 16, 3, 30, 0);

      final withoutGps = LocationHelper.buildScanMetadataMap(
        scanDateTime: ts,
        deviceInfo: device,
      );
      expect(withoutGps.containsKey('latitude'), isFalse);
      expect(withoutGps['scanDateTime'], '2026-12-16T03:30:00.000Z');
      expect((withoutGps['deviceInfo'] as Map)['platform'], 'Android');

      final withGps = LocationHelper.buildScanMetadataMap(
        latitude: 10.0261,
        longitude: 76.3125,
        locationAccuracy: 8.5,
        scanDateTime: ts,
        deviceInfo: device,
      );
      expect(withGps['latitude'], 10.0261);
      expect(withGps['longitude'], 76.3125);
      expect(withGps['locationAccuracy'], 8.5);
    });
  });

  group('GoogleMapLocationScreen UI', () {
    testWidgets('renders matching header, search, GPS card, map controls, and save CTA',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: GoogleMapLocationScreen(
            initialLocation: BusinessLocationData(
              latitude: 10.0261,
              longitude: 76.3125,
              address: 'Edappally, Kochi',
              businessName: 'ANTZMEDIA SOLUTON',
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Google Map Location'), findsOneWidget);
      expect(find.text('Save'), findsNothing);
      expect(find.text('Search location on map...'), findsOneWidget);
      expect(find.text('Current Location'), findsOneWidget);
      expect(find.text('Tap to detect & pin your GPS location'), findsOneWidget);
      expect(find.text('Detect'), findsOneWidget);
      expect(find.text('Google Maps'), findsOneWidget);
      expect(find.text('Satellite'), findsNothing);
      expect(find.text('Tap map to place pin'), findsOneWidget);
      expect(find.text('Save Location'), findsOneWidget);
      expect(find.text('10.0261° N, 76.3125° E'), findsNWidgets(2));
      expect(
        find.byKey(const ValueKey<String>('red_round_current_location_button')),
        findsOneWidget,
      );
    });
  });

  group('Share Screen location integration', () {
    test('ContactModel vCard emits GEO and Contact/Web share texts include place & coordinates only', () {
      const loc = BusinessLocationData(
        latitude: 10.0261,
        longitude: 76.3125,
        address: 'Edappally, Kochi',
        businessName: 'ANTZMEDIA SOLUTON',
      );

      final contact = ContactModel(
        name: 'Reena Joy',
        companyName: 'ANTZMEDIA SOLUTON',
        phone: '+918086750402',
        website: 'https://thesmartcards.com/profile/1',
        address: loc.summaryDisplay,
        latitude: loc.latitude,
        longitude: loc.longitude,
      );

      final vcard = contact.toVCard();
      expect(vcard, contains('GEO:10.026100;76.312500'));
      expect(vcard, contains(r'ADR;TYPE=WORK:;;Edappally\, Kochi (10.0261° N\, 76.3125° E);;;;'));

      final contactShare = MyCardsScreen.buildContactCopyText(
        name: 'Reena Joy',
        designation: 'Business Card',
        company: 'ANTZMEDIA SOLUTON',
        phone: '8086750402',
        cardUrl: 'https://thesmartcards.com/profile/1',
        businessLocation: loc,
      );
      expect(contactShare, contains('📍 Edappally, Kochi (10.0261° N, 76.3125° E)'));

      final webShare = MyCardsScreen.buildWebShareText(
        'https://thesmartcards.com/profile/1',
        businessLocation: loc,
      );
      expect(
        webShare,
        'https://thesmartcards.com/profile/1\n📍 Edappally, Kochi (10.0261° N, 76.3125° E)',
      );
    });
  });
}
