import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smartcard_flutter/core/di/app_di.dart';
import 'package:smartcard_flutter/core/services/directory_category_service.dart';
import 'package:smartcard_flutter/core/services/google_places_service.dart';
import 'package:smartcard_flutter/core/services/location_helper.dart';
import 'package:smartcard_flutter/core/utils/phone_normalizer.dart';
import 'package:smartcard_flutter/features/contacts_screen/data/models/app_contact.dart';
import 'package:smartcard_flutter/features/contacts_screen/data/models/scanned_contact_model.dart';
import 'package:smartcard_flutter/features/profile_screen/data/models/user_model.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/data/models/card_model.dart';

/// Supported search radius (locked to 10 km).
const List<double> kNearbyRadiusOptionsKm = [10.0];

/// Dedicated category option that returns all nearby SmartCard members within radius.
const String kSmartCardMemberCategory = 'SmartCard Member';

/// Curated full-spelling category directory for instant Contact + Google Maps business filtering.
const List<String> kDefaultDirectoryCategories = [
  kSmartCardMemberCategory,
  'Plumber',
  'Electrician',
  'Carpenter',
  'Painter',
  'AC Repair',
  'Appliance Repair',
  'Cleaning Service',
  'Pest Control',
  'Packers & Movers',
  'Doctor',
  'Dental Clinic',
  'Hospital',
  'Clinic',
  'Pharmacy',
  'Diagnostic Lab',
  'Physiotherapy',
  'Optician',
  'Cafe',
  'Restaurant',
  'Bakery',
  'Catering',
  'Hotel & Resort',
  'Supermarket',
  'Grocery Store',
  'Electronics Store',
  'Mobile Shop',
  'Hardware Store',
  'Furniture Store',
  'Jewellery',
  'Boutique & Clothing',
  'Salon',
  'Beauty Parlour',
  'Gym & Fitness',
  'Real Estate',
  'Builder',
  'Architect',
  'Civil Engineer',
  'Interior Designer',
  'Chartered Accountant',
  'Tax Consultant',
  'Lawyer',
  'Financial Advisor',
  'Insurance Agent',
  'Software Services',
  'IT Support',
  'Designer',
  'Digital Marketing',
  'Photography',
  'Event Management',
  'Travel Agency',
  'Printing & Signage',
  'Mechanic',
  'Car Service',
  'Car Wash',
  'Courier Service',
  'School & Training',
  'Pet Care & Vet',
];

/// A unified contact directory candidate resolved with coordinates for distance ranking.
@immutable
class NearbyDirectoryCandidate {
  final ScannedContactModel contact;
  final AppContact? appContact;
  final double? latitude;
  final double? longitude;
  final String locationLabel;
  final bool hasExplicitMapLocation;

  const NearbyDirectoryCandidate({
    required this.contact,
    this.appContact,
    this.latitude,
    this.longitude,
    required this.locationLabel,
    this.hasExplicitMapLocation = false,
  });

  bool get isSmartCardUser => contact.isSmartCardUser;
  bool get hasCoordinates =>
      latitude != null &&
      longitude != null &&
      latitude!.isFinite &&
      longitude!.isFinite;
}

/// Ranked contact result inside the active search radius.
@immutable
class NearbyDirectoryEntry {
  final ScannedContactModel contact;
  final AppContact? appContact;
  final bool isSmartCardUser;
  final double distanceKm;
  final double latitude;
  final double longitude;
  final String locationLabel;
  final String category;
  final bool hasExplicitMapLocation;

  const NearbyDirectoryEntry({
    required this.contact,
    this.appContact,
    required this.isSmartCardUser,
    required this.distanceKm,
    required this.latitude,
    required this.longitude,
    required this.locationLabel,
    required this.category,
    required this.hasExplicitMapLocation,
  });

  String get distanceBadgeText {
    if (!distanceKm.isFinite || distanceKm < 0) return '0.0 km';
    if (distanceKm < 0.1) return '${(distanceKm * 1000).round()} m';
    return '${distanceKm.toStringAsFixed(1)} km';
  }
}

@immutable
class NearbyDirectoryState {
  static const double defaultLat = 10.0261;
  static const double defaultLng = 76.3125;
  static const String defaultLocationLabel = 'Edappally, Kochi';

  final double centerLatitude;
  final double centerLongitude;
  final String locationLabel;
  final String? locationSubtitle;
  final bool isUsingCurrentGps;
  final bool isUsingDefaultFallback;
  final bool isResolvingLocation;
  final bool isResolvingContacts;
  final double radiusKm;
  final String searchQuery;
  final String? selectedCategory;
  final List<String> availableCategories;
  final String? locationNotice;
  final List<NearbyDirectoryEntry> smartCardEntries;
  final List<NearbyDirectoryEntry> regularEntries;
  final List<NearbyPlaceItem> googleBusinessPlaces;
  final bool isSearchingGooglePlaces;
  final String? googlePlacesError;
  final int totalDirectoryContacts;
  final int? lastSearchLogId;

  const NearbyDirectoryState({
    this.centerLatitude = defaultLat,
    this.centerLongitude = defaultLng,
    this.locationLabel = defaultLocationLabel,
    this.locationSubtitle,
    this.isUsingCurrentGps = false,
    this.isUsingDefaultFallback = true,
    this.isResolvingLocation = false,
    this.isResolvingContacts = false,
    this.radiusKm = 10.0,
    this.searchQuery = '',
    this.selectedCategory,
    this.availableCategories = kDefaultDirectoryCategories,
    this.locationNotice,
    this.smartCardEntries = const [],
    this.regularEntries = const [],
    this.googleBusinessPlaces = const [],
    this.isSearchingGooglePlaces = false,
    this.googlePlacesError,
    this.totalDirectoryContacts = 0,
    this.lastSearchLogId,
  });

  int get totalMatchesCount =>
      smartCardEntries.length + regularEntries.length + googleBusinessPlaces.length;
  bool get isLoading =>
      isResolvingLocation || isResolvingContacts || isSearchingGooglePlaces;
  bool get hasAnyMatches => totalMatchesCount > 0;
  bool get isDirectoryActive =>
      searchQuery.trim().isNotEmpty ||
      (selectedCategory != null && selectedCategory!.trim().isNotEmpty);

  BusinessLocationData get activeCenterLocation => BusinessLocationData(
        latitude: centerLatitude,
        longitude: centerLongitude,
        address: locationSubtitle?.isNotEmpty == true ? locationSubtitle! : locationLabel,
        businessName: locationLabel,
      );

  NearbyDirectoryState copyWith({
    double? centerLatitude,
    double? centerLongitude,
    String? locationLabel,
    String? locationSubtitle,
    bool clearLocationSubtitle = false,
    bool? isUsingCurrentGps,
    bool? isUsingDefaultFallback,
    bool? isResolvingLocation,
    bool? isResolvingContacts,
    double? radiusKm,
    String? searchQuery,
    String? selectedCategory,
    bool clearSelectedCategory = false,
    List<String>? availableCategories,
    String? locationNotice,
    bool clearLocationNotice = false,
    List<NearbyDirectoryEntry>? smartCardEntries,
    List<NearbyDirectoryEntry>? regularEntries,
    List<NearbyPlaceItem>? googleBusinessPlaces,
    bool? isSearchingGooglePlaces,
    String? googlePlacesError,
    bool clearGooglePlacesError = false,
    int? totalDirectoryContacts,
    int? lastSearchLogId,
    bool clearLastSearchLogId = false,
  }) {
    return NearbyDirectoryState(
      centerLatitude: centerLatitude ?? this.centerLatitude,
      centerLongitude: centerLongitude ?? this.centerLongitude,
      locationLabel: locationLabel ?? this.locationLabel,
      locationSubtitle: clearLocationSubtitle
          ? null
          : (locationSubtitle ?? this.locationSubtitle),
      isUsingCurrentGps: isUsingCurrentGps ?? this.isUsingCurrentGps,
      isUsingDefaultFallback:
          isUsingDefaultFallback ?? this.isUsingDefaultFallback,
      isResolvingLocation: isResolvingLocation ?? this.isResolvingLocation,
      isResolvingContacts: isResolvingContacts ?? this.isResolvingContacts,
      radiusKm: radiusKm ?? this.radiusKm,
      searchQuery: searchQuery ?? this.searchQuery,
      selectedCategory: clearSelectedCategory
          ? null
          : (selectedCategory ?? this.selectedCategory),
      availableCategories: availableCategories ?? this.availableCategories,
      locationNotice: clearLocationNotice
          ? null
          : (locationNotice ?? this.locationNotice),
      smartCardEntries: smartCardEntries ?? this.smartCardEntries,
      regularEntries: regularEntries ?? this.regularEntries,
      googleBusinessPlaces: googleBusinessPlaces ?? this.googleBusinessPlaces,
      isSearchingGooglePlaces:
          isSearchingGooglePlaces ?? this.isSearchingGooglePlaces,
      googlePlacesError: clearGooglePlacesError
          ? null
          : (googlePlacesError ?? this.googlePlacesError),
      totalDirectoryContacts:
          totalDirectoryContacts ?? this.totalDirectoryContacts,
      lastSearchLogId: clearLastSearchLogId
          ? null
          : (lastSearchLogId ?? this.lastSearchLogId),
    );
  }
}

class NearbyDirectoryViewModel extends Notifier<NearbyDirectoryState> {
  final GooglePlacesService? _placesServiceOverride;
  late final GooglePlacesService _placesService =
      _placesServiceOverride ?? GooglePlacesService();

  NearbyDirectoryViewModel([GooglePlacesService? placesService])
      : _placesServiceOverride = placesService;

  final Map<String, BusinessLocationData?> _profileLocationCache = {};
  final Map<String, ({double lat, double lng})?> _geocodeCache = {};
  final Map<String, ({double lat, double lng})> _profileAddressCoordCache = {};
  final Set<String> _resolvingProfileQueries = {};
  final Set<String> _geocodingQueries = {};
  List<ScannedContactModel> _remoteDirectoryContacts = const [];
  Timer? _placesDebounceTimer;
  Timer? _remoteDirDebounceTimer;
  int _placesRequestSeq = 0;
  int _remoteDirRequestSeq = 0;
  bool _isFetchingRemoteDirectory = false;
  String? _lastLoggedSearchKey;

  bool _attached = false;
  bool _hasStartedInit = false;
  bool _hasManualLocation = false;
  bool _hasExplicitGps = false;
  bool _hasProfileLocation = false;
  String? _ownUserId;

  @override
  NearbyDirectoryState build() {
    _attached = true;
    ref.onDispose(() {
      _attached = false;
      _placesDebounceTimer?.cancel();
      _remoteDirDebounceTimer?.cancel();
    });

    final contactState = ref.watch(contactViewModelProvider);
    ref.watch(contactNotifierProvider);
    final profileState = ref.watch(profileViewModelProvider);
    final authState = ref.watch(authViewModelProvider);
    final cardState = ref.watch(cardViewModelProvider);
    final searchSettings = ref.watch(cardSearchSettingsProvider);
    final cardProfessions = ref.watch(cardProfessionsProvider);

    final profileUser = profileState.user ?? authState.currentUser;
    _ownUserId = profileUser?.id?.trim();

    // Priority 1: Registered / Profile address (address, city, district, state, pincode).
    // Priority 2: Pinned business card / profile BusinessLocationData or card address fallback.
    final profileAddrDefault = extractProfileDefaultLocation(
      user: profileUser,
    );
    final savedDefault = cardState.primaryCard?.businessLocation ??
        cardState.selectedCardDetails?.businessLocation ??
        profileUser?.businessLocation;
    final cardAddrDefault = profileAddrDefault == null
        ? extractProfileDefaultLocation(
            cardDetails: cardState.selectedCardDetails,
          )
        : null;
    _hasProfileLocation =
        profileAddrDefault != null || savedDefault != null || cardAddrDefault != null;

    final baseState = (stateOrNull ?? const NearbyDirectoryState());
    double effectiveCenterLat = baseState.centerLatitude;
    double effectiveCenterLng = baseState.centerLongitude;
    String effectiveLabel = baseState.locationLabel;
    String? effectiveSubtitle = baseState.locationSubtitle;
    bool effectiveUsingFallback = baseState.isUsingDefaultFallback;
    bool effectiveUsingCurrentGps = baseState.isUsingCurrentGps;

    if (!_hasManualLocation && !_hasExplicitGps) {
      final resolvedAddr = profileAddrDefault ?? cardAddrDefault;
      if (profileAddrDefault != null) {
        effectiveLabel = profileAddrDefault.shortLabel;
        effectiveSubtitle = profileAddrDefault.fullQuery;
        effectiveUsingFallback = false;
        effectiveUsingCurrentGps = false;
        final cached = _profileAddressCoordCache[profileAddrDefault.fullQuery];
        if (cached != null) {
          effectiveCenterLat = cached.lat;
          effectiveCenterLng = cached.lng;
        } else {
          Future.microtask(
            () => _resolveProfileAddressDefault(
              profileAddrDefault.fullQuery,
              profileAddrDefault.shortLabel,
              postalQuery: profileAddrDefault.postalQuery,
            ),
          );
        }
      } else if (savedDefault != null) {
        effectiveCenterLat = savedDefault.latitude;
        effectiveCenterLng = savedDefault.longitude;
        effectiveLabel = savedDefault.shortLabel;
        effectiveSubtitle = savedDefault.address;
        effectiveUsingFallback = false;
        effectiveUsingCurrentGps = false;
      } else if (resolvedAddr != null) {
        effectiveLabel = resolvedAddr.shortLabel;
        effectiveSubtitle = resolvedAddr.fullQuery;
        effectiveUsingFallback = false;
        effectiveUsingCurrentGps = false;
        final cached = _profileAddressCoordCache[resolvedAddr.fullQuery];
        if (cached != null) {
          effectiveCenterLat = cached.lat;
          effectiveCenterLng = cached.lng;
        } else {
          Future.microtask(
            () => _resolveProfileAddressDefault(
              resolvedAddr.fullQuery,
              resolvedAddr.shortLabel,
              postalQuery: resolvedAddr.postalQuery,
            ),
          );
        }
      }
    }

    final deviceContacts = ref.read(contactNotifierProvider.notifier).contacts;
    final candidates = _buildResolvedCandidates(
      directoryContacts: contactState.allContacts,
      deviceContacts: deviceContacts,
      cards: cardState.cards,
      searchSettings: searchSettings,
      cardProfessions: cardProfessions,
      ownerUser: profileUser,
      activeCardDetails: cardState.selectedCardDetails,
      centerLat: effectiveCenterLat,
      centerLng: effectiveCenterLng,
      centerLabel: effectiveLabel,
      centerAddress: effectiveSubtitle,
      usingFallback: effectiveUsingFallback,
    );

    final ranked = filterAndRankEntries(
      candidates: candidates,
      centerLat: effectiveCenterLat,
      centerLng: effectiveCenterLng,
      radiusKm: baseState.radiusKm,
      searchQuery: baseState.searchQuery,
      selectedCategory: baseState.selectedCategory,
    );
    final availableCategories = buildAvailableCategories(candidates);

    // Kick off non-blocking location fallback ONLY when user has no Profile/Registered location
    if (!_hasStartedInit) {
      _hasStartedInit = true;
      Future.microtask(_initializeDefaultLocation);
    }

    // Schedule lightweight background coordinate hydration for SmartCard business profiles & addresses
    Future.microtask(() {
      if (!_attached) return;
      _hydrateMissingCoordinates(
        directoryContacts: contactState.allContacts,
        deviceContacts: ref.read(contactNotifierProvider.notifier).contacts,
      );
    });

    return baseState.copyWith(
      centerLatitude: effectiveCenterLat,
      centerLongitude: effectiveCenterLng,
      locationLabel: effectiveLabel,
      locationSubtitle: effectiveSubtitle,
      isUsingCurrentGps: effectiveUsingCurrentGps,
      isUsingDefaultFallback: effectiveUsingFallback,
      availableCategories: availableCategories,
      smartCardEntries: ranked.smartCards,
      regularEntries: ranked.regular,
      totalDirectoryContacts: candidates.length,
    );
  }

  static String _normalizePlaceLabel(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    // Convert ALL-CAPS server strings like "ERNAKULAM" or "KERALA" into readable Title Case.
    if (trimmed == trimmed.toUpperCase() && trimmed != trimmed.toLowerCase()) {
      return trimmed
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .map((w) => w.length <= 1 ? w : '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
          .join(' ');
    }
    return trimmed;
  }

  /// Extracts registered/profile text address, city, district, state, and pincode into a clean default location.
  /// Registered [user] location fields are checked completely before falling back to [cardDetails].
  static ({String shortLabel, String fullQuery, String postalQuery})? extractProfileDefaultLocation({
    UserModel? user,
    CardProfileDetails? cardDetails,
  }) {
    String cleanStr(String? raw) {
      final clean = (raw ?? '').trim();
      if (clean.isEmpty || clean.toLowerCase() == 'null') return '';
      return clean;
    }

    final userAddr = cleanStr(user?.address);
    final userCity = cleanStr(user?.city);
    final userDistrict = cleanStr(user?.district);
    final userState = cleanStr(user?.state);
    final userPin = cleanStr(user?.pincode);
    final bool hasUserLocation = userAddr.isNotEmpty ||
        userCity.isNotEmpty ||
        userDistrict.isNotEmpty ||
        userState.isNotEmpty ||
        userPin.isNotEmpty;

    String firstNonEmpty(List<String?> values) {
      for (final raw in values) {
        final clean = cleanStr(raw);
        if (clean.isNotEmpty) return clean;
      }
      return '';
    }

    final String addr = hasUserLocation
        ? userAddr
        : firstNonEmpty([cardDetails?.address, cardDetails?.companyAddress]);
    final String city = hasUserLocation
        ? userCity
        : firstNonEmpty([cardDetails?.city, cardDetails?.companyCity]);
    final String district = hasUserLocation
        ? userDistrict
        : firstNonEmpty([cardDetails?.district, cardDetails?.companyDistrict]);
    final String stateName = hasUserLocation
        ? userState
        : firstNonEmpty([cardDetails?.state, cardDetails?.companyState]);
    final String pin = hasUserLocation
        ? userPin
        : firstNonEmpty([cardDetails?.pincode, cardDetails?.companyPincode]);

    final cityOrDistrict = city.isNotEmpty &&
            district.isNotEmpty &&
            city.toLowerCase() != district.toLowerCase()
        ? '$city, $district'
        : (district.isNotEmpty ? district : city);

    final fullQuery = buildAddressQuery(
      address: addr,
      district: cityOrDistrict,
      stateName: stateName,
      pinCode: pin,
    );
    if (fullQuery.isEmpty) return null;

    final postalQuery = buildAddressQuery(
      district: cityOrDistrict,
      stateName: stateName,
      pinCode: pin,
    );

    final cityLabel = _normalizePlaceLabel(city);
    final districtLabel = _normalizePlaceLabel(district);
    final stateLabel = _normalizePlaceLabel(stateName);

    String shortLabel = '';
    if (cityLabel.isNotEmpty &&
        districtLabel.isNotEmpty &&
        cityLabel.toLowerCase() != districtLabel.toLowerCase()) {
      shortLabel = '$cityLabel, $districtLabel';
    } else if (districtLabel.isNotEmpty) {
      shortLabel = stateLabel.isNotEmpty ? '$districtLabel, $stateLabel' : districtLabel;
    } else if (cityLabel.isNotEmpty) {
      shortLabel = stateLabel.isNotEmpty ? '$cityLabel, $stateLabel' : cityLabel;
    } else if (addr.isNotEmpty) {
      final segments = addr
          .split(',')
          .map(_normalizePlaceLabel)
          .where((s) => s.isNotEmpty && s.toLowerCase() != 'null')
          .toList();
      if (segments.length >= 2) {
        shortLabel = '${segments[segments.length - 2]}, ${segments.last}';
      } else if (segments.isNotEmpty) {
        shortLabel = segments.first;
      }
    } else if (stateLabel.isNotEmpty && pin.isNotEmpty) {
      shortLabel = '$stateLabel $pin';
    } else {
      shortLabel = pin.isNotEmpty ? pin : _normalizePlaceLabel(fullQuery);
    }

    return (shortLabel: shortLabel, fullQuery: fullQuery, postalQuery: postalQuery);
  }

  Future<void> _resolveProfileAddressDefault(
    String fullQuery,
    String shortLabel, {
    String? postalQuery,
  }) async {
    if (!_attached || _hasManualLocation || _hasExplicitGps) return;
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }
    if (_profileAddressCoordCache.containsKey(fullQuery) ||
        _resolvingProfileQueries.contains(fullQuery)) {
      return;
    }

    _resolvingProfileQueries.add(fullQuery);
    state = state.copyWith(isResolvingLocation: true);
    try {
      final queriesToTry = <String>[
        if ((postalQuery ?? '').trim().isNotEmpty) postalQuery!.trim(),
        fullQuery,
      ];
      for (final query in queriesToTry) {
        final places = await LocationHelper.searchLocationsByGeocoding(query)
            .timeout(const Duration(seconds: 6));
        if (!_attached || _hasManualLocation || _hasExplicitGps) return;
        if (places.isNotEmpty) {
          final coord = (lat: places.first.latitude, lng: places.first.longitude);
          _profileAddressCoordCache[fullQuery] = coord;
          _recomputeWithState(
            state.copyWith(
              centerLatitude: coord.lat,
              centerLongitude: coord.lng,
              locationLabel: shortLabel,
              locationSubtitle: fullQuery,
              isUsingCurrentGps: false,
              isUsingDefaultFallback: false,
              isResolvingLocation: false,
              clearLocationNotice: true,
            ),
          );
          if (state.isDirectoryActive) {
            _scheduleGooglePlacesSearch(state, immediate: true);
            _scheduleRemoteDirectorySearch(state, immediate: true);
          }
          return;
        }
      }
    } catch (_) {
    } finally {
      _resolvingProfileQueries.remove(fullQuery);
      if (_attached && state.isResolvingLocation) {
        state = state.copyWith(isResolvingLocation: false);
      }
    }
  }

  Future<void> _initializeDefaultLocation() async {
    if (!_attached || _hasManualLocation || _hasExplicitGps || _hasProfileLocation) return;
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }

    state = state.copyWith(isResolvingLocation: true, clearLocationNotice: true);
    try {
      final gpsResult = await LocationHelper.getSafeCurrentLocation(
        requestPermission: false,
        timeout: const Duration(seconds: 5),
      );
      if (!_attached || _hasManualLocation || _hasExplicitGps || _hasProfileLocation) return;

      if (gpsResult.isSuccess && gpsResult.position != null) {
        final pos = gpsResult.position!;
        final rev = await LocationHelper.reverseGeocodeLocation(
          pos.latitude,
          pos.longitude,
        );
        if (!_attached || _hasManualLocation) return;

        final label = (rev?.shortTitle.isNotEmpty == true)
            ? rev!.shortTitle
            : 'Current Location';
        _recomputeWithState(
          state.copyWith(
            centerLatitude: pos.latitude,
            centerLongitude: pos.longitude,
            locationLabel: label,
            locationSubtitle: rev?.address,
            isUsingCurrentGps: true,
            isUsingDefaultFallback: false,
            isResolvingLocation: false,
            clearLocationNotice: true,
          ),
        );
        return;
      }

      if (_attached) {
        state = state.copyWith(isResolvingLocation: false);
      }
    } catch (_) {
      if (_attached) {
        state = state.copyWith(isResolvingLocation: false);
      }
    }
  }

  /// Explicitly detects current GPS location (requesting permission if needed).
  Future<bool> refreshCurrentGpsLocation() async {
    if (!_attached) return false;
    state = state.copyWith(isResolvingLocation: true, clearLocationNotice: true);
    try {
      final result = await LocationHelper.getSafeCurrentLocation(
        requestPermission: true,
        timeout: const Duration(seconds: 8),
      );
      if (!_attached) return false;

      if (!result.isSuccess || result.position == null) {
        state = state.copyWith(
          isResolvingLocation: false,
          locationNotice: result.message ?? 'Could not detect GPS location.',
        );
        return false;
      }

      final pos = result.position!;
      final rev = await LocationHelper.reverseGeocodeLocation(
        pos.latitude,
        pos.longitude,
      );
      if (!_attached) return false;

      _hasManualLocation = false;
      _hasExplicitGps = true;
      final label = (rev?.shortTitle.isNotEmpty == true)
          ? rev!.shortTitle
          : 'Current Location';
      _recomputeWithState(
        state.copyWith(
          centerLatitude: pos.latitude,
          centerLongitude: pos.longitude,
          locationLabel: label,
          locationSubtitle: rev?.address,
          isUsingCurrentGps: true,
          isUsingDefaultFallback: false,
          isResolvingLocation: false,
          clearLocationNotice: true,
        ),
      );
      if (state.isDirectoryActive) {
        _scheduleGooglePlacesSearch(state, immediate: true);
        _scheduleRemoteDirectorySearch(state, immediate: true);
      }
      return true;
    } catch (e) {
      if (_attached) {
        state = state.copyWith(
          isResolvingLocation: false,
          locationNotice: 'Unable to fetch GPS location.',
        );
      }
      return false;
    }
  }

  /// Updates the active search origin from the interactive map location picker.
  void setSelectedLocation(
    BusinessLocationData location, {
    double? radiusKm,
  }) {
    if (!_attached) return;
    _hasManualLocation = true;
    _hasExplicitGps = false;
    final label = location.shortLabel.trim().isNotEmpty
        ? location.shortLabel.trim()
        : (location.businessName.trim().isNotEmpty
            ? location.businessName.trim()
            : 'Selected Location');

    final nextState = state.copyWith(
      centerLatitude: location.latitude,
      centerLongitude: location.longitude,
      locationLabel: label,
      locationSubtitle: location.address,
      isUsingCurrentGps: false,
      isUsingDefaultFallback: false,
      isResolvingLocation: false,
      radiusKm: radiusKm ?? state.radiusKm,
      clearLocationNotice: true,
      clearLastSearchLogId: true,
    );
    _lastLoggedSearchKey = null;
    _recomputeWithState(nextState);
    _scheduleGooglePlacesSearch(state, immediate: true);
    if (state.isDirectoryActive) {
      _scheduleRemoteDirectorySearch(state, immediate: true);
    }
  }

  void setRadiusKm(double radiusKm) {
    if (!_attached) return;
    if ((state.radiusKm - radiusKm).abs() < 0.01) return;
    _lastLoggedSearchKey = null;
    _recomputeWithState(
      state.copyWith(radiusKm: radiusKm, clearLastSearchLogId: true),
    );
    _scheduleGooglePlacesSearch(state, immediate: true);
    if (state.isDirectoryActive) {
      _scheduleRemoteDirectorySearch(state, immediate: true);
    }
  }

  void setSearchQuery(String query) {
    if (!_attached) return;
    if (state.searchQuery == query) return;
    final nextState = state.copyWith(
      searchQuery: query,
      clearLastSearchLogId: true,
    );
    if (!nextState.isDirectoryActive || query.trim().isEmpty) {
      _lastLoggedSearchKey = null;
    }
    _recomputeWithState(nextState);
    _scheduleGooglePlacesSearch(state);
    _scheduleRemoteDirectorySearch(state);
  }

  void setSelectedCategory(String? category) {
    if (!_attached) return;
    final clean = category?.trim();
    final nextCat = (clean == null || clean.isEmpty) ? null : clean;
    if (state.selectedCategory == nextCat) return;
    _lastLoggedSearchKey = null;
    _recomputeWithState(
      state.copyWith(
        selectedCategory: nextCat,
        clearSelectedCategory: nextCat == null,
        clearLastSearchLogId: true,
      ),
    );
    _scheduleGooglePlacesSearch(state, immediate: true);
    _scheduleRemoteDirectorySearch(state, immediate: true);
  }

  void clearSearchAndCategory() {
    if (!_attached) return;
    _placesDebounceTimer?.cancel();
    _placesRequestSeq++;
    _remoteDirDebounceTimer?.cancel();
    _remoteDirRequestSeq++;
    _isFetchingRemoteDirectory = false;
    _remoteDirectoryContacts = const [];
    _lastLoggedSearchKey = null;
    _recomputeWithState(
      state.copyWith(
        searchQuery: '',
        clearSelectedCategory: true,
        googleBusinessPlaces: const [],
        isSearchingGooglePlaces: false,
        isResolvingContacts: false,
        clearGooglePlacesError: true,
        clearLastSearchLogId: true,
      ),
    );
  }

  /// Re-evaluates rankings against the current contact lists.
  void recompute() {
    if (!_attached) return;
    _recomputeWithState(state);
  }

  static String combinedGoogleSearchQuery(
    String searchQuery,
    String? selectedCategory,
  ) {
    final q = searchQuery.trim();
    final cat = (selectedCategory ?? '').trim();
    if (cat.toLowerCase() == kSmartCardMemberCategory.toLowerCase()) {
      // 'SmartCard Member' filters in-app SmartCard directory members directly.
      return q;
    }
    if (q.isEmpty) return cat;
    if (cat.isEmpty || q.toLowerCase().contains(cat.toLowerCase())) return q;
    return '$cat $q';
  }

  void _recomputeWithState(NearbyDirectoryState nextState) {
    final allContacts = ref.read(contactViewModelProvider).allContacts;
    final deviceContacts = ref.read(contactNotifierProvider.notifier).contacts;
    final cardState = ref.read(cardViewModelProvider);
    final searchSettings = ref.read(cardSearchSettingsProvider);
    final cardProfessions = ref.read(cardProfessionsProvider);
    final profileUser = ref.read(profileViewModelProvider).user ??
        ref.read(authViewModelProvider).currentUser;

    final candidates = _buildResolvedCandidates(
      directoryContacts: allContacts,
      deviceContacts: deviceContacts,
      cards: cardState.cards,
      searchSettings: searchSettings,
      cardProfessions: cardProfessions,
      ownerUser: profileUser,
      activeCardDetails: cardState.selectedCardDetails,
      centerLat: nextState.centerLatitude,
      centerLng: nextState.centerLongitude,
      centerLabel: nextState.locationLabel,
      centerAddress: nextState.locationSubtitle,
      usingFallback: nextState.isUsingDefaultFallback,
    );
    final ranked = filterAndRankEntries(
      candidates: candidates,
      centerLat: nextState.centerLatitude,
      centerLng: nextState.centerLongitude,
      radiusKm: nextState.radiusKm,
      searchQuery: nextState.searchQuery,
      selectedCategory: nextState.selectedCategory,
    );
    final availableCategories = buildAvailableCategories(candidates);
    final updatedState = nextState.copyWith(
      availableCategories: availableCategories,
      smartCardEntries: ranked.smartCards,
      regularEntries: ranked.regular,
      googleBusinessPlaces: dedupeGooglePlacesAgainstContacts(
        places: nextState.googleBusinessPlaces,
        smartCards: ranked.smartCards,
        regular: ranked.regular,
      ),
      totalDirectoryContacts: candidates.length,
    );

    final combinedQuery = combinedGoogleSearchQuery(
      nextState.searchQuery,
      nextState.selectedCategory,
    );
    if (combinedQuery.length < 2) {
      _placesDebounceTimer?.cancel();
      _placesRequestSeq++;
      state = updatedState.copyWith(
        googleBusinessPlaces: const [],
        isSearchingGooglePlaces: false,
        clearGooglePlacesError: true,
      );
      return;
    }

    state = updatedState;
  }

  /// Triggers a debounced Google Places API text/category search whenever the search query,
  /// selected category, or search location changes while active.
  void _scheduleGooglePlacesSearch(
    NearbyDirectoryState nextState, {
    bool immediate = false,
  }) {
    _placesDebounceTimer?.cancel();
    final trimmed = combinedGoogleSearchQuery(
      nextState.searchQuery,
      nextState.selectedCategory,
    );
    if (trimmed.length < 2) {
      _placesRequestSeq++;
      if (state.googleBusinessPlaces.isNotEmpty ||
          state.isSearchingGooglePlaces ||
          state.googlePlacesError != null) {
        state = state.copyWith(
          googleBusinessPlaces: const [],
          isSearchingGooglePlaces: false,
          clearGooglePlacesError: true,
        );
      }
      return;
    }

    if (!kIsWeb &&
        Platform.environment.containsKey('FLUTTER_TEST') &&
        _placesServiceOverride == null) {
      return;
    }

    final int seq = ++_placesRequestSeq;
    state = state.copyWith(
      isSearchingGooglePlaces: true,
      clearGooglePlacesError: true,
    );

    if (immediate) {
      Future.microtask(() => _executeGooglePlacesSearch(seq, trimmed, nextState));
    } else {
      _placesDebounceTimer = Timer(const Duration(milliseconds: 350), () {
        _executeGooglePlacesSearch(seq, trimmed, nextState);
      });
    }
  }

  Future<void> _executeGooglePlacesSearch(
    int seq,
    String query,
    NearbyDirectoryState snapshot,
  ) async {
    if (!_attached || seq != _placesRequestSeq) return;
    try {
      final places = await _placesService.searchPlacesByText(
        query: query,
        biasLat: snapshot.centerLatitude,
        biasLng: snapshot.centerLongitude,
        maxDistanceMeters: snapshot.radiusKm * 1000.0,
        includeContactDetails: true,
        pageSize: 15,
      );
      if (!_attached || seq != _placesRequestSeq) return;

      final deduped = dedupeGooglePlacesAgainstContacts(
        places: places,
        smartCards: state.smartCardEntries,
        regular: state.regularEntries,
      );
      state = state.copyWith(
        googleBusinessPlaces: deduped,
        isSearchingGooglePlaces: false,
        clearGooglePlacesError: true,
      );
      _maybeLogCompletedSearch();
    } on GooglePlacesException catch (e) {
      if (!_attached || seq != _placesRequestSeq) return;
      state = state.copyWith(
        googleBusinessPlaces: const [],
        isSearchingGooglePlaces: false,
        googlePlacesError: e.message,
      );
      _maybeLogCompletedSearch();
    } catch (_) {
      if (!_attached || seq != _placesRequestSeq) return;
      state = state.copyWith(
        googleBusinessPlaces: const [],
        isSearchingGooglePlaces: false,
        googlePlacesError: 'Unable to reach Google Maps business search.',
      );
      _maybeLogCompletedSearch();
    }
  }

  /// Triggers a debounced backend directory search (`GET /api/v1/categories/directory/search`)
  /// so opted-in SmartCard business profiles appear even when not in the phonebook.
  void _scheduleRemoteDirectorySearch(
    NearbyDirectoryState nextState, {
    bool immediate = false,
  }) {
    _remoteDirDebounceTimer?.cancel();
    if (!nextState.isDirectoryActive) {
      _remoteDirRequestSeq++;
      _isFetchingRemoteDirectory = false;
      if (_remoteDirectoryContacts.isNotEmpty) {
        _remoteDirectoryContacts = const [];
        _recomputeWithState(state.copyWith(isResolvingContacts: false));
      } else if (state.isResolvingContacts) {
        state = state.copyWith(isResolvingContacts: false);
      }
      return;
    }

    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }

    final int seq = ++_remoteDirRequestSeq;
    _isFetchingRemoteDirectory = true;
    state = state.copyWith(isResolvingContacts: true);

    if (immediate) {
      Future.microtask(() => _executeRemoteDirectorySearch(seq, nextState));
    } else {
      _remoteDirDebounceTimer = Timer(const Duration(milliseconds: 280), () {
        _executeRemoteDirectorySearch(seq, nextState);
      });
    }
  }

  Future<void> _executeRemoteDirectorySearch(
    int seq,
    NearbyDirectoryState snapshot,
  ) async {
    if (!_attached || seq != _remoteDirRequestSeq) return;
    try {
      final items = await DirectoryCategoryService.instance.searchDirectory(
        query: snapshot.searchQuery,
        category: snapshot.selectedCategory,
        lat: snapshot.centerLatitude,
        lng: snapshot.centerLongitude,
        radiusKm: snapshot.radiusKm,
        excludeSelf: (_ownUserId ?? '').isNotEmpty,
      );
      if (!_attached || seq != _remoteDirRequestSeq) return;
      _isFetchingRemoteDirectory = false;
      _remoteDirectoryContacts = items;
      _recomputeWithState(state.copyWith(isResolvingContacts: false));
      _maybeLogCompletedSearch();
      if (items.isNotEmpty) {
        unawaited(
          _hydrateMissingCoordinates(
            directoryContacts: ref.read(contactViewModelProvider).allContacts,
            deviceContacts: ref.read(contactNotifierProvider.notifier).contacts,
            remoteDirectoryContacts: items,
          ),
        );
      }
    } catch (_) {
      if (_attached && seq == _remoteDirRequestSeq) {
        _isFetchingRemoteDirectory = false;
        state = state.copyWith(isResolvingContacts: false);
        _maybeLogCompletedSearch();
      }
    }
  }

  void _maybeLogCompletedSearch() {
    if (!_attached) return;
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) return;
    final snap = state;
    if (snap.isSearchingGooglePlaces || _isFetchingRemoteDirectory) return;
    final q = snap.searchQuery.trim();
    final cat = (snap.selectedCategory ?? '').trim();
    if (q.length < 2 && cat.isEmpty) return;

    final key =
        '${q.toLowerCase()}|${cat.toLowerCase()}|${snap.locationLabel.toLowerCase()}|${snap.radiusKm.round()}';
    if (_lastLoggedSearchKey == key) return;
    _lastLoggedSearchKey = key;

    unawaited(() async {
      final logId = await DirectoryCategoryService.instance.logDirectorySearch(
        searchQuery: q.isNotEmpty ? q : null,
        categoryName: cat.isNotEmpty ? cat : null,
        locationName: snap.locationLabel,
        latitude: snap.centerLatitude,
        longitude: snap.centerLongitude,
        radiusKm: snap.radiusKm,
        smartcardResultsCount: snap.smartCardEntries.length,
        regularResultsCount: snap.regularEntries.length,
        googleResultsCount: snap.googleBusinessPlaces.length,
        source: 'dashboard',
      );
      if (_attached && logId != null && _lastLoggedSearchKey == key) {
        state = state.copyWith(lastSearchLogId: logId);
      }
    }());
  }

  /// Removes Google Places items already matched in SmartCard or Contacts lists.
  static List<NearbyPlaceItem> dedupeGooglePlacesAgainstContacts({
    required List<NearbyPlaceItem> places,
    required List<NearbyDirectoryEntry> smartCards,
    required List<NearbyDirectoryEntry> regular,
  }) {
    if (places.isEmpty) return const [];
    final allEntries = [...smartCards, ...regular];
    if (allEntries.isEmpty) return places;

    final existingPlaceIds = <String>{};
    final existingPhones10 = <String>{};
    for (final entry in allEntries) {
      final pid = BusinessLocationData.normalizePlaceId(
        entry.contact.resolvedBusinessLocation?.placeId,
      );
      if (pid != null) existingPlaceIds.add(pid);

      for (final phone in entry.contact.allPhoneNumbers) {
        final p10 = PhoneNormalizer.last10(phone);
        if (p10.length >= 7) existingPhones10.add(p10);
      }
    }

    return places.where((place) {
      final normPid = BusinessLocationData.normalizePlaceId(place.id);
      if (normPid != null && existingPlaceIds.contains(normPid)) {
        return false;
      }
      final placePhone = (place.phoneNumber ?? '').trim();
      if (placePhone.isNotEmpty) {
        final p10 = PhoneNormalizer.last10(placePhone);
        if (p10.length >= 7 && existingPhones10.contains(p10)) {
          return false;
        }
      }
      final cleanPlaceName = place.name.trim().toLowerCase();
      for (final entry in allEntries) {
        final cName = entry.contact.name.trim().toLowerCase();
        final cCompany = entry.contact.company.trim().toLowerCase();
        final sameName = cleanPlaceName.isNotEmpty &&
            (cName == cleanPlaceName || cCompany == cleanPlaceName);
        if (sameName) {
          final meters = LocationHelper.haversineDistanceMeters(
            entry.latitude,
            entry.longitude,
            place.latitude,
            place.longitude,
          );
          if (meters <= 150.0) return false;
        }
      }
      return true;
    }).toList();
  }

  Future<void> _hydrateMissingCoordinates({
    required List<ScannedContactModel> directoryContacts,
    required List<AppContact> deviceContacts,
    List<ScannedContactModel>? remoteDirectoryContacts,
  }) async {
    if (!_attached) return;
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }

    // Collect unique text addresses needing geocoding (directory & SmartCard users prioritized first).
    // Cross-user /users/:id/profile lookups are intentionally avoided because /match-phones and
    // /categories/directory/search already return businessLocation & address directly without IDOR 403s.
    final pendingAddresses = <String>[];
    void considerAddress(String rawAddr) {
      final clean = rawAddr.trim();
      if (clean.length < 4) return;
      if (_geocodeCache.containsKey(clean) ||
          _geocodingQueries.contains(clean)) {
        return;
      }
      if (pendingAddresses.length < 24) {
        _geocodingQueries.add(clean);
        pendingAddresses.add(clean);
      }
    }

    final prioritizedDirectory = <ScannedContactModel>[
      ...(remoteDirectoryContacts ?? _remoteDirectoryContacts),
      ...List<ScannedContactModel>.from(directoryContacts)
        ..sort((a, b) => (a.isSmartCardUser ? 0 : 1).compareTo(b.isSmartCardUser ? 0 : 1)),
    ];

    for (final c in prioritizedDirectory) {
      if (c.resolvedBusinessLocation != null) continue;
      final q = buildAddressQuery(
        address: c.address,
        district: c.district,
        stateName: c.stateName,
        pinCode: c.pinCode,
      );
      if (q.isNotEmpty) considerAddress(q);
    }
    for (final d in deviceContacts) {
      if (d.addresses.isEmpty) continue;
      final q = buildAddressQuery(address: d.primaryAddress);
      if (q.isNotEmpty) considerAddress(q);
    }

    if (pendingAddresses.isEmpty) {
      return;
    }

    state = state.copyWith(isResolvingContacts: true);
    bool updatedAny = false;

    try {
      // Geocode unique contact text addresses via LocationHelper
      for (final query in pendingAddresses) {
        if (!_attached) return;
        try {
          final locations = await LocationHelper.searchLocationsByGeocoding(query)
              .timeout(const Duration(seconds: 5));
          if (locations.isNotEmpty) {
            _geocodeCache[query] = (
              lat: locations.first.latitude,
              lng: locations.first.longitude,
            );
            updatedAny = true;
          } else {
            _geocodeCache[query] = null;
          }
        } catch (_) {
          _geocodeCache[query] = null;
        } finally {
          _geocodingQueries.remove(query);
        }
      }
    } finally {
      if (_attached) {
        if (updatedAny) {
          _recomputeWithState(state.copyWith(isResolvingContacts: false));
        } else {
          state = state.copyWith(isResolvingContacts: false);
        }
      }
    }
  }

  /// Builds a clean single-line geocoding string from structured address fields.
  static String buildAddressQuery({
    String address = '',
    String? district,
    String? stateName,
    String? pinCode,
  }) {
    final parts = <String>[];
    void addPart(String? raw) {
      final clean = (raw ?? '').trim();
      if (clean.isEmpty || clean.toLowerCase() == 'null') return;
      if (!parts.any((p) => p.toLowerCase() == clean.toLowerCase())) {
        parts.add(clean);
      }
    }

    addPart(address);
    addPart(district);
    addPart(stateName);
    addPart(pinCode);
    return parts.join(', ');
  }

  List<NearbyDirectoryCandidate> _buildResolvedCandidates({
    required List<ScannedContactModel> directoryContacts,
    required List<AppContact> deviceContacts,
    required List<CardModel> cards,
    required CardSearchSettingsState searchSettings,
    CardProfessionsState? cardProfessions,
    required UserModel? ownerUser,
    required CardProfileDetails? activeCardDetails,
    required double centerLat,
    required double centerLng,
    required String centerLabel,
    String? centerAddress,
    required bool usingFallback,
  }) {
    final ownContacts = buildOwnSearchableCardContacts(
      cards: cards,
      searchSettings: searchSettings,
      cardProfessions: cardProfessions,
      ownerUser: ownerUser,
      activeCardDetails: activeCardDetails,
      fallbackLat: usingFallback ? null : centerLat,
      fallbackLng: usingFallback ? null : centerLng,
      fallbackLabel: centerLabel,
      fallbackAddress: centerAddress,
    );
    final combinedContacts = <ScannedContactModel>[
      ...ownContacts,
      ..._remoteDirectoryContacts,
      ...directoryContacts,
    ];

    return buildDirectoryCandidates(
      directoryContacts: combinedContacts,
      deviceContacts: deviceContacts,
      profileLocations: _profileLocationCache,
      geocodedCoordinates: _geocodeCache,
      ownUserId: _ownUserId,
    );
  }

  /// Builds SmartCard directory entries for user cards explicitly enabled in
  /// Profile Settings (`CardSearchSettingsSection`).
  static List<ScannedContactModel> buildOwnSearchableCardContacts({
    required List<CardModel> cards,
    required CardSearchSettingsState searchSettings,
    CardProfessionsState? cardProfessions,
    UserModel? ownerUser,
    CardProfileDetails? activeCardDetails,
    double? fallbackLat,
    double? fallbackLng,
    String fallbackLabel = '',
    String? fallbackAddress,
  }) {
    if (cards.isEmpty) return const [];
    final results = <ScannedContactModel>[];

    for (final card in cards) {
      if (card.isSuspended) continue;
      final pref = searchSettings.preferenceForCard(card);
      if (!pref.isSearchEnabled) continue;

      final int cardKey = CardSearchSettingsState.keyForCard(card);
      final String selectedCat = (pref.category ?? '').trim();
      final List<String> assignedProfessions = <String>{
        ...?cardProfessions
            ?.professionsForCard(card)
            .map((p) => p.name.trim())
            .where((n) => n.isNotEmpty),
        ...card.professions.map((n) => n.trim()).where((n) => n.isNotEmpty),
      }.toList();
      final String effectiveDesignation = selectedCat.isNotEmpty
          ? selectedCat
          : ((card.designation ?? '').trim().isNotEmpty
              ? (card.designation ?? '').trim()
              : (assignedProfessions.isNotEmpty
                  ? assignedProfessions.first
                  : ''));

      BusinessLocationData? cardLoc = card.businessLocation ??
          ((activeCardDetails != null && (card.isPrimary || cards.length <= 1))
              ? activeCardDetails.businessLocation
              : null) ??
          ownerUser?.businessLocation;

      if (cardLoc == null &&
          fallbackLat != null &&
          fallbackLng != null &&
          fallbackLat.isFinite &&
          fallbackLng.isFinite) {
        final addrLabel = (fallbackAddress ?? '').trim().isNotEmpty
            ? fallbackAddress!.trim()
            : fallbackLabel;
        cardLoc = BusinessLocationData(
          latitude: fallbackLat,
          longitude: fallbackLng,
          address: addrLabel,
          businessName: card.companyName.trim().isNotEmpty
              ? card.companyName.trim()
              : card.name.trim(),
          placeName: fallbackLabel,
        );
      }

      final displayName = card.companyName.trim().isNotEmpty
          ? card.companyName.trim()
          : (card.name.trim().isNotEmpty
              ? card.name.trim()
              : (ownerUser?.displayName ?? 'My SmartCard'));

      final phone = card.phone.trim().isNotEmpty
          ? card.phone.trim()
          : (ownerUser?.phone?.trim() ?? '');
      final email = (card.email ?? '').trim().isNotEmpty
          ? card.email!.trim()
          : (ownerUser?.email?.trim() ?? '');
      final uid = (ownerUser?.id?.trim().isNotEmpty == true)
          ? ownerUser!.id!.trim()
          : (card.accountUserId > 0 ? card.accountUserId.toString() : '');

      results.add(
        ScannedContactModel(
          id: 'own_searchable_$cardKey',
          name: displayName,
          phone: phone,
          email: email,
          company: card.companyName.trim(),
          designation: effectiveDesignation,
          primaryDesignation: selectedCat.isNotEmpty ? selectedCat : null,
          website: '',
          socialLinks: const [],
          corporateTags: assignedProfessions,
          createdAt: DateTime.fromMillisecondsSinceEpoch(0),
          address: ownerUser?.address?.trim() ?? fallbackAddress?.trim() ?? '',
          district: ownerUser?.district?.trim(),
          stateName: ownerUser?.state?.trim(),
          pinCode: ownerUser?.pincode?.trim(),
          source: 'smart_card',
          isMatched: true,
          matchedUserId: uid.isNotEmpty ? uid : null,
          companyLogo: card.companyLogo,
          profileImage: card.profileImageName,
          businessLocation: cardLoc,
        ),
      );
    }
    return results;
  }

  /// Combines [directoryContacts] and native [deviceContacts] cleanly without
  /// creating duplicate rows for the same contact.
  static List<NearbyDirectoryCandidate> buildDirectoryCandidates({
    required List<ScannedContactModel> directoryContacts,
    required List<AppContact> deviceContacts,
    Map<String, BusinessLocationData?> profileLocations = const {},
    Map<String, ({double lat, double lng})?> geocodedCoordinates = const {},
    String? ownUserId,
  }) {
    final Map<String, AppContact> deviceById = {
      for (final d in deviceContacts)
        if (d.id.trim().isNotEmpty) d.id.trim(): d,
    };
    final Map<String, AppContact> deviceByPhone10 = {};
    final Map<String, AppContact> deviceByEmail = {};
    for (final d in deviceContacts) {
      for (final p in d.phones) {
        final p10 = PhoneNormalizer.last10(p.number);
        if (p10.length >= 7) deviceByPhone10.putIfAbsent(p10, () => d);
      }
      for (final e in d.emails) {
        final clean = e.address.trim().toLowerCase();
        if (clean.isNotEmpty) deviceByEmail.putIfAbsent(clean, () => d);
      }
    }

    final Set<String> consumedDeviceIds = {};
    final Set<String> seenKeys = {};
    final List<NearbyDirectoryCandidate> candidates = [];

    AppContact? matchDeviceFor(ScannedContactModel c) {
      final devId = (c.deviceContactId ?? '').trim();
      if (devId.isNotEmpty && deviceById.containsKey(devId)) {
        return deviceById[devId];
      }
      final rawId = c.id.replaceFirst('phone_', '').replaceFirst('matched_', '');
      if (rawId.isNotEmpty && deviceById.containsKey(rawId)) {
        return deviceById[rawId];
      }
      for (final p in c.allPhoneNumbers) {
        final p10 = PhoneNormalizer.last10(p);
        if (p10.length >= 7 && deviceByPhone10.containsKey(p10)) {
          return deviceByPhone10[p10];
        }
      }
      final cleanEmail = c.email.trim().toLowerCase();
      if (cleanEmail.isNotEmpty && deviceByEmail.containsKey(cleanEmail)) {
        return deviceByEmail[cleanEmail];
      }
      return null;
    }

    // 1. Add all ViewModel contacts (own searchable -> remote directory -> matched -> regular)
    int sourcePriority(ScannedContactModel x) {
      if (x.id.startsWith('own_searchable_')) return 0;
      if (x.id.startsWith('dir_card_')) return 1;
      if (x.isSmartCardUser) return 2;
      return 3;
    }

    final sortedSource = List<ScannedContactModel>.from(directoryContacts)
      ..sort((a, b) => sourcePriority(a).compareTo(sourcePriority(b)));

    final Set<String> seenRemoteDirUserIds = {};
    for (final c in sortedSource) {
      final matchedUid = (c.matchedUserId ?? '').trim();
      if (ownUserId != null &&
          ownUserId.isNotEmpty &&
          (c.id.startsWith('matched_') || c.id.startsWith('dir_card_')) &&
          matchedUid == ownUserId) {
        continue;
      }

      final bool isOwnSearchableCard = c.id.startsWith('own_searchable_');
      final bool isRemoteDirCard = c.id.startsWith('dir_card_');
      final linkedDevice =
          (isOwnSearchableCard || isRemoteDirCard) ? null : matchDeviceFor(c);
      if (linkedDevice != null) {
        consumedDeviceIds.add(linkedDevice.id);
      }

      final p10 = PhoneNormalizer.last10(c.phone);
      final cleanEmail = c.email.trim().toLowerCase();
      final String dedupeKey;
      if (isOwnSearchableCard) {
        dedupeKey = c.id;
      } else if (isRemoteDirCard &&
          matchedUid.isNotEmpty &&
          matchedUid.toLowerCase() != 'null') {
        if (seenRemoteDirUserIds.add('u:$matchedUid')) {
          dedupeKey = 'u:$matchedUid';
        } else {
          dedupeKey = c.id;
        }
      } else if (matchedUid.isNotEmpty && matchedUid.toLowerCase() != 'null') {
        dedupeKey = 'u:$matchedUid';
      } else if (p10.length >= 7) {
        dedupeKey = 'p:$p10|${c.company.trim().toLowerCase()}';
      } else if (cleanEmail.isNotEmpty) {
        dedupeKey = 'e:$cleanEmail';
      } else {
        dedupeKey = 'id:${c.id}';
      }
      if (!seenKeys.add(dedupeKey)) continue;

      final enrichedAddress = c.address.trim().isNotEmpty
          ? c.address.trim()
          : (linkedDevice?.primaryAddress.trim() ?? '');
      final enrichedCompany = c.company.trim().isNotEmpty
          ? c.company.trim()
          : (linkedDevice?.company?.trim() ?? '');
      final enrichedDesignation = c.designation.trim().isNotEmpty
          ? c.designation.trim()
          : (linkedDevice?.jobTitle?.trim() ?? '');

      BusinessLocationData? explicitLoc = c.resolvedBusinessLocation;
      if (explicitLoc == null && matchedUid.isNotEmpty) {
        explicitLoc = profileLocations[matchedUid];
      }

      double? lat = explicitLoc?.latitude;
      double? lng = explicitLoc?.longitude;
      bool hasExplicit = explicitLoc != null;

      final addressQuery = buildAddressQuery(
        address: enrichedAddress,
        district: c.district,
        stateName: c.stateName,
        pinCode: c.pinCode,
      );
      if ((lat == null || lng == null) && addressQuery.isNotEmpty) {
        final geo = geocodedCoordinates[addressQuery];
        if (geo != null) {
          lat = geo.lat;
          lng = geo.lng;
        }
      }

      final effectiveContact = c.copyWith(
        address: enrichedAddress,
        company: enrichedCompany,
        designation: enrichedDesignation,
        businessLocation: explicitLoc ?? c.businessLocation,
      );

      final locLabel = explicitLoc != null
          ? explicitLoc.shortLabel
          : (addressQuery.isNotEmpty ? addressQuery : '');

      candidates.add(
        NearbyDirectoryCandidate(
          contact: effectiveContact,
          appContact: linkedDevice,
          latitude: lat,
          longitude: lng,
          locationLabel: locLabel,
          hasExplicitMapLocation: hasExplicit,
        ),
      );
    }

    // 2. Append remaining native device contacts that were not merged above
    for (final d in deviceContacts) {
      if (consumedDeviceIds.contains(d.id)) continue;
      final p10 = PhoneNormalizer.last10(d.primaryPhone);
      final cleanEmail = d.primaryEmail.trim().toLowerCase();
      final dedupeKey = p10.length >= 7
          ? 'p:$p10|${(d.company ?? '').trim().toLowerCase()}'
          : (cleanEmail.isNotEmpty ? 'e:$cleanEmail' : 'dev:${d.id}');
      if (!seenKeys.add(dedupeKey)) continue;

      final addressQuery = buildAddressQuery(address: d.primaryAddress);
      final geo = addressQuery.isNotEmpty ? geocodedCoordinates[addressQuery] : null;

      final lightModel = ScannedContactModel(
        id: 'phone_${d.id}',
        deviceContactId: d.id,
        name: d.displayName.isNotEmpty ? d.displayName : 'Contact',
        company: d.company ?? '',
        designation: d.jobTitle ?? '',
        phone: d.primaryPhone,
        alternativePhone: d.phones.length > 1 ? d.phones[1].number : null,
        email: d.primaryEmail,
        website: d.primaryWebsite,
        address: d.primaryAddress,
        socialLinks: const [],
        source: 'phone',
        syncStatus: 'synced',
        isFavorite: d.isFavorite,
        createdAt: d.createdAt,
      );

      candidates.add(
        NearbyDirectoryCandidate(
          contact: lightModel,
          appContact: d,
          latitude: geo?.lat,
          longitude: geo?.lng,
          locationLabel: addressQuery,
          hasExplicitMapLocation: false,
        ),
      );
    }

    return candidates;
  }

  /// Merges curated default categories with valid non-placeholder categories from contact cards.
  static List<String> buildAvailableCategories(
    List<NearbyDirectoryCandidate> candidates,
  ) {
    final result = <String>[];
    final seenLower = <String>{};

    void addCat(String? raw, {bool allowCurated = false}) {
      final clean = (raw ?? '').trim();
      if (clean.isEmpty || clean.length > 42) return;
      if (!allowCurated && ScannedContactModel.isGenericCategoryLabel(clean)) {
        return;
      }
      if (seenLower.add(clean.toLowerCase())) {
        result.add(clean);
      }
    }

    for (final cat in kDefaultDirectoryCategories) {
      addCat(cat, allowCurated: true);
    }
    for (final c in candidates) {
      if (c.isSmartCardUser) {
        addCat(c.contact.primaryDesignation);
        addCat(c.contact.designation);
        addCat(c.contact.corporateDepartment);
        addCat(c.contact.corporateGroup);
        for (final tag in c.contact.corporateTags) {
          addCat(tag);
        }
      }
    }
    return result;
  }

  /// Filters candidates by radius, optional category, & search query, then ranks them into
  /// Priority 1 (SmartCard business users) and Priority 2 (regular contacts),
  /// each sorted nearest-first by distance.
  static ({
    List<NearbyDirectoryEntry> smartCards,
    List<NearbyDirectoryEntry> regular,
  }) filterAndRankEntries({
    required List<NearbyDirectoryCandidate> candidates,
    required double centerLat,
    required double centerLng,
    double radiusKm = 10.0,
    String searchQuery = '',
    String? selectedCategory,
  }) {
    if (!centerLat.isFinite || !centerLng.isFinite) {
      return (smartCards: const [], regular: const []);
    }

    final cleanQuery = searchQuery.trim().toLowerCase();
    final cleanCategory = (selectedCategory ?? '').trim().toLowerCase();
    final bool isSmartCardCategory =
        cleanCategory == kSmartCardMemberCategory.toLowerCase();
    final List<NearbyDirectoryEntry> smartCards = [];
    final List<NearbyDirectoryEntry> regular = [];

    for (final candidate in candidates) {
      if (!candidate.hasCoordinates) continue;

      final distanceMeters = LocationHelper.haversineDistanceMeters(
        centerLat,
        centerLng,
        candidate.latitude!,
        candidate.longitude!,
      );
      if (!distanceMeters.isFinite) continue;

      final distanceKm = distanceMeters / 1000.0;
      if (distanceKm > radiusKm + 1e-6) continue;

      final c = candidate.contact;
      if (cleanCategory.isNotEmpty) {
        if (isSmartCardCategory) {
          if (!candidate.isSmartCardUser) continue;
        } else if (!_matchesQuery(c, candidate, cleanCategory)) {
          continue;
        }
      }
      if (cleanQuery.isNotEmpty && !_matchesQuery(c, candidate, cleanQuery)) {
        continue;
      }

      final entry = NearbyDirectoryEntry(
        contact: c,
        appContact: candidate.appContact,
        isSmartCardUser: candidate.isSmartCardUser,
        distanceKm: distanceKm,
        latitude: candidate.latitude!,
        longitude: candidate.longitude!,
        locationLabel: candidate.locationLabel.isNotEmpty
            ? candidate.locationLabel
            : c.address.trim(),
        category: c.categoryLabel,
        hasExplicitMapLocation: candidate.hasExplicitMapLocation,
      );

      if (entry.isSmartCardUser) {
        smartCards.add(entry);
      } else {
        regular.add(entry);
      }
    }

    smartCards.sort((a, b) {
      final distCmp = a.distanceKm.compareTo(b.distanceKm);
      if (distCmp != 0) return distCmp;
      if (a.hasExplicitMapLocation != b.hasExplicitMapLocation) {
        return a.hasExplicitMapLocation ? -1 : 1;
      }
      return a.contact.name.toLowerCase().compareTo(b.contact.name.toLowerCase());
    });

    regular.sort((a, b) {
      final distCmp = a.distanceKm.compareTo(b.distanceKm);
      if (distCmp != 0) return distCmp;
      return a.contact.name.toLowerCase().compareTo(b.contact.name.toLowerCase());
    });

    return (smartCards: smartCards, regular: regular);
  }

  static bool _matchesQuery(
    ScannedContactModel c,
    NearbyDirectoryCandidate candidate,
    String q,
  ) {
    final fields = <String>[
      c.name,
      c.company,
      c.designation,
      c.primaryDesignation ?? '',
      c.categoryLabel,
      c.address,
      c.district ?? '',
      c.stateName ?? '',
      c.pinCode ?? '',
      c.phone,
      c.email,
      c.website,
      c.corporateGroup ?? '',
      c.corporateDepartment ?? '',
      candidate.locationLabel,
      ...c.allCompanies,
      ...c.corporateTags,
    ];
    for (final f in fields) {
      if (f.trim().toLowerCase().contains(q)) return true;
    }
    return false;
  }
}

final nearbyDirectoryViewModelProvider =
    NotifierProvider<NearbyDirectoryViewModel, NearbyDirectoryState>(
  NearbyDirectoryViewModel.new,
);
