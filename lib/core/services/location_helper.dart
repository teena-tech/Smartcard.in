import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:device_info_plus/device_info_plus.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Structured payload model for the user's pinned business location.
class BusinessLocationData {
  final double latitude;
  final double longitude;
  final String address;
  final String businessName;
  final String? placeId;
  final String? placeName;
  final String? googleReviewUrl;
  final double? rating;
  final int? userRatingCount;

  const BusinessLocationData({
    required this.latitude,
    required this.longitude,
    required this.address,
    required this.businessName,
    this.placeId,
    this.placeName,
    this.googleReviewUrl,
    this.rating,
    this.userRatingCount,
  });

  /// Normalizes a raw Google Place ID (strips optional `places/` prefix and rejects
  /// synthetic geocoding fallback IDs).
  static String? normalizePlaceId(String? rawId) {
    final cleaned = (rawId ?? '').trim().replaceFirst(RegExp(r'^places/'), '');
    if (cleaned.isEmpty ||
        cleaned.toLowerCase() == 'null' ||
        cleaned.startsWith('geo_')) {
      return null;
    }
    return cleaned;
  }

  /// Generates the direct Google Review link from a Google Place ID.
  static String? buildGoogleReviewUrl(String? placeId) {
    final normalized = normalizePlaceId(placeId);
    if (normalized == null) return null;
    return 'https://search.google.com/local/writereview?placeid=${Uri.encodeComponent(normalized)}';
  }

  /// Exact JSON payload expected by PUT /api/v1/users/:userId/profile.
  Map<String, dynamic> toPayload() {
    return <String, dynamic>{
      'businessLocation': toJson(),
    };
  }

  Map<String, dynamic> toJson() {
    final normalizedId = normalizePlaceId(placeId);
    final normalizedPlaceName = (placeName ?? '').trim();
    final rawReviewUrl = (googleReviewUrl ?? '').trim();
    final effectiveReviewUrl = rawReviewUrl.isNotEmpty
        ? rawReviewUrl
        : buildGoogleReviewUrl(normalizedId);

    final effectivePlaceName = normalizedPlaceName.isNotEmpty
        ? normalizedPlaceName
        : null;
    final effectiveReviewUrlTrimmed =
        (effectiveReviewUrl != null && effectiveReviewUrl.isNotEmpty)
            ? effectiveReviewUrl
            : null;

    return <String, dynamic>{
      'latitude': latitude,
      'longitude': longitude,
      'address': address,
      'businessName': businessName,
      'placeId': ?normalizedId,
      'placeName': ?effectivePlaceName,
      'googleReviewUrl': ?effectiveReviewUrlTrimmed,
      'rating': ?rating,
      'userRatingCount': ?userRatingCount,
    };
  }

  /// Formatted coordinates matching UI cards: e.g. `10.0261° N, 76.3125° E`.
  String get formattedCoordinates => formatLatLng(latitude, longitude);

  /// Concise place label for summary cards and map overlay badge.
  String get shortLabel {
    final cleanAddress = address.trim();
    if (cleanAddress.isNotEmpty) {
      final segments = cleanAddress
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      if (segments.length >= 2) {
        final filtered = segments.where((s) {
          final isPostalOnly = RegExp(r'^\d{4,10}$').hasMatch(s);
          return !isPostalOnly;
        }).toList();
        if (filtered.length >= 2) {
          return '${filtered[0]}, ${filtered[1]}';
        }
        if (filtered.isNotEmpty) {
          return filtered.first;
        }
      }
      return cleanAddress;
    }
    final cleanBiz = businessName.trim();
    if (cleanBiz.isNotEmpty) return cleanBiz;
    return 'Pinned Location';
  }

  /// Formatted rating string: e.g. `★ 4.5`.
  String? get formattedRating {
    if (rating == null || rating! <= 0) return null;
    return '★ ${rating!.toStringAsFixed(1)}';
  }

  /// Summary string showing only the place/business name and rating (no coordinates).
  String get summaryDisplay {
    final r = formattedRating;
    return r != null ? '$shortLabel  $r' : shortLabel;
  }

  static String formatLatLng(double lat, double lng) {
    final latDir = lat >= 0 ? 'N' : 'S';
    final lngDir = lng >= 0 ? 'E' : 'W';
    return '${lat.abs().toStringAsFixed(4)}° $latDir, '
        '${lng.abs().toStringAsFixed(4)}° $lngDir';
  }

  static BusinessLocationData? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final dynamic candidate =
        raw['businessLocation'] ?? raw['business_location'] ?? raw;
    if (candidate is! Map) return null;

    final double? lat = _toDouble(candidate['latitude'] ?? candidate['lat']);
    final double? lng =
        _toDouble(candidate['longitude'] ?? candidate['lng'] ?? candidate['lon']);
    if (lat == null || lng == null || !lat.isFinite || !lng.isFinite) {
      return null;
    }

    final String address =
        (candidate['address'] ?? candidate['formattedAddress'] ?? '')
            .toString()
            .trim();
    final String businessName = (candidate['businessName'] ??
            candidate['business_name'] ??
            candidate['name'] ??
            '')
        .toString()
        .trim();
    final String? placeId = normalizePlaceId(
      (candidate['placeId'] ?? candidate['place_id'])?.toString(),
    );
    final String? rawPlaceName = (candidate['placeName'] ??
            candidate['place_name'] ??
            candidate['googlePlaceName'])
        ?.toString()
        .trim();
    final String? placeName =
        (rawPlaceName != null && rawPlaceName.isNotEmpty && rawPlaceName.toLowerCase() != 'null')
            ? rawPlaceName
            : null;
    final String? rawReviewUrl =
        (candidate['googleReviewUrl'] ?? candidate['google_review_url'])
            ?.toString()
            .trim();
    final String? reviewUrl =
        (rawReviewUrl != null && rawReviewUrl.isNotEmpty && rawReviewUrl.toLowerCase() != 'null')
            ? rawReviewUrl
            : buildGoogleReviewUrl(placeId);

    final double? rating = _toDouble(candidate['rating']);
    final int? userRatingCount = _toInt(
      candidate['userRatingCount'] ?? candidate['user_rating_count'],
    );

    return BusinessLocationData(
      latitude: lat,
      longitude: lng,
      address: address,
      businessName: businessName,
      placeId: placeId,
      placeName: placeName,
      googleReviewUrl: reviewUrl,
      rating: rating,
      userRatingCount: userRatingCount,
    );
  }

  static double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString().trim());
  }

  static int? _toInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString().trim());
  }
}

/// Ephemeral UI model representing a nearby Google Place / business result.
/// Never persisted to SQLite/Hive/SharedPreferences.
class NearbyPlaceItem {
  final String id;
  final String name;
  final String address;
  final double latitude;
  final double longitude;
  final double distanceMeters;
  final List<String> types;
  final double? rating;
  final int? userRatingCount;
  final String? primaryTypeLabel;
  final String? phoneNumber;
  final String? websiteUrl;
  final String? googleMapsUrl;

  const NearbyPlaceItem({
    required this.id,
    required this.name,
    required this.address,
    required this.latitude,
    required this.longitude,
    required this.distanceMeters,
    this.types = const <String>[],
    this.rating,
    this.userRatingCount,
    this.primaryTypeLabel,
    this.phoneNumber,
    this.websiteUrl,
    this.googleMapsUrl,
  });

  String? get formattedRating {
    if (rating == null || rating! <= 0) return null;
    return '★ ${rating!.toStringAsFixed(1)}';
  }

  /// Human-readable primary category label (falls back cleanly from types).
  String get categoryLabel {
    final explicit = (primaryTypeLabel ?? '').trim();
    if (explicit.isNotEmpty) return explicit;
    const ignored = <String>{'point_of_interest', 'establishment'};
    for (final raw in types) {
      final clean = raw.trim();
      if (clean.isEmpty || ignored.contains(clean)) continue;
      return clean
          .split('_')
          .where((w) => w.isNotEmpty)
          .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
          .join(' ');
    }
    return '';
  }

  NearbyPlaceItem copyWithDistance(double newDistanceMeters) {
    return NearbyPlaceItem(
      id: id,
      name: name,
      address: address,
      latitude: latitude,
      longitude: longitude,
      distanceMeters: newDistanceMeters,
      types: types,
      rating: rating,
      userRatingCount: userRatingCount,
      primaryTypeLabel: primaryTypeLabel,
      phoneNumber: phoneNumber,
      websiteUrl: websiteUrl,
      googleMapsUrl: googleMapsUrl,
    );
  }
}

enum LocationFetchStatus {
  success,
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  timeout,
  error,
}

class SafeLocationResult {
  final LocationFetchStatus status;
  final Position? position;
  final String? message;

  const SafeLocationResult({
    required this.status,
    this.position,
    this.message,
  });

  bool get isSuccess =>
      status == LocationFetchStatus.success && position != null;
}

class ReverseGeocodeResult {
  final String address;
  final String shortTitle;
  final String? suggestedBusinessName;

  const ReverseGeocodeResult({
    required this.address,
    required this.shortTitle,
    this.suggestedBusinessName,
  });
}

class ScanDeviceInfo {
  final String platform;
  final String model;
  final String osVersion;
  final String appVersion;

  const ScanDeviceInfo({
    required this.platform,
    required this.model,
    required this.osVersion,
    required this.appVersion,
  });

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'platform': platform,
      'model': model,
      'osVersion': osVersion,
      'appVersion': appVersion,
    };
  }
}

class ScanMetadataPayload {
  final double? latitude;
  final double? longitude;
  final double? locationAccuracy;
  final DateTime scanDateTimeUtc;
  final ScanDeviceInfo deviceInfo;

  const ScanMetadataPayload({
    this.latitude,
    this.longitude,
    this.locationAccuracy,
    required this.scanDateTimeUtc,
    required this.deviceInfo,
  });

  Map<String, dynamic> toJson({bool includeNullLocation = false}) {
    final map = <String, dynamic>{
      'scanDateTime': scanDateTimeUtc.toUtc().toIso8601String(),
      'deviceInfo': deviceInfo.toJson(),
    };

    if (latitude != null && longitude != null) {
      map['latitude'] = latitude;
      map['longitude'] = longitude;
      if (locationAccuracy != null) {
        map['locationAccuracy'] = locationAccuracy;
      } else if (includeNullLocation) {
        map['locationAccuracy'] = null;
      }
    } else if (includeNullLocation) {
      map['latitude'] = null;
      map['longitude'] = null;
      map['locationAccuracy'] = null;
    }

    return map;
  }
}

class LocationHelper {
  static const double _earthRadiusMeters = 6371000.0;
  static const double defaultNearbyRadiusMeters = 100.0;
  static const double maxSearchRadiusMeters = 100000.0;
  static final Geocoding _geocoding = Geocoding();

  /// Calculates the exact great-circle distance in metres between two coordinates
  /// using the Haversine formula.
  static double haversineDistanceMeters(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    final double dLat = _degreesToRadians(lat2 - lat1);
    final double dLon = _degreesToRadians(lon2 - lon1);
    final double rLat1 = _degreesToRadians(lat1);
    final double rLat2 = _degreesToRadians(lat2);

    final double sinLat = math.sin(dLat / 2);
    final double sinLon = math.sin(dLon / 2);

    final double a = (sinLat * sinLat) +
        math.cos(rLat1) * math.cos(rLat2) * (sinLon * sinLon);
    final double clampedA = a.clamp(0.0, 1.0);
    final double c =
        2.0 * math.atan2(math.sqrt(clampedA), math.sqrt(1.0 - clampedA));
    return _earthRadiusMeters * c;
  }

  static double _degreesToRadians(double degrees) =>
      degrees * (math.pi / 180.0);

  /// Calculates exact Haversine distance for each candidate, strictly keeps
  /// places <= [maxDistanceMeters] (default 100m), removes duplicates, and sorts
  /// closest-first.
  static List<NearbyPlaceItem> filterAndDedupeNearbyPlaces({
    required List<NearbyPlaceItem> places,
    required double centerLat,
    required double centerLng,
    double maxDistanceMeters = defaultNearbyRadiusMeters,
  }) {
    if (!centerLat.isFinite || !centerLng.isFinite) {
      return const <NearbyPlaceItem>[];
    }

    final seenIds = <String>{};
    final seenNameCoordKeys = <String>{};
    final filtered = <NearbyPlaceItem>[];

    for (final place in places) {
      final cleanName = place.name.trim();
      if (cleanName.isEmpty) continue;
      if (!place.latitude.isFinite || !place.longitude.isFinite) continue;

      final double distance = haversineDistanceMeters(
        centerLat,
        centerLng,
        place.latitude,
        place.longitude,
      );

      if (!distance.isFinite || distance > maxDistanceMeters) continue;

      final normalizedId = place.id.trim();
      if (normalizedId.isNotEmpty && !seenIds.add(normalizedId)) {
        continue;
      }

      final coordNameKey =
          '${cleanName.toLowerCase()}|${place.latitude.toStringAsFixed(4)},${place.longitude.toStringAsFixed(4)}';
      if (!seenNameCoordKeys.add(coordNameKey)) {
        continue;
      }

      filtered.add(place.copyWithDistance(distance));
    }

    filtered.sort((a, b) => a.distanceMeters.compareTo(b.distanceMeters));
    return filtered;
  }

  /// Formats a distance in metres for UI presentation (e.g., "42 m").
  static String formatDistanceMeters(double meters) {
    if (!meters.isFinite || meters < 0) return '0 m';
    return '${meters.round()} m';
  }

  /// Formats distance cleanly as metres under 1 km or kilometres above 1 km.
  static String formatDistance(double meters) {
    if (!meters.isFinite || meters < 0) return '0 m';
    if (meters < 1000.0) {
      return '${meters.round()} m';
    }
    return '${(meters / 1000.0).toStringAsFixed(1)} km';
  }

  /// Safely gets current GPS position with explicit permission, disabled-GPS,
  /// and timeout handling.
  static Future<SafeLocationResult> getSafeCurrentLocation({
    bool requestPermission = true,
    Duration timeout = const Duration(seconds: 10),
    LocationAccuracy accuracy = LocationAccuracy.high,
  }) async {
    try {
      final bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return const SafeLocationResult(
          status: LocationFetchStatus.serviceDisabled,
          message: 'Location services (GPS) are turned off on this device.',
        );
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied && requestPermission) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        return const SafeLocationResult(
          status: LocationFetchStatus.permissionDenied,
          message: 'Location permission is denied.',
        );
      }

      if (permission == LocationPermission.deniedForever) {
        return const SafeLocationResult(
          status: LocationFetchStatus.permissionDeniedForever,
          message:
              'Location permission is permanently denied. Enable it in Android Settings.',
        );
      }

      if (permission != LocationPermission.always &&
          permission != LocationPermission.whileInUse) {
        return const SafeLocationResult(
          status: LocationFetchStatus.permissionDenied,
          message: 'Unable to determine location permission.',
        );
      }

      final Position position = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: accuracy,
          timeLimit: timeout,
        ),
      ).timeout(timeout);

      return SafeLocationResult(
        status: LocationFetchStatus.success,
        position: position,
      );
    } on TimeoutException {
      return const SafeLocationResult(
        status: LocationFetchStatus.timeout,
        message: 'GPS location request timed out.',
      );
    } catch (e) {
      return SafeLocationResult(
        status: LocationFetchStatus.error,
        message: 'Could not determine GPS location: $e',
      );
    }
  }

  /// Returns a safe live GPS position stream if service & permission are active.
  static Future<Stream<Position>?> getSafePositionStream({
    LocationAccuracy accuracy = LocationAccuracy.high,
    int distanceFilterMeters = 10,
  }) async {
    try {
      final bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return null;

      final LocationPermission permission = await Geolocator.checkPermission();
      if (permission != LocationPermission.always &&
          permission != LocationPermission.whileInUse) {
        return null;
      }

      return Geolocator.getPositionStream(
        locationSettings: LocationSettings(
          accuracy: accuracy,
          distanceFilter: distanceFilterMeters,
        ),
      ).handleError((Object _) {});
    } catch (_) {
      return null;
    }
  }

  /// Reverse-geocodes coordinates to a readable address & concise short title.
  static Future<ReverseGeocodeResult?> reverseGeocodeLocation(
    double latitude,
    double longitude,
  ) async {
    try {
      final List<Placemark> placemarks = await _geocoding
          .placemarkFromCoordinates(latitude, longitude)
          .timeout(const Duration(seconds: 8));
      if (placemarks.isEmpty) return null;

      final Placemark place = placemarks.first;
      final String subLocality = (place.subLocality ?? '').trim();
      final String locality = (place.locality ?? '').trim();
      final String subAdmin = (place.subAdministrativeArea ?? '').trim();
      final String admin = (place.administrativeArea ?? '').trim();
      final String street = (place.street ?? '').trim();
      final String postalCode = (place.postalCode ?? '').trim();
      final String country = (place.country ?? '').trim();

      final parts = <String>[];
      void addUnique(String candidate) {
        if (candidate.isEmpty) return;
        if (!parts.any((p) => p.toLowerCase() == candidate.toLowerCase())) {
          parts.add(candidate);
        }
      }

      addUnique(street);
      addUnique(subLocality);
      addUnique(locality);
      addUnique(admin);
      addUnique(postalCode);
      addUnique(country);

      final String address = parts.isNotEmpty
          ? parts.join(', ')
          : BusinessLocationData.formatLatLng(latitude, longitude);

      final shortParts = <String>[];
      if (subLocality.isNotEmpty) shortParts.add(subLocality);
      if (locality.isNotEmpty &&
          locality.toLowerCase() != subLocality.toLowerCase()) {
        shortParts.add(locality);
      } else if (subAdmin.isNotEmpty &&
          subAdmin.toLowerCase() != subLocality.toLowerCase()) {
        shortParts.add(subAdmin);
      } else if (admin.isNotEmpty && shortParts.length < 2) {
        shortParts.add(admin);
      }

      final String? rawName = place.name?.trim();
      final bool looksLikePlusCodeOrCoords =
          rawName == null || rawName.isEmpty || rawName.contains('+');

      final String shortTitle = shortParts.isNotEmpty
          ? shortParts.take(2).join(', ')
          : (!looksLikePlusCodeOrCoords ? rawName : address);

      return ReverseGeocodeResult(
        address: address,
        shortTitle: shortTitle,
        suggestedBusinessName: looksLikePlusCodeOrCoords ? null : rawName,
      );
    } catch (_) {
      return null;
    }
  }

  /// Native geocoding search fallback when Places API HTTP calls are unavailable.
  /// Strictly filters results to [maxDistanceMeters] (default 100 km) when a
  /// reference coordinate is provided.
  static Future<List<NearbyPlaceItem>> searchLocationsByGeocoding(
    String query, {
    double? centerLat,
    double? centerLng,
    double maxDistanceMeters = maxSearchRadiusMeters,
  }) async {
    final clean = query.trim();
    if (clean.isEmpty) return const <NearbyPlaceItem>[];
    try {
      final locations = await _geocoding
          .locationFromAddress(clean)
          .timeout(const Duration(seconds: 8));
      final results = <NearbyPlaceItem>[];
      for (final loc in locations.take(8)) {
        final rev = await reverseGeocodeLocation(loc.latitude, loc.longitude);
        final title = rev?.shortTitle.isNotEmpty == true
            ? rev!.shortTitle
            : clean;
        final fullAddr = rev?.address.isNotEmpty == true ? rev!.address : clean;
        results.add(
          NearbyPlaceItem(
            id: 'geo_${loc.latitude.toStringAsFixed(5)}_${loc.longitude.toStringAsFixed(5)}',
            name: title,
            address: fullAddr,
            latitude: loc.latitude,
            longitude: loc.longitude,
            distanceMeters: 0,
          ),
        );
      }
      if (centerLat != null &&
          centerLng != null &&
          centerLat.isFinite &&
          centerLng.isFinite) {
        return filterAndDedupeNearbyPlaces(
          places: results,
          centerLat: centerLat,
          centerLng: centerLng,
          maxDistanceMeters: maxDistanceMeters,
        );
      }
      return results;
    } catch (_) {
      return const <NearbyPlaceItem>[];
    }
  }

  /// Collects device info (Android/iOS) and app version via `device_info_plus`
  /// and `package_info_plus`.
  static Future<ScanDeviceInfo> collectDeviceInfo() async {
    String platformName = Platform.isAndroid
        ? 'Android'
        : Platform.isIOS
            ? 'iOS'
            : Platform.operatingSystem;
    String model = 'Unknown';
    String osVersion = Platform.operatingSystemVersion;
    String appVersion = '1.0.0';

    try {
      final DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();
      if (Platform.isAndroid) {
        final AndroidDeviceInfo android = await deviceInfo.androidInfo;
        platformName = 'Android';
        final manufacturer = android.manufacturer.trim();
        final deviceModel = android.model.trim();
        model = (manufacturer.isNotEmpty &&
                !deviceModel.toLowerCase().startsWith(manufacturer.toLowerCase()))
            ? '$manufacturer $deviceModel'
            : deviceModel;
        osVersion =
            'Android ${android.version.release} (SDK ${android.version.sdkInt})';
      } else if (Platform.isIOS) {
        final IosDeviceInfo ios = await deviceInfo.iosInfo;
        platformName = 'iOS';
        model = ios.utsname.machine.isNotEmpty ? ios.utsname.machine : ios.model;
        osVersion = 'iOS ${ios.systemVersion}';
      }
    } catch (_) {}

    try {
      final PackageInfo packageInfo = await PackageInfo.fromPlatform();
      final version = packageInfo.version.trim();
      final build = packageInfo.buildNumber.trim();
      if (version.isNotEmpty) {
        appVersion = build.isNotEmpty ? '$version+$build' : version;
      }
    } catch (_) {}

    return ScanDeviceInfo(
      platform: platformName,
      model: model,
      osVersion: osVersion,
      appVersion: appVersion,
    );
  }

  /// Prepares optional scan metadata (`latitude`, `longitude`, `locationAccuracy`,
  /// `scanDateTime` UTC ISO, and `deviceInfo`). Scans continue succeeding cleanly
  /// with null/omitted location fields if GPS is disabled, denied, or times out.
  static Future<ScanMetadataPayload> collectOptionalScanMetadata({
    bool requestPermission = false,
    Duration locationTimeout = const Duration(seconds: 4),
  }) async {
    final results = await Future.wait<dynamic>(<Future<dynamic>>[
      collectDeviceInfo(),
      getSafeCurrentLocation(
        requestPermission: requestPermission,
        timeout: locationTimeout,
        accuracy: LocationAccuracy.medium,
      ),
    ]);

    final ScanDeviceInfo deviceInfo = results[0] as ScanDeviceInfo;
    final SafeLocationResult locationResult = results[1] as SafeLocationResult;
    final Position? position = locationResult.position;

    return ScanMetadataPayload(
      latitude: position?.latitude,
      longitude: position?.longitude,
      locationAccuracy: position?.accuracy,
      scanDateTimeUtc: DateTime.now().toUtc(),
      deviceInfo: deviceInfo,
    );
  }

  /// Pure helper for composing optional scan metadata into an outgoing payload map.
  static Map<String, dynamic> buildScanMetadataMap({
    double? latitude,
    double? longitude,
    double? locationAccuracy,
    required DateTime scanDateTime,
    required ScanDeviceInfo deviceInfo,
    bool includeNullLocation = false,
  }) {
    return ScanMetadataPayload(
      latitude: latitude,
      longitude: longitude,
      locationAccuracy: locationAccuracy,
      scanDateTimeUtc: scanDateTime.toUtc(),
      deviceInfo: deviceInfo,
    ).toJson(includeNullLocation: includeNullLocation);
  }
}
