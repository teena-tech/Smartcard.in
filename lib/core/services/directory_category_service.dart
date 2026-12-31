import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:smartcard_flutter/core/services/api_config.dart';
import 'package:smartcard_flutter/core/services/dio_client.dart';
import 'package:smartcard_flutter/core/services/location_helper.dart';
import 'package:smartcard_flutter/features/contacts_screen/data/models/scanned_contact_model.dart';

@immutable
class DirectoryCategoryItem {
  final int id;
  final String? code;
  final int? parentId;
  final String? parentName;
  final int level;
  final String name;
  final String slug;
  final String? suggestedListingTypes;

  const DirectoryCategoryItem({
    required this.id,
    this.code,
    this.parentId,
    this.parentName,
    required this.level,
    required this.name,
    required this.slug,
    this.suggestedListingTypes,
  });

  bool get isMainCategory => level == 1;
  bool get isSubcategory => level >= 2;
}

@immutable
class DirectoryCategoryPayload {
  final List<DirectoryCategoryItem> allCategories;
  final List<DirectoryCategoryItem> mainCategories;
  final Map<String, List<String>> classificationFields;
  final int level1Count;
  final int level2Count;

  const DirectoryCategoryPayload({
    required this.allCategories,
    required this.mainCategories,
    required this.classificationFields,
    required this.level1Count,
    required this.level2Count,
  });
}

class DirectoryCategoryService {
  DirectoryCategoryService._();
  static final DirectoryCategoryService instance = DirectoryCategoryService._();

  DirectoryCategoryPayload? _cachedPayload;
  Future<DirectoryCategoryPayload>? _inFlight;

  DirectoryCategoryPayload? get cachedPayload => _cachedPayload;

  void clearCache() {
    _cachedPayload = null;
  }

  Future<DirectoryCategoryPayload> fetchCategories({
    bool forceRefresh = false,
  }) {
    if (!forceRefresh && _cachedPayload != null) {
      return Future.value(_cachedPayload!);
    }
    if (!forceRefresh && _inFlight != null) {
      return _inFlight!;
    }

    final future = _loadFromApi().whenComplete(() {
      _inFlight = null;
    });
    _inFlight = future;
    return future;
  }

  Future<DirectoryCategoryPayload> _loadFromApi() async {
    final response = await DioClient().dio.get(ApiConfig.categories);
    final raw = response.data;
    final data = raw is Map<String, dynamic>
        ? raw
        : (raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{});

    final treeList = (data['categories'] as List?) ?? const [];
    final all = <DirectoryCategoryItem>[];
    final mains = <DirectoryCategoryItem>[];

    void walkNode(dynamic rawNode, String? parentName) {
      if (rawNode is! Map) return;
      final node = Map<String, dynamic>.from(rawNode);
      final id = int.tryParse(node['id']?.toString() ?? '') ?? 0;
      if (id <= 0) return;

      final level = int.tryParse(node['level']?.toString() ?? '') ?? 1;
      final name = (node['name'] ?? '').toString().trim();
      if (name.isEmpty) return;

      final item = DirectoryCategoryItem(
        id: id,
        code: node['code']?.toString(),
        parentId: int.tryParse(node['parent_id']?.toString() ?? ''),
        parentName: parentName,
        level: level,
        name: name,
        slug: (node['slug'] ?? '').toString(),
        suggestedListingTypes: node['suggested_listing_types']?.toString(),
      );

      all.add(item);
      if (level == 1) {
        mains.add(item);
      }

      final children = (node['subcategories'] as List?) ?? const [];
      for (final child in children) {
        walkNode(child, name);
      }
    }

    for (final node in treeList) {
      walkNode(node, null);
    }

    final rawFields = data['classification_fields'];
    final classificationFields = <String, List<String>>{};
    if (rawFields is Map) {
      for (final entry in rawFields.entries) {
        final key = entry.key.toString();
        final values = (entry.value as List?)
                ?.map((e) => e.toString())
                .where((e) => e.trim().isNotEmpty)
                .toList() ??
            const <String>[];
        classificationFields[key] = values;
      }
    }

    final counts = data['counts'] is Map
        ? Map<String, dynamic>.from(data['counts'] as Map)
        : const <String, dynamic>{};

    final payload = DirectoryCategoryPayload(
      allCategories: all,
      mainCategories: mains,
      classificationFields: classificationFields,
      level1Count: int.tryParse(counts['level_1']?.toString() ?? '') ?? mains.length,
      level2Count: int.tryParse(counts['level_2']?.toString() ?? '') ??
          all.where((c) => c.level == 2).length,
    );

    _cachedPayload = payload;
    return payload;
  }

  Future<Map<String, dynamic>> suggestCategory({
    required String suggestedName,
    int? parentCategoryId,
    String? listingType,
    String? notes,
  }) async {
    final response = await DioClient().dio.post(
      ApiConfig.suggestCategory,
      data: {
        'suggested_name': suggestedName.trim(),
        'parent_category_id': ?parentCategoryId,
        if (listingType != null && listingType.trim().isNotEmpty)
          'listing_type': listingType.trim(),
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      },
    );

    final raw = response.data;
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return const {'success': true};
  }

  String? _pickCleanString(dynamic raw) {
    if (raw == null) return null;
    final clean = raw.toString().trim();
    if (clean.isEmpty ||
        clean.toLowerCase() == 'null' ||
        clean.toLowerCase() == 'undefined') {
      return null;
    }
    return clean;
  }

  Future<List<Map<String, dynamic>>> fetchCardSearchSettings(
    String userId,
  ) async {
    final cleanUid = userId.trim();
    if (cleanUid.isEmpty) return const [];

    final response = await DioClient().dio.get(
      ApiConfig.userCardSearchSettings(cleanUid),
      options: Options(headers: {'x-background-sync': 'true'}),
    );
    final raw = response.data;
    final data = raw is Map<String, dynamic>
        ? raw
        : (raw is Map ? Map<String, dynamic>.from(raw) : const <String, dynamic>{});
    final items = (data['items'] as List?) ?? const [];
    return items
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<Map<String, dynamic>?> saveCardSearchSettings({
    required String userId,
    required int cardId,
    bool? isSearchEnabled,
    int? categoryId,
    String? category,
    String? parentCategoryName,
    bool clearCategory = false,
  }) async {
    final cleanUid = userId.trim();
    if (cleanUid.isEmpty || cardId <= 0) return null;

    final body = <String, dynamic>{
      'is_search_enabled': ?isSearchEnabled,
      if (categoryId != null && categoryId > 0) 'category_id': categoryId,
      if (category != null && category.trim().isNotEmpty)
        'category': category.trim(),
      if (parentCategoryName != null && parentCategoryName.trim().isNotEmpty)
        'parent_category_name': parentCategoryName.trim(),
      if (clearCategory) 'clear_category': true,
    };

    Response response;
    try {
      response = await DioClient().dio.put(
        ApiConfig.updateCardSearchSettings(cleanUid, cardId),
        data: body,
        options: Options(headers: {'x-background-sync': 'true'}),
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 405) {
        response = await DioClient().dio.post(
          ApiConfig.updateCardSearchSettings(cleanUid, cardId),
          data: body,
          options: Options(headers: {'x-background-sync': 'true'}),
        );
      } else {
        rethrow;
      }
    }

    final raw = response.data;
    if (raw is Map) {
      final map = Map<String, dynamic>.from(raw);
      if (map['item'] is Map) {
        return Map<String, dynamic>.from(map['item'] as Map);
      }
      return map;
    }
    return null;
  }

  Future<List<ScannedContactModel>> searchDirectory({
    String? query,
    String? category,
    double? lat,
    double? lng,
    double? radiusKm,
    int limit = 150,
    bool excludeSelf = false,
  }) async {
    final qp = <String, dynamic>{
      'limit': limit,
      if (excludeSelf) 'exclude_self': 'true',
      if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
      if (category != null && category.trim().isNotEmpty)
        'category': category.trim(),
      if (lat != null && lat.isFinite) 'lat': lat,
      if (lng != null && lng.isFinite) 'lng': lng,
      if (radiusKm != null && radiusKm.isFinite && radiusKm > 0)
        'radius_km': radiusKm,
    };

    final response = await DioClient().dio.get(
      ApiConfig.directorySearch,
      queryParameters: qp,
      options: Options(headers: {'x-background-sync': 'true'}),
    );

    final raw = response.data;
    final data = raw is Map<String, dynamic>
        ? raw
        : (raw is Map ? Map<String, dynamic>.from(raw) : const <String, dynamic>{});
    final items = (data['items'] as List?) ?? const [];

    final contacts = <ScannedContactModel>[];
    for (final rawItem in items) {
      if (rawItem is! Map) continue;
      final item = Map<String, dynamic>.from(rawItem);

      final cardId =
          int.tryParse((item['card_id'] ?? item['work_profile_id'])?.toString() ?? '') ?? 0;
      final uid = _pickCleanString(item['user_id']);
      final companyName = _pickCleanString(item['company_name']) ?? '';
      final ownerName = _pickCleanString(item['name']) ?? '';
      final displayName = ownerName.isNotEmpty
          ? ownerName
          : (companyName.isNotEmpty ? companyName : 'SmartCard Member');

      final rawCat = _pickCleanString(item['category']);
      final rawDesignation = _pickCleanString(item['designation']);
      final parsedProfessions = (item['professions'] as List?)
              ?.map((p) => _pickCleanString(p))
              .whereType<String>()
              .toList() ??
          const <String>[];
      final effectiveDesignation =
          (rawDesignation != null && rawDesignation.isNotEmpty)
              ? rawDesignation
              : (rawCat ??
                  (parsedProfessions.isNotEmpty
                      ? parsedProfessions.first
                      : ''));

      final cardKey = cardId > 0 ? cardId.toString() : (uid ?? displayName);
      contacts.add(
        ScannedContactModel(
          id: 'dir_card_$cardKey',
          name: displayName,
          company: companyName,
          designation: effectiveDesignation,
          primaryDesignation: rawCat ??
              (parsedProfessions.isNotEmpty ? parsedProfessions.first : null),
          phone: _pickCleanString(item['phone']) ?? '',
          whatsApp: _pickCleanString(item['whatsapp_number']),
          email: _pickCleanString(item['email']) ?? '',
          website: _pickCleanString(item['website']) ?? '',
          address: _pickCleanString(item['address']) ?? '',
          district: _pickCleanString(item['city']),
          stateName: _pickCleanString(item['state']),
          pinCode: _pickCleanString(item['pincode']),
          socialLinks: const [],
          corporateTags: parsedProfessions,
          source: 'smart_card',
          isMatched: true,
          matchedUserId: uid,
          cardUrl: _pickCleanString(item['card_url']),
          profileImage: _pickCleanString(item['profile_image']),
          matchedProfileImage: _pickCleanString(item['profile_image']),
          companyLogo: _pickCleanString(item['company_logo']),
          corporateDepartment: _pickCleanString(item['parent_category_name']),
          businessLocation: BusinessLocationData.fromJson(item),
          createdAt: DateTime.fromMillisecondsSinceEpoch(0),
        ),
      );
    }

    return contacts;
  }

  /// Records a completed directory search and returns its `search_log_id` so
  /// subsequent button clicks (Call / Website / Directions / WhatsApp / View Card)
  /// can be linked back to this search in PostgreSQL.
  Future<int?> logDirectorySearch({
    String? searchQuery,
    String? categoryName,
    String? locationName,
    double? latitude,
    double? longitude,
    double? radiusKm,
    int smartcardResultsCount = 0,
    int regularResultsCount = 0,
    int googleResultsCount = 0,
    String source = 'dashboard',
  }) async {
    final cleanQuery = (searchQuery ?? '').trim();
    final cleanCategory = (categoryName ?? '').trim();
    if (cleanQuery.isEmpty && cleanCategory.isEmpty) return null;

    try {
      final response = await DioClient().dio.post(
        ApiConfig.directoryLogSearch,
        data: {
          if (cleanQuery.isNotEmpty) 'search_query': cleanQuery,
          if (cleanCategory.isNotEmpty) 'category_name': cleanCategory,
          if (locationName != null && locationName.trim().isNotEmpty)
            'location_name': locationName.trim(),
          if (latitude != null && latitude.isFinite) 'latitude': latitude,
          if (longitude != null && longitude.isFinite) 'longitude': longitude,
          if (radiusKm != null && radiusKm.isFinite && radiusKm > 0)
            'radius_km': radiusKm,
          'smartcard_results_count': smartcardResultsCount,
          'regular_results_count': regularResultsCount,
          'google_results_count': googleResultsCount,
          'total_results_count':
              smartcardResultsCount + regularResultsCount + googleResultsCount,
          'source': source,
        },
        options: Options(headers: {'x-background-sync': 'true'}),
      );
      final raw = response.data;
      if (raw is Map) {
        return int.tryParse(raw['search_log_id']?.toString() ?? '');
      }
    } catch (e) {
      debugPrint('⚠️ Directory search log skipped (non-fatal): $e');
    }
    return null;
  }

  /// Records a click/action on a SmartCard, Contact, or Google Maps search result.
  Future<void> logDirectoryAction({
    int? searchLogId,
    required String actionType,
    required String resultSource,
    int? targetCardId,
    int? targetUserId,
    String? targetPlaceId,
    String? targetName,
    String? targetCategory,
    String? targetPhone,
    String? targetWebsite,
    String? targetAddress,
    double? distanceKm,
    String? searchQuery,
    String? locationName,
  }) async {
    try {
      await DioClient().dio.post(
        ApiConfig.directoryLogAction,
        data: {
          if (searchLogId != null && searchLogId > 0)
            'search_log_id': searchLogId,
          'action_type': actionType,
          'result_source': resultSource,
          if (targetCardId != null && targetCardId > 0)
            'target_card_id': targetCardId,
          if (targetUserId != null && targetUserId > 0)
            'target_user_id': targetUserId,
          if (targetPlaceId != null && targetPlaceId.trim().isNotEmpty)
            'target_place_id': targetPlaceId.trim(),
          if (targetName != null && targetName.trim().isNotEmpty)
            'target_name': targetName.trim(),
          if (targetCategory != null && targetCategory.trim().isNotEmpty)
            'target_category': targetCategory.trim(),
          if (targetPhone != null && targetPhone.trim().isNotEmpty)
            'target_phone': targetPhone.trim(),
          if (targetWebsite != null && targetWebsite.trim().isNotEmpty)
            'target_website': targetWebsite.trim(),
          if (targetAddress != null && targetAddress.trim().isNotEmpty)
            'target_address': targetAddress.trim(),
          if (distanceKm != null && distanceKm.isFinite && distanceKm >= 0)
            'distance_km': distanceKm,
          if (searchQuery != null && searchQuery.trim().isNotEmpty)
            'search_query': searchQuery.trim(),
          if (locationName != null && locationName.trim().isNotEmpty)
            'location_name': locationName.trim(),
        },
        options: Options(headers: {'x-background-sync': 'true'}),
      );
    } catch (e) {
      debugPrint('⚠️ Directory action log skipped (non-fatal): $e');
    }
  }
}
