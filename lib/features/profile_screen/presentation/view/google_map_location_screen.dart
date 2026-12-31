import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/core/constants/app_fonts.dart';
import 'package:smartcard_flutter/core/services/google_places_service.dart';
import 'package:smartcard_flutter/core/services/location_helper.dart';

/// Interactive Google Map Location picker matching the Manage Card & Profile
/// "Google Map Location" design.
class GoogleMapLocationScreen extends StatefulWidget {
  final BusinessLocationData? initialLocation;
  final String? initialBusinessName;
  final String? initialAddress;
  final Future<bool> Function(BusinessLocationData location)? onSaveLocation;
  final double? initialSearchRadiusKm;
  final List<double>? radiusOptionsKm;
  final ValueChanged<double>? onRadiusChanged;
  final String? headerTitle;
  final String? confirmButtonLabel;

  const GoogleMapLocationScreen({
    super.key,
    this.initialLocation,
    this.initialBusinessName,
    this.initialAddress,
    this.onSaveLocation,
    this.initialSearchRadiusKm,
    this.radiusOptionsKm,
    this.onRadiusChanged,
    this.headerTitle,
    this.confirmButtonLabel,
  });

  @override
  State<GoogleMapLocationScreen> createState() =>
      _GoogleMapLocationScreenState();
}

class _GoogleMapLocationScreenState extends State<GoogleMapLocationScreen> {
  static const LatLng _defaultFallbackLatLng = LatLng(10.0261, 76.3125);
  static const Color _accentRed = Color(0xFFDC2626);
  static const Color _softRedBg = Color(0xFFFCF0F0);

  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final GooglePlacesService _placesService = GooglePlacesService();

  GoogleMapController? _mapController;
  StreamSubscription<Position>? _positionStreamSub;
  Timer? _searchDebounce;

  late LatLng _selectedLatLng;
  LatLng? _currentGpsLatLng;
  late String _selectedAddress;
  late String _selectedBusinessName;
  late String _selectedShortTitle;
  String? _selectedPlaceId;
  String? _selectedPlaceName;
  double? _selectedRating;
  int? _selectedUserRatingCount;

  bool _isDetectingLocation = false;
  bool _isSearching = false;
  bool _isReverseGeocoding = false;
  bool _isSaving = false;
  bool _hasPerformedInitialCameraMove = false;
  bool _hasEmptySearchResult = false;
  List<NearbyPlaceItem> _searchResults = const <NearbyPlaceItem>[];
  BitmapDescriptor? _currentLocationMarkerIcon;
  double? _selectedRadiusKm;

  double _zoomForRadiusKm(double? km) {
    if (km == null) return 16.0;
    if (km <= 10.0) return 11.2;
    if (km <= 25.0) return 9.9;
    return 8.8;
  }

  @override
  void initState() {
    super.initState();
    _selectedRadiusKm = widget.initialSearchRadiusKm;
    final initial = widget.initialLocation;
    if (initial != null) {
      _selectedLatLng = LatLng(initial.latitude, initial.longitude);
      _selectedAddress = initial.shortLabel;
      _selectedBusinessName = initial.businessName.isNotEmpty
          ? initial.businessName
          : (widget.initialBusinessName ?? '').trim();
      _selectedShortTitle = initial.shortLabel;
      _selectedPlaceId = BusinessLocationData.normalizePlaceId(initial.placeId);
      _selectedPlaceName = initial.placeName;
      _selectedRating = initial.rating;
      _selectedUserRatingCount = initial.userRatingCount;
      _hasPerformedInitialCameraMove = true;
    } else {
      _selectedLatLng = _defaultFallbackLatLng;
      _selectedAddress = '';
      _selectedBusinessName = (widget.initialBusinessName ?? '').trim();
      _selectedShortTitle = _selectedBusinessName.isNotEmpty
          ? _selectedBusinessName
          : 'Pinned Location';
      _selectedPlaceId = null;
      _selectedPlaceName = null;
      _selectedRating = null;
      _selectedUserRatingCount = null;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _buildCurrentLocationMarkerIcon();
      _initializeLocationAndStream();
      _refreshInitialPlaceRatingIfNeeded();
    });
  }

  Future<void> _refreshInitialPlaceRatingIfNeeded() async {
    final placeId = _selectedPlaceId;
    if (placeId == null || _selectedRating != null) return;
    final res = await _placesService.fetchPlaceRating(placeId);
    if (!mounted || res == null || res.rating == null) return;
    if (_selectedPlaceId != placeId) return;
    setState(() {
      _selectedRating = res.rating;
      _selectedUserRatingCount = res.userRatingCount;
    });
  }

  Future<void> _buildCurrentLocationMarkerIcon() async {
    try {
      const double size = 64.0;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      const center = Offset(size / 2, size / 2);

      // Soft outer red circle ring
      canvas.drawCircle(
        center,
        28,
        Paint()..color = _accentRed.withValues(alpha: 0.22),
      );
      // Crisp white ring border
      canvas.drawCircle(
        center,
        16,
        Paint()..color = Colors.white,
      );
      // Solid red round center dot
      canvas.drawCircle(
        center,
        11.5,
        Paint()..color = _accentRed,
      );

      final picture = recorder.endRecording();
      final image = await picture.toImage(size.toInt(), size.toInt());
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null || !mounted) return;
      final Uint8List bytes = byteData.buffer.asUint8List();
      setState(() {
        _currentLocationMarkerIcon = BitmapDescriptor.bytes(bytes);
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _positionStreamSub?.cancel();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    _mapController?.dispose();
    super.dispose();
  }

  Future<void> _initializeLocationAndStream() async {
    final res = await LocationHelper.getSafeCurrentLocation(
      requestPermission: true,
      timeout: const Duration(seconds: 8),
    );
    if (!mounted) return;

    if (res.isSuccess) {
      final gpsLatLng =
          LatLng(res.position!.latitude, res.position!.longitude);
      setState(() {
        _currentGpsLatLng = gpsLatLng;
      });
      if (widget.initialLocation == null && !_hasPerformedInitialCameraMove) {
        _hasPerformedInitialCameraMove = true;
        await _applySelectedCoordinate(
          gpsLatLng,
          moveCamera: true,
          zoom: 16.0,
        );
      }
      await _startGpsMarkerStream();
      return;
    }

    if (res.status == LocationFetchStatus.permissionDeniedForever ||
        res.status == LocationFetchStatus.serviceDisabled) {
      _showFeedbackSnackBar(
        res.message ?? 'Location permission or GPS is disabled.',
        isError: true,
        actionLabel: 'Settings',
        onAction: () {
          if (res.status == LocationFetchStatus.serviceDisabled) {
            Geolocator.openLocationSettings();
          } else {
            Geolocator.openAppSettings();
          }
        },
      );
    }
  }

  /// Strict camera rule: background GPS stream updates ONLY the current GPS
  /// marker position without moving or zooming the camera.
  Future<void> _startGpsMarkerStream() async {
    await _positionStreamSub?.cancel();
    final stream = await LocationHelper.getSafePositionStream(
      distanceFilterMeters: 10,
    );
    if (stream == null || !mounted) return;

    _positionStreamSub = stream.listen((Position pos) {
      if (!mounted) return;
      setState(() {
        _currentGpsLatLng = LatLng(pos.latitude, pos.longitude);
      });
    });
  }

  Future<void> _moveCameraTo(LatLng target, {double zoom = 16.0}) async {
    final controller = _mapController;
    if (controller == null) return;
    try {
      await controller.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(target: target, zoom: zoom),
        ),
      );
    } catch (_) {}
  }

  Future<void> _detectCurrentLocation() async {
    if (_isDetectingLocation) return;
    _dismissSearch();
    setState(() {
      _isDetectingLocation = true;
    });

    final result = await LocationHelper.getSafeCurrentLocation(
      requestPermission: true,
      timeout: const Duration(seconds: 10),
    );

    if (!mounted) return;
    setState(() {
      _isDetectingLocation = false;
    });

    if (!result.isSuccess) {
      final bool openSettings =
          result.status == LocationFetchStatus.permissionDeniedForever ||
              result.status == LocationFetchStatus.serviceDisabled;
      _showFeedbackSnackBar(
        result.message ?? 'Unable to detect your GPS location.',
        isError: true,
        actionLabel: openSettings ? 'Settings' : null,
        onAction: openSettings
            ? () {
                if (result.status == LocationFetchStatus.serviceDisabled) {
                  Geolocator.openLocationSettings();
                } else {
                  Geolocator.openAppSettings();
                }
              }
            : null,
      );
      return;
    }

    final gpsLatLng =
        LatLng(result.position!.latitude, result.position!.longitude);
    setState(() {
      _currentGpsLatLng = gpsLatLng;
    });

    await _startGpsMarkerStream();
    await _applySelectedCoordinate(gpsLatLng, moveCamera: true, zoom: 16.5);
  }

  Future<NearbyPlaceItem?> _resolveNearestPlaceSafely(LatLng target) async {
    try {
      final places = await _placesService.fetchNearbyPlacesWithin100m(
        latitude: target.latitude,
        longitude: target.longitude,
      );
      if (places.isNotEmpty) {
        return places.first;
      }
    } catch (_) {}
    return null;
  }

  Future<void> _applySelectedCoordinate(
    LatLng target, {
    bool moveCamera = false,
    double zoom = 16.0,
    String? knownTitle,
    String? knownAddress,
    String? knownPlaceId,
    String? knownPlaceName,
    double? knownRating,
    int? knownUserRatingCount,
  }) async {
    final normalizedKnownId = BusinessLocationData.normalizePlaceId(knownPlaceId);
    final cleanKnownPlaceName = knownPlaceName?.trim();

    setState(() {
      _selectedLatLng = target;
      _selectedPlaceId = normalizedKnownId;
      _selectedPlaceName =
          (cleanKnownPlaceName != null && cleanKnownPlaceName.isNotEmpty)
              ? cleanKnownPlaceName
              : null;
      _selectedRating = knownRating;
      _selectedUserRatingCount = knownUserRatingCount;
      if (knownTitle != null && knownTitle.trim().isNotEmpty) {
        _selectedShortTitle = knownTitle.trim();
      }
      if (knownAddress != null && knownAddress.trim().isNotEmpty) {
        _selectedAddress = knownAddress.trim();
      }
      _isReverseGeocoding =
          knownAddress == null || knownAddress.trim().isEmpty;
    });

    if (moveCamera) {
      await _moveCameraTo(target, zoom: zoom);
    }

    if (knownAddress != null &&
        knownAddress.trim().isNotEmpty &&
        normalizedKnownId != null) {
      return;
    }

    final Future<ReverseGeocodeResult?> revFuture =
        (knownAddress == null || knownAddress.trim().isEmpty)
            ? LocationHelper.reverseGeocodeLocation(
                target.latitude,
                target.longitude,
              )
            : Future<ReverseGeocodeResult?>.value(null);
    final Future<NearbyPlaceItem?> nearbyFuture = normalizedKnownId == null
        ? _resolveNearestPlaceSafely(target)
        : Future<NearbyPlaceItem?>.value(null);

    final results = await Future.wait<dynamic>(<Future<dynamic>>[
      revFuture,
      nearbyFuture,
    ]);
    final rev = results[0] as ReverseGeocodeResult?;
    final nearestPlace = results[1] as NearbyPlaceItem?;

    if (!mounted) return;
    if ((_selectedLatLng.latitude - target.latitude).abs() > 1e-6 ||
        (_selectedLatLng.longitude - target.longitude).abs() > 1e-6) {
      return;
    }

    setState(() {
      _isReverseGeocoding = false;
      if (normalizedKnownId == null && nearestPlace != null) {
        final resolvedId =
            BusinessLocationData.normalizePlaceId(nearestPlace.id);
        if (resolvedId != null) {
          _selectedPlaceId = resolvedId;
          _selectedPlaceName = nearestPlace.name.trim();
        }
        _selectedRating = nearestPlace.rating;
        _selectedUserRatingCount = nearestPlace.userRatingCount;
      }

      if (knownAddress == null || knownAddress.trim().isEmpty) {
        if (rev != null) {
          final placeName = rev.shortTitle.trim().isNotEmpty
              ? rev.shortTitle.trim()
              : BusinessLocationData.formatLatLng(
                  target.latitude,
                  target.longitude,
                );
          _selectedAddress = placeName;
          _selectedShortTitle = placeName;
          if (_selectedBusinessName.isEmpty &&
              rev.suggestedBusinessName != null) {
            _selectedBusinessName = rev.suggestedBusinessName!;
          }
        } else if (nearestPlace != null && nearestPlace.name.trim().isNotEmpty) {
          _selectedAddress = nearestPlace.name.trim();
          _selectedShortTitle = nearestPlace.name.trim();
        } else {
          final coordsText = BusinessLocationData.formatLatLng(
            target.latitude,
            target.longitude,
          );
          _selectedAddress = coordsText;
          _selectedShortTitle = coordsText;
        }
      }
    });
  }

  void _onSearchChanged(String raw) {
    _searchDebounce?.cancel();
    final query = raw.trim();
    if (query.isEmpty) {
      setState(() {
        _isSearching = false;
        _hasEmptySearchResult = false;
        _searchResults = const <NearbyPlaceItem>[];
      });
      return;
    }

    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      _performPlaceSearch(query);
    });
  }

  Future<void> _performPlaceSearch(String query) async {
    final clean = query.trim();
    if (clean.isEmpty) return;

    final LatLng searchOrigin = _currentGpsLatLng ?? _selectedLatLng;

    setState(() {
      _isSearching = true;
      _hasEmptySearchResult = false;
    });

    List<NearbyPlaceItem> results = const <NearbyPlaceItem>[];
    try {
      results = await _placesService.searchPlacesByText(
        query: clean,
        biasLat: searchOrigin.latitude,
        biasLng: searchOrigin.longitude,
        maxDistanceMeters: LocationHelper.maxSearchRadiusMeters,
      );
    } catch (_) {}

    if (results.isEmpty) {
      results = await LocationHelper.searchLocationsByGeocoding(
        clean,
        centerLat: searchOrigin.latitude,
        centerLng: searchOrigin.longitude,
        maxDistanceMeters: LocationHelper.maxSearchRadiusMeters,
      );
    }

    if (!mounted) return;
    setState(() {
      _isSearching = false;
      _searchResults = results;
      _hasEmptySearchResult = results.isEmpty;
    });
  }

  Future<void> _selectSearchResult(NearbyPlaceItem item) async {
    _dismissSearch();
    _searchCtrl.text = item.name;
    final target = LatLng(item.latitude, item.longitude);
    if (_selectedBusinessName.isEmpty) {
      _selectedBusinessName = item.name;
    }
    await _applySelectedCoordinate(
      target,
      moveCamera: true,
      zoom: 16.5,
      knownTitle: item.name,
      knownAddress: item.name,
      knownPlaceId: item.id,
      knownPlaceName: item.name,
      knownRating: item.rating,
      knownUserRatingCount: item.userRatingCount,
    );
  }

  void _dismissSearch() {
    _searchFocus.unfocus();
    if (_searchResults.isNotEmpty || _isSearching || _hasEmptySearchResult) {
      setState(() {
        _searchResults = const <NearbyPlaceItem>[];
        _isSearching = false;
        _hasEmptySearchResult = false;
      });
    }
  }

  Future<void> _zoomBy(double delta) async {
    final controller = _mapController;
    if (controller == null) return;
    try {
      await controller.animateCamera(
        delta > 0 ? CameraUpdate.zoomIn() : CameraUpdate.zoomOut(),
      );
    } catch (_) {}
  }

  Future<void> _saveLocation() async {
    if (_isSaving) return;
    _dismissSearch();

    final String addressToSave = _selectedAddress.trim().isNotEmpty
        ? _selectedAddress.trim()
        : (_selectedShortTitle.trim().isNotEmpty
            ? _selectedShortTitle.trim()
            : BusinessLocationData.formatLatLng(
                _selectedLatLng.latitude,
                _selectedLatLng.longitude,
              ));

    final String businessNameToSave = _selectedBusinessName.trim().isNotEmpty
        ? _selectedBusinessName.trim()
        : (_selectedShortTitle.trim().isNotEmpty
            ? _selectedShortTitle.trim()
            : 'My Business');

    final data = BusinessLocationData(
      latitude: _selectedLatLng.latitude,
      longitude: _selectedLatLng.longitude,
      address: addressToSave,
      businessName: businessNameToSave,
      placeId: _selectedPlaceId,
      placeName: (_selectedPlaceName ?? '').trim().isNotEmpty
          ? _selectedPlaceName!.trim()
          : (_selectedShortTitle.trim().isNotEmpty
              ? _selectedShortTitle.trim()
              : businessNameToSave),
      googleReviewUrl:
          BusinessLocationData.buildGoogleReviewUrl(_selectedPlaceId),
      rating: _selectedRating,
      userRatingCount: _selectedUserRatingCount,
    );

    if (widget.onSaveLocation != null) {
      setState(() {
        _isSaving = true;
      });
      bool saved = false;
      String? err;
      try {
        saved = await widget.onSaveLocation!(data);
      } catch (e) {
        err = e.toString();
      }
      if (!mounted) return;
      setState(() {
        _isSaving = false;
      });
      if (!saved) {
        _showFeedbackSnackBar(
          err?.isNotEmpty == true ? err! : 'Failed to save business location.',
          isError: true,
        );
        return;
      }
    }

    if (mounted) {
      Navigator.of(context).pop<BusinessLocationData>(data);
    }
  }

  void _showFeedbackSnackBar(
    String message, {
    bool isError = false,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: AppFonts.poppins(color: Colors.white, fontSize: 13),
        ),
        backgroundColor: isError ? AppColors.primaryRed : const Color(0xFF16A34A),
        behavior: SnackBarBehavior.floating,
        action: (actionLabel != null && onAction != null)
            ? SnackBarAction(
                label: actionLabel,
                textColor: Colors.white,
                onPressed: onAction,
              )
            : null,
      ),
    );
  }

  Set<Marker> _buildMarkers() {
    final markers = <Marker>{
      Marker(
        markerId: const MarkerId('selected_business_location'),
        position: _selectedLatLng,
        draggable: true,
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
        infoWindow: InfoWindow(
          title: _selectedShortTitle,
          snippet: BusinessLocationData.formatLatLng(
            _selectedLatLng.latitude,
            _selectedLatLng.longitude,
          ),
        ),
        onDragEnd: (LatLng newPos) {
          _applySelectedCoordinate(newPos, moveCamera: false);
        },
      ),
    };

    if (_currentGpsLatLng != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('current_gps_location'),
          position: _currentGpsLatLng!,
          anchor: const Offset(0.5, 0.5),
          icon: _currentLocationMarkerIcon ??
              BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
          infoWindow: const InfoWindow(title: 'Current Location'),
        ),
      );
    }

    return markers;
  }

  Set<Circle> _buildCircles() {
    final circles = <Circle>{};
    if (_selectedRadiusKm != null && _selectedRadiusKm! > 0) {
      circles.add(
        Circle(
          circleId: const CircleId('directory_search_radius_circle'),
          center: _selectedLatLng,
          radius: _selectedRadiusKm! * 1000.0,
          strokeWidth: 2,
          strokeColor: _accentRed,
          fillColor: _accentRed.withValues(alpha: 0.10),
        ),
      );
    }
    if (_currentGpsLatLng != null) {
      circles.add(
        Circle(
          circleId: const CircleId('current_gps_circle'),
          center: _currentGpsLatLng!,
          radius: 55,
          strokeWidth: 2,
          strokeColor: _accentRed,
          fillColor: _accentRed.withValues(alpha: 0.16),
        ),
      );
    }
    return circles;
  }

  @override
  Widget build(BuildContext context) {
    final displayTitle = _selectedShortTitle.trim().isNotEmpty
        ? _selectedShortTitle.trim()
        : (_selectedBusinessName.trim().isNotEmpty
            ? _selectedBusinessName.trim()
            : 'Pinned Location');
    final String? formattedRating = (_selectedRating != null && _selectedRating! > 0)
        ? '★ ${_selectedRating!.toStringAsFixed(1)}'
        : null;

    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      resizeToAvoidBottomInset: false,
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: _dismissSearch,
        child: SafeArea(
        child: Column(
          children: [
            // Top App Bar Header: Back Arrow + Title
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(
                      Icons.arrow_back,
                      color: Color(0xFF1E293B),
                      size: 22,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 2),
                  Expanded(
                    child: Text(
                      widget.headerTitle ?? 'Map Location',
                      style: AppFonts.poppins(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF1E293B),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Search input + Current Location card + Map Box inside a Stack so
            // search suggestions float cleanly above Current Location & Map.
            Expanded(
              child: Stack(
                children: [
                  Column(
                    children: [
                      // Search Location Box
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: const Color(0xFFE2E8F0),
                              width: 1,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.03),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: TextField(
                            controller: _searchCtrl,
                            focusNode: _searchFocus,
                            textInputAction: TextInputAction.search,
                            onChanged: _onSearchChanged,
                            onSubmitted: _performPlaceSearch,
                            style: AppFonts.poppins(
                              fontSize: 13.5,
                              color: const Color(0xFF1E293B),
                            ),
                            decoration: InputDecoration(
                              hintText: 'Search location on map...',
                              hintStyle: AppFonts.poppins(
                                fontSize: 13.5,
                                color: const Color(0xFF94A3B8),
                              ),
                              prefixIcon: const Icon(
                                Icons.search,
                                color: Color(0xFF94A3B8),
                                size: 20,
                              ),
                              suffixIcon: _isSearching
                                  ? const Padding(
                                      padding: EdgeInsets.all(12),
                                      child: SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: _accentRed,
                                        ),
                                      ),
                                    )
                                  : (_searchCtrl.text.isNotEmpty
                                      ? IconButton(
                                          icon: const Icon(
                                            Icons.close,
                                            size: 18,
                                            color: Color(0xFF94A3B8),
                                          ),
                                          onPressed: () {
                                            _searchCtrl.clear();
                                            _dismissSearch();
                                            setState(() {});
                                          },
                                        )
                                      : null),
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 13,
                              ),
                            ),
                          ),
                        ),
                      ),

                      // Current Location Detection Card
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Material(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            onTap: _detectCurrentLocation,
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: const Color(0xFFE2E8F0),
                                  width: 1,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.03),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 38,
                                    height: 38,
                                    decoration: const BoxDecoration(
                                      color: _accentRed,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.gps_fixed_rounded,
                                      color: Colors.white,
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Current Location',
                                          style: AppFonts.poppins(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                            color: _accentRed,
                                          ),
                                        ),
                                        Text(
                                          'Tap to detect & pin your GPS location',
                                          style: AppFonts.poppins(
                                            fontSize: 10.8,
                                            color: const Color(0xFF64748B),
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _softRedBg,
                                      borderRadius: BorderRadius.circular(9),
                                    ),
                                    child: _isDetectingLocation
                                        ? const SizedBox(
                                            width: 14,
                                            height: 14,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: _accentRed,
                                            ),
                                          )
                                        : Text(
                                            'Detect',
                                            style: AppFonts.poppins(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: _accentRed,
                                            ),
                                          ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),

                      if (_selectedRadiusKm != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.radar_rounded,
                                  size: 18,
                                  color: _accentRed,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Radius',
                                  style: AppFonts.poppins(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF334155),
                                  ),
                                ),
                                const Spacer(),
                                ...(widget.radiusOptionsKm ??
                                        const [10.0, 25.0, 50.0])
                                    .map((km) {
                                  final selected =
                                      (_selectedRadiusKm! - km).abs() < 0.01;
                                  return Padding(
                                    padding: const EdgeInsets.only(left: 6),
                                    child: ChoiceChip(
                                      label: Text('${km.round()} km'),
                                      selected: selected,
                                      visualDensity: VisualDensity.compact,
                                      selectedColor: _accentRed,
                                      backgroundColor: _softRedBg,
                                      labelStyle: AppFonts.poppins(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: selected
                                            ? Colors.white
                                            : _accentRed,
                                      ),
                                      onSelected: (_) {
                                        setState(() {
                                          _selectedRadiusKm = km;
                                        });
                                        widget.onRadiusChanged?.call(km);
                                        _moveCameraTo(
                                          _selectedLatLng,
                                          zoom: _zoomForRadiusKm(km),
                                        );
                                      },
                                    ),
                                  );
                                }),
                              ],
                            ),
                          ),
                        ),

                      // Interactive Rounded Google Map Container
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFFEFF3F6),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: const Color(0xFFE2E8F0),
                                width: 1,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.04),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(18),
                              child: Stack(
                                children: [
                                  if (!kIsWeb &&
                                      (defaultTargetPlatform ==
                                              TargetPlatform.macOS ||
                                          defaultTargetPlatform ==
                                              TargetPlatform.windows ||
                                          defaultTargetPlatform ==
                                              TargetPlatform.linux))
                                    Container(
                                      color: const Color(0xFFE2E8F0),
                                      alignment: Alignment.center,
                                      padding: const EdgeInsets.all(24),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.map_rounded,
                                            size: 56,
                                            color: _accentRed,
                                          ),
                                          const SizedBox(height: 12),
                                          Text(
                                            displayTitle,
                                            style: AppFonts.poppins(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w700,
                                              color: const Color(0xFF0F172A),
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            'Use the location search box above to pick any city, area, or landmark${_selectedRadiusKm != null ? ' within ${_selectedRadiusKm!.round()} km' : ''}.',
                                            textAlign: TextAlign.center,
                                            style: AppFonts.poppins(
                                              fontSize: 12.5,
                                              color: const Color(0xFF475569),
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  else
                                    GoogleMap(
                                      initialCameraPosition: CameraPosition(
                                        target: _selectedLatLng,
                                        zoom: _zoomForRadiusKm(_selectedRadiusKm),
                                      ),
                                    mapType: MapType.normal,
                                    markers: _buildMarkers(),
                                    circles: _buildCircles(),
                                    myLocationEnabled: false,
                                    myLocationButtonEnabled: false,
                                    zoomControlsEnabled: false,
                                    mapToolbarEnabled: false,
                                    compassEnabled: false,
                                    onMapCreated:
                                        (GoogleMapController controller) {
                                      _mapController = controller;
                                    },
                                    onTap: (LatLng tapped) {
                                      _dismissSearch();
                                      _applySelectedCoordinate(
                                        tapped,
                                        moveCamera: false,
                                      );
                                    },
                                  ),

                                  // Top-left floating Google Maps badge
                                  Positioned(
                                    top: 12,
                                    left: 12,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 7,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(
                                          color: const Color(0xFFE2E8F0),
                                          width: 1,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black
                                                .withValues(alpha: 0.10),
                                            blurRadius: 8,
                                            offset: const Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            width: 8,
                                            height: 8,
                                            decoration: const BoxDecoration(
                                              color: Color(0xFF16A34A),
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            'Google Maps',
                                            style: AppFonts.poppins(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: const Color(0xFF1E293B),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),

                                  // Top-right vertical zoom buttons (+ / -)
                                  Positioned(
                                    top: 12,
                                    right: 12,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          width: 38,
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius:
                                                BorderRadius.circular(11),
                                            boxShadow: [
                                              BoxShadow(
                                                color: Colors.black
                                                    .withValues(alpha: 0.10),
                                                blurRadius: 8,
                                                offset: const Offset(0, 2),
                                              ),
                                            ],
                                          ),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              InkWell(
                                                onTap: () => _zoomBy(1),
                                                borderRadius:
                                                    const BorderRadius.vertical(
                                                  top: Radius.circular(11),
                                                ),
                                                child: const SizedBox(
                                                  width: 38,
                                                  height: 36,
                                                  child: Icon(
                                                    Icons.add,
                                                    size: 19,
                                                    color: Color(0xFF1E293B),
                                                  ),
                                                ),
                                              ),
                                              const Divider(
                                                height: 1,
                                                thickness: 1,
                                                color: Color(0xFFF1F5F9),
                                              ),
                                              InkWell(
                                                onTap: () => _zoomBy(-1),
                                                borderRadius:
                                                    const BorderRadius.vertical(
                                                  bottom: Radius.circular(11),
                                                ),
                                                child: const SizedBox(
                                                  width: 38,
                                                  height: 36,
                                                  child: Icon(
                                                    Icons.remove,
                                                    size: 19,
                                                    color: Color(0xFF1E293B),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        Tooltip(
                                          message: 'Mark current location',
                                          child: Material(
                                            color: _accentRed,
                                            shape: const CircleBorder(),
                                            elevation: 4,
                                            shadowColor: _accentRed
                                                .withValues(alpha: 0.45),
                                            child: InkWell(
                                              key: const ValueKey<String>(
                                                'red_round_current_location_button',
                                              ),
                                              onTap: _detectCurrentLocation,
                                              customBorder:
                                                  const CircleBorder(),
                                              child: SizedBox(
                                                width: 42,
                                                height: 42,
                                                child: Center(
                                                  child: _isDetectingLocation
                                                      ? const SizedBox(
                                                          width: 18,
                                                          height: 18,
                                                          child:
                                                              CircularProgressIndicator(
                                                            strokeWidth: 2,
                                                            color: Colors.white,
                                                          ),
                                                        )
                                                      : const Icon(
                                                          Icons
                                                              .my_location_rounded,
                                                          size: 20,
                                                          color: Colors.white,
                                                        ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),

                                  // Floating place + coordinates callout pill
                                  Positioned(
                                    left: 24,
                                    right: 24,
                                    bottom: 62,
                                    child: IgnorePointer(
                                      child: Center(
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 8,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.white
                                                .withValues(alpha: 0.96),
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            boxShadow: [
                                              BoxShadow(
                                                color: Colors.black
                                                    .withValues(alpha: 0.12),
                                                blurRadius: 10,
                                                offset: const Offset(0, 3),
                                              ),
                                            ],
                                          ),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                displayTitle,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                textAlign: TextAlign.center,
                                                style: AppFonts.poppins(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w700,
                                                  color:
                                                      const Color(0xFF0F172A),
                                                ),
                                              ),
                                              if (_isReverseGeocoding) ...[
                                                const SizedBox(height: 1),
                                                Text(
                                                  'Fetching location...',
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: AppFonts.poppins(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                    color: _accentRed,
                                                  ),
                                                ),
                                              ] else if (formattedRating != null) ...[
                                                const SizedBox(height: 2),
                                                Text(
                                                  formattedRating,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: AppFonts.poppins(
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w600,
                                                    color: const Color(0xFFD97706),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),

                                  // Bottom dark overlay strip ("Tap map to place pin" | coords)
                                  Positioned(
                                    left: 12,
                                    right: 12,
                                    bottom: 12,
                                    child: IgnorePointer(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 10,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xEB1E293B),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                        child: Row(
                                          children: [
                                            Text(
                                              'Tap map to place pin',
                                              style: AppFonts.poppins(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w500,
                                                color: const Color(0xFFE2E8F0),
                                              ),
                                            ),
                                            if (formattedRating != null) ...[
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  formattedRating,
                                                  textAlign: TextAlign.right,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: AppFonts.poppins(
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w600,
                                                    color: const Color(0xFFFBBF24),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  // Floating autocomplete suggestions dropdown (strictly within 100 km)
                  if (_searchResults.isNotEmpty || _hasEmptySearchResult)
                    Positioned(
                      top: 58,
                      left: 16,
                      right: 16,
                      child: Material(
                        elevation: 6,
                        borderRadius: BorderRadius.circular(12),
                        color: Colors.white,
                        child: _hasEmptySearchResult
                            ? Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.location_off_outlined,
                                      color: _accentRed,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            'No places found within 100 km',
                                            style: AppFonts.poppins(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                              color: const Color(0xFF1E293B),
                                            ),
                                          ),
                                          Text(
                                            'Only locations within 100 km of your current position are shown.',
                                            style: AppFonts.poppins(
                                              fontSize: 11,
                                              color: const Color(0xFF64748B),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxHeight: 240,
                                ),
                                child: ListView.separated(
                                  padding: EdgeInsets.zero,
                                  shrinkWrap: true,
                                  itemCount: _searchResults.length,
                                  separatorBuilder: (context, index) =>
                                      const Divider(
                                    height: 1,
                                    color: Color(0xFFF1F5F9),
                                  ),
                                  itemBuilder: (context, index) {
                                    final item = _searchResults[index];
                                    return ListTile(
                                      dense: true,
                                      leading: const Icon(
                                        Icons.location_on_outlined,
                                        color: _accentRed,
                                        size: 20,
                                      ),
                                      title: Text(
                                        item.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AppFonts.poppins(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: const Color(0xFF1E293B),
                                        ),
                                      ),
                                      subtitle: item.address.isNotEmpty
                                          ? Text(
                                              item.address,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppFonts.poppins(
                                                fontSize: 11.5,
                                                color: const Color(0xFF64748B),
                                              ),
                                            )
                                          : null,
                                      trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (item.formattedRating != null) ...[
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 7,
                                                vertical: 3,
                                              ),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFFEF3C7),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                item.formattedRating!,
                                                style: AppFonts.poppins(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: const Color(0xFFB45309),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                          ],
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 7,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: _softRedBg,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              LocationHelper.formatDistance(
                                                item.distanceMeters,
                                              ),
                                              style: AppFonts.poppins(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w600,
                                                color: _accentRed,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      onTap: () => _selectSearchResult(item),
                                    );
                                  },
                                ),
                              ),
                      ),
                    ),
                ],
              ),
            ),

            // Bottom Full-Width Red Save Location CTA
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 14),
              child: SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: _isSaving ? null : _saveLocation,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _accentRed,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: _isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.location_on_outlined, size: 20),
                  label: Text(
                    _isSaving
                        ? 'Saving...'
                        : (widget.confirmButtonLabel ?? 'Save Location'),
                    style: AppFonts.poppins(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}
