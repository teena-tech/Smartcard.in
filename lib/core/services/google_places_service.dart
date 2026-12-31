import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'location_helper.dart';

class GooglePlacesException implements Exception {
  final String message;
  const GooglePlacesException(this.message);

  @override
  String toString() => message;
}

/// Service wrapping Google Places API (New) endpoints for:
/// - Place search (`places:searchText`)
/// - Strict <= 100m nearby search (`places:searchNearby`)
///
/// Results are ephemeral UI state only and are NEVER persisted to any database.
class GooglePlacesService {
  static const MethodChannel _signatureChannel =
      MethodChannel('com.smartcard/app_signature');

  static String? _cachedAndroidCertSha1;

  final http.Client _client;
  final Duration timeout;
  final String? _overrideApiKey;

  GooglePlacesService({
    http.Client? client,
    this.timeout = const Duration(seconds: 12),
    String? apiKey,
  })  : _client = client ?? http.Client(),
        _overrideApiKey = apiKey;

  Future<String?> _getAndroidSigningCertSha1() async {
    if (!Platform.isAndroid) return null;
    if (_cachedAndroidCertSha1 != null && _cachedAndroidCertSha1!.isNotEmpty) {
      return _cachedAndroidCertSha1;
    }
    try {
      final String? sha1 =
          await _signatureChannel.invokeMethod<String>('getSigningCertSha1');
      if (sha1 != null && sha1.trim().isNotEmpty) {
        _cachedAndroidCertSha1 = sha1.trim().toUpperCase();
        return _cachedAndroidCertSha1;
      }
    } catch (_) {}
    return null;
  }

  Future<Map<String, String>> _buildHeaders({required String fieldMask}) async {
    final String apiKey = (_overrideApiKey ?? ApiConfig.googleMapsApiKey).trim();
    if (apiKey.isEmpty) {
      throw const GooglePlacesException(
        'Google Maps API key is not configured in .env.',
      );
    }

    final String? androidCert = await _getAndroidSigningCertSha1();
    return <String, String>{
      'Content-Type': 'application/json',
      'X-Goog-Api-Key': apiKey,
      'X-Goog-FieldMask': fieldMask,
      if (Platform.isAndroid) 'X-Android-Package': ApiConfig.androidPackageName,
      if (Platform.isAndroid && androidCert != null && androidCert.isNotEmpty)
        'X-Android-Cert': androidCert,
    };
  }

  /// Calls Google Places API (New) `places:searchNearby` with a 100m circle,
  /// computes exact Haversine distance in metres, filters strictly to <= 100m,
  /// and removes duplicates.
  Future<List<NearbyPlaceItem>> fetchNearbyPlacesWithin100m({
    required double latitude,
    required double longitude,
  }) async {
    final headers = await _buildHeaders(
      fieldMask:
          'places.id,places.displayName,places.formattedAddress,places.location,places.types,places.rating,places.userRatingCount',
    );

    final body = jsonEncode(<String, dynamic>{
      'maxResultCount': 20,
      'rankPreference': 'DISTANCE',
      'locationRestriction': <String, dynamic>{
        'circle': <String, dynamic>{
          'center': <String, dynamic>{
            'latitude': latitude,
            'longitude': longitude,
          },
          'radius': LocationHelper.defaultNearbyRadiusMeters,
        },
      },
    });

    final http.Response response = await _client
        .post(
          Uri.parse(ApiConfig.placesNearbyUrl),
          headers: headers,
          body: body,
        )
        .timeout(timeout);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw GooglePlacesException(
        _extractErrorMessage(response.body, response.statusCode),
      );
    }

    final decoded = jsonDecode(response.body);
    final rawPlaces = _parsePlacesResponse(
      decoded,
      centerLat: latitude,
      centerLng: longitude,
    );

    return LocationHelper.filterAndDedupeNearbyPlaces(
      places: rawPlaces,
      centerLat: latitude,
      centerLng: longitude,
      maxDistanceMeters: LocationHelper.defaultNearbyRadiusMeters,
    );
  }

  static const String _baseFieldMask =
      'places.id,places.displayName,places.formattedAddress,places.location,places.types,places.rating,places.userRatingCount';
  static const String _richDirectoryFieldMask =
      '$_baseFieldMask,places.primaryTypeDisplayName,places.nationalPhoneNumber,places.internationalPhoneNumber,places.websiteUri,places.googleMapsUri';

  /// Searches places by free-text query via Google Places API (New) `places:searchText`,
  /// strictly restricted to [maxDistanceMeters] (default 100 km) around the bias coordinate.
  /// When [includeContactDetails] is true, attempts to include phone/website/category
  /// fields and falls back to [_baseFieldMask] if Enterprise contact fields are restricted.
  Future<List<NearbyPlaceItem>> searchPlacesByText({
    required String query,
    double? biasLat,
    double? biasLng,
    double maxDistanceMeters = LocationHelper.maxSearchRadiusMeters,
    bool includeContactDetails = false,
    int pageSize = 12,
  }) async {
    final trimmedQuery = query.trim();
    if (trimmedQuery.isEmpty) return const <NearbyPlaceItem>[];

    final fieldMask =
        includeContactDetails ? _richDirectoryFieldMask : _baseFieldMask;

    try {
      return await _executeTextSearch(
        trimmedQuery: trimmedQuery,
        biasLat: biasLat,
        biasLng: biasLng,
        maxDistanceMeters: maxDistanceMeters,
        fieldMask: fieldMask,
        pageSize: pageSize,
      );
    } on GooglePlacesException catch (e) {
      if (includeContactDetails &&
          (e.message.toLowerCase().contains('field') ||
              e.message.toLowerCase().contains('permission') ||
              e.message.contains('(400)') ||
              e.message.contains('(403)'))) {
        return _executeTextSearch(
          trimmedQuery: trimmedQuery,
          biasLat: biasLat,
          biasLng: biasLng,
          maxDistanceMeters: maxDistanceMeters,
          fieldMask: _baseFieldMask,
          pageSize: pageSize,
        );
      }
      rethrow;
    }
  }

  Future<List<NearbyPlaceItem>> _executeTextSearch({
    required String trimmedQuery,
    required double? biasLat,
    required double? biasLng,
    required double maxDistanceMeters,
    required String fieldMask,
    required int pageSize,
  }) async {
    final headers = await _buildHeaders(fieldMask: fieldMask);

    final bool hasValidCenter = biasLat != null &&
        biasLng != null &&
        biasLat.isFinite &&
        biasLng.isFinite;

    final payload = <String, dynamic>{
      'textQuery': trimmedQuery,
      'pageSize': pageSize.clamp(1, 20),
    };

    if (hasValidCenter) {
      final double latDelta = maxDistanceMeters / 111320.0;
      final double cosLat =
          math.cos(biasLat * (math.pi / 180.0)).abs().clamp(0.1, 1.0);
      final double lngDelta = maxDistanceMeters / (111320.0 * cosLat);
      payload['locationRestriction'] = <String, dynamic>{
        'rectangle': <String, dynamic>{
          'low': <String, dynamic>{
            'latitude': (biasLat - latDelta).clamp(-85.0, 85.0),
            'longitude': (biasLng - lngDelta).clamp(-180.0, 180.0),
          },
          'high': <String, dynamic>{
            'latitude': (biasLat + latDelta).clamp(-85.0, 85.0),
            'longitude': (biasLng + lngDelta).clamp(-180.0, 180.0),
          },
        },
      };
    }

    final http.Response response = await _client
        .post(
          Uri.parse(ApiConfig.placesTextSearchUrl),
          headers: headers,
          body: jsonEncode(payload),
        )
        .timeout(timeout);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw GooglePlacesException(
        _extractErrorMessage(response.body, response.statusCode),
      );
    }

    final decoded = jsonDecode(response.body);
    final rawPlaces = _parsePlacesResponse(
      decoded,
      centerLat: biasLat,
      centerLng: biasLng,
    );

    if (hasValidCenter) {
      return LocationHelper.filterAndDedupeNearbyPlaces(
        places: rawPlaces,
        centerLat: biasLat,
        centerLng: biasLng,
        maxDistanceMeters: maxDistanceMeters,
      );
    }
    return rawPlaces;
  }

  static List<NearbyPlaceItem> _parsePlacesResponse(
    dynamic decoded, {
    double? centerLat,
    double? centerLng,
  }) {
    if (decoded is! Map) return const <NearbyPlaceItem>[];
    final dynamic placesRaw = decoded['places'];
    if (placesRaw is! List) return const <NearbyPlaceItem>[];

    final results = <NearbyPlaceItem>[];
    for (final item in placesRaw) {
      if (item is! Map) continue;

      final dynamic locationMap = item['location'];
      if (locationMap is! Map) continue;

      final double? lat = _toDouble(locationMap['latitude']);
      final double? lng = _toDouble(locationMap['longitude']);
      if (lat == null || lng == null || !lat.isFinite || !lng.isFinite) {
        continue;
      }

      String name = '';
      final dynamic displayName = item['displayName'];
      if (displayName is Map && displayName['text'] != null) {
        name = displayName['text'].toString().trim();
      } else if (item['name'] != null) {
        name = item['name'].toString().trim();
      }
      if (name.isEmpty) continue;

      final String address =
          (item['formattedAddress'] ?? '').toString().trim();
      final String id = (item['id'] ?? '').toString().trim();
      final List<String> types = item['types'] is List
          ? (item['types'] as List).map((e) => e.toString()).toList()
          : const <String>[];
      final double? rating = _toDouble(item['rating']);
      final int? userRatingCount = _toInt(item['userRatingCount']);
      String? primaryTypeLabel;
      final dynamic primaryType = item['primaryTypeDisplayName'];
      if (primaryType is Map && primaryType['text'] != null) {
        final rawLabel = primaryType['text'].toString().trim();
        if (rawLabel.isNotEmpty) primaryTypeLabel = rawLabel;
      }
      final String? phone = _firstNonEmptyString([
        item['nationalPhoneNumber'],
        item['internationalPhoneNumber'],
      ]);
      final String? websiteUrl = _firstNonEmptyString([item['websiteUri']]);
      final String? googleMapsUrl = _firstNonEmptyString([item['googleMapsUri']]);

      final double dist = (centerLat != null &&
              centerLng != null &&
              centerLat.isFinite &&
              centerLng.isFinite)
          ? LocationHelper.haversineDistanceMeters(
              centerLat,
              centerLng,
              lat,
              lng,
            )
          : 0.0;

      results.add(
        NearbyPlaceItem(
          id: id,
          name: name,
          address: address,
          latitude: lat,
          longitude: lng,
          distanceMeters: dist,
          types: types,
          rating: rating,
          userRatingCount: userRatingCount,
          primaryTypeLabel: primaryTypeLabel,
          phoneNumber: phone,
          websiteUrl: websiteUrl,
          googleMapsUrl: googleMapsUrl,
        ),
      );
    }
    return results;
  }

  static String? _firstNonEmptyString(List<dynamic> values) {
    for (final v in values) {
      final s = v?.toString().trim() ?? '';
      if (s.isNotEmpty && s.toLowerCase() != 'null') return s;
    }
    return null;
  }

  /// Fetches rating and userRatingCount for a given Google Place ID.
  Future<({double? rating, int? userRatingCount})?> fetchPlaceRating(
    String placeId,
  ) async {
    final normalized = BusinessLocationData.normalizePlaceId(placeId);
    if (normalized == null) return null;
    try {
      final headers = await _buildHeaders(
        fieldMask: 'rating,userRatingCount',
      );
      final response = await _client
          .get(
            Uri.parse(
              'https://places.googleapis.com/v1/places/${Uri.encodeComponent(normalized)}',
            ),
            headers: headers,
          )
          .timeout(timeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) return null;
      return (
        rating: _toDouble(decoded['rating']),
        userRatingCount: _toInt(decoded['userRatingCount']),
      );
    } catch (_) {
      return null;
    }
  }

  static int? _toInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString().trim());
  }

  static double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString().trim());
  }

  static String _extractErrorMessage(String body, int statusCode) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map && decoded['error'] is Map) {
        final msg = decoded['error']['message']?.toString().trim();
        if (msg != null && msg.isNotEmpty) return msg;
      }
    } catch (_) {}
    return 'Google Places request failed ($statusCode)';
  }
}
