import 'package:smartcard_flutter/core/services/api_config.dart';
import 'dart:convert';
import 'package:smartcard_flutter/core/services/location_helper.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/data/models/video_item.dart';

/// Parses heterogeneous backend suspension flags (`1`, `'1'`, `true`, `'true'`, `'suspended'`).
bool parseCardSuspendedFlag(dynamic raw) {
  if (raw == null) return false;
  if (raw is bool) return raw;
  if (raw is num) return raw != 0;
  final text = raw.toString().trim().toLowerCase();
  return text == '1' || text == 'true' || text == 'suspended';
}

class CardModel {
  final int userId; // matches card.user_id (which is work_profile_id)
  final int cardId;
  final int workProfileId;
  final int accountUserId;
  final int cardNo;
  final String name;
  final String companyName;
  final String phone;
  final String? email;
  final String? qrCode;
  final bool isPrimary;
  final String tabLabel;
  final String captionName;
  final bool isTemporary;
  final String? companyLogo;
  final String? designation;
  final String? backgroundImage;
  final String? backgroundColor;
  final String? textColor;
  final String? bgImageColor;
  final String? opacity;
  final String? profileImageName;
  final bool isSuspended;
  final bool isOrganization;
  final String? profileUrl; // Computed profile link from backend (CARD_BASE_URL/profile/{id})
  final String? templateId;
  final String? templateKey;
  final BusinessLocationData? businessLocation;
  final bool isSearchEnabled;
  final int? primaryCategoryId;
  final String? searchCategory;
  final String? searchParentCategoryName;
  final List<String> professions;

  bool get isCorporate => isOrganization;

  /// The URL to encode into the QR code and display/share.
  /// Reads directly from database `qr_code` field (e.g., https://thesmartcards.in/?sc=...) 
  /// matching the Preview button logic.
  String get qrData {
    final rawQr = (qrCode ?? '').trim();
    if (rawQr.isNotEmpty) {
      if (rawQr.startsWith('http://') || rawQr.startsWith('https://')) {
        return rawQr;
      }
    }
    if (profileUrl != null && profileUrl!.isNotEmpty) {
      return profileUrl!;
    }
    return '${ApiConfig.publicWebBaseUrl}/profile/$workProfileId';
  }


    CardModel({
    required this.userId,
    required this.cardId,
    required this.workProfileId,
    required this.accountUserId,
    required this.cardNo,
    required this.name,
    required this.companyName,
    required this.phone,
    required this.email,
    required this.qrCode,
    required this.isPrimary,
    required this.tabLabel,
    required this.captionName,
    this.isTemporary = false,
    this.companyLogo,
    this.designation,
    this.backgroundImage,
    this.backgroundColor,
    this.textColor,
    this.bgImageColor,
    this.opacity,
    this.profileImageName,
    this.isSuspended = false,
    this.isOrganization = false,
    this.profileUrl,
    this.templateId,
    this.templateKey,
    this.businessLocation,
    this.isSearchEnabled = false,
    this.primaryCategoryId,
    this.searchCategory,
    this.searchParentCategoryName,
    this.professions = const [],
  });


  factory CardModel.fromJson(Map<String, dynamic> json, int index, int fallbackUserId, String fallbackName, String fallbackPhone, String? fallbackEmail) {
    int parseInt(dynamic val, [int fallback = 0]) {
      if (val is int) return val;
      if (val is double) return val.toInt();
      if (val != null) return int.tryParse(val.toString()) ?? fallback;
      return fallback;
    }

    final workProfileId = parseInt(json['work_profile_id'], parseInt(json['card_id'], parseInt(json['id'], 0)));
    final cardId = parseInt(json['card_id'], workProfileId);
    final accountUserId = parseInt(
      json['account_user_id'],
      parseInt(
        json['accountUserId'],
        parseInt(
          json['owner_user_id'],
          parseInt(json['user_id'], fallbackUserId),
        ),
      ),
    );
    
    final companyName = json['company_name']?.toString() ?? '';
    final name = json['name']?.toString() ?? '';
    final cardNo = parseInt(json['card_no'], index + 1);

    final bool isOrg = json['is_organization'] == true ||
        json['is_organization'] == 1 ||
        json['is_organization'] == '1' ||
        json['is_corporate'] == true ||
        json['is_corporate'] == 1 ||
        json['is_corporate'] == '1' ||
        json['isOrganization'] == true ||
        json['isCorporate'] == true ||
        json['card_type']?.toString().toLowerCase() == 'organization' ||
        json['card_type']?.toString().toLowerCase() == 'corporate';

    // Tab label logic
    String tabLabel = companyName.trim().isNotEmpty 
        ? companyName.trim() 
        : (name.trim().isNotEmpty 
            ? name.trim() 
            : (fallbackName.trim().isNotEmpty ? fallbackName.trim() : 'Card $cardNo'));
    final captionName = companyName.trim().isNotEmpty ? companyName.trim() : (name.trim().isNotEmpty ? name.trim() : tabLabel);

    String? pickNullableText(dynamic raw) {
      if (raw == null) return null;
      final s = raw.toString().trim();
      if (s.isEmpty ||
          s.toLowerCase() == 'null' ||
          s.toLowerCase() == 'undefined') {
        return null;
      }
      return s;
    }

    bool parseFlexibleBool(dynamic raw) {
      if (raw == null) return false;
      if (raw is bool) return raw;
      if (raw is num) return raw != 0;
      final t = raw.toString().trim().toLowerCase();
      return t == '1' || t == 'true' || t == 'yes';
    }

    List<String> parseProfessions(dynamic raw) {
      final result = <String>[];
      void addName(dynamic item) {
        if (item == null) return;
        final text = item is Map
            ? (item['name'] ?? item['title'] ?? '').toString().trim()
            : item.toString().trim();
        if (text.isNotEmpty &&
            text.toLowerCase() != 'null' &&
            !result.any((e) => e.toLowerCase() == text.toLowerCase())) {
          result.add(text);
        }
      }

      if (raw is Iterable) {
        for (final entry in raw) {
          addName(entry);
        }
      } else if (raw is String && raw.trim().isNotEmpty) {
        final s = raw.trim();
        try {
          final decoded = jsonDecode(s);
          if (decoded is Iterable) {
            for (final entry in decoded) {
              addName(entry);
            }
            return result;
          }
        } catch (_) {}
        for (final part in s.split(',')) {
          addName(part);
        }
      }
      return result;
    }

    return CardModel(
      userId: workProfileId,
      cardId: cardId,
      workProfileId: workProfileId,
      accountUserId: accountUserId,
      cardNo: cardNo,
      name: name.isEmpty ? (fallbackName.isNotEmpty ? fallbackName : 'Card $cardNo') : name,
      companyName: companyName,
      phone: json['phone']?.toString() ?? '',
      email: json['email']?.toString(),
      qrCode: json['qr_code']?.toString(),
      isPrimary: json['is_primary'] == true || json['is_primary'] == 1 || json['is_primary'] == '1',
      tabLabel: tabLabel,
      captionName: captionName,
      isTemporary: false,
      companyLogo: () {
        for (final candidate in [json['company_logo'], json['logo'], json['companyLogo']]) {
          if (candidate == null) continue;
          final s = candidate.toString().trim();
          if (s.isNotEmpty && s.toLowerCase() != 'null' && s.toLowerCase() != 'undefined') {
            return s;
          }
        }
        return null;
      }(),
      designation: json['designation']?.toString(),
      backgroundImage: json['background_image']?.toString() ?? json['bg_image']?.toString(),
      backgroundColor: json['bg_color']?.toString() ?? json['background_color']?.toString(),
      textColor: json['text_color']?.toString(),
      bgImageColor: json['bg_image_color']?.toString(),
      opacity: json['opacity']?.toString(),
      profileImageName: json['profile_image']?.toString() ?? json['image']?.toString(),
      isSuspended: parseCardSuspendedFlag(
        json['is_card_suspended'] ??
            json['is_suspended'] ??
            json['suspended'] ??
            (json['status']?.toString().trim().toLowerCase() == 'suspended'
                ? true
                : null),
      ),
      isOrganization: isOrg,
      profileUrl: json['profile_url']?.toString(),
      businessLocation: BusinessLocationData.fromJson(json),
      isSearchEnabled: parseFlexibleBool(
        json['is_search_enabled'] ?? json['isSearchEnabled'],
      ),
      primaryCategoryId: int.tryParse(
        (json['primary_category_id'] ?? json['primaryCategoryId'])?.toString() ?? '',
      ),
      searchCategory: pickNullableText(
        json['category'] ?? json['search_category'] ?? json['category_name'],
      ),
      searchParentCategoryName: pickNullableText(
        json['parent_category_name'] ?? json['parentCategoryName'],
      ),
      professions: parseProfessions(json['professions']),
    );
  }

  CardModel copyWith({
    int? userId,
    int? cardId,
    int? workProfileId,
    int? accountUserId,
    int? cardNo,
    String? name,
    String? companyName,
    String? phone,
    String? email,
    String? qrCode,
    bool? isPrimary,
    String? tabLabel,
    String? captionName,
    bool? isTemporary,
    String? companyLogo,
    String? designation,
    String? backgroundImage,
    String? backgroundColor,
    String? textColor,
    String? bgImageColor,
    String? opacity,
    String? profileImageName,
    bool? isSuspended,
    bool? isOrganization,
    String? profileUrl,
    String? templateId,
    String? templateKey,
    BusinessLocationData? businessLocation,
    bool clearBusinessLocation = false,
    bool? isSearchEnabled,
    int? primaryCategoryId,
    String? searchCategory,
    String? searchParentCategoryName,
    List<String>? professions,
  }) {
    return CardModel(
      userId: userId ?? this.userId,
      cardId: cardId ?? this.cardId,
      workProfileId: workProfileId ?? this.workProfileId,
      accountUserId: accountUserId ?? this.accountUserId,
      cardNo: cardNo ?? this.cardNo,
      name: name ?? this.name,
      companyName: companyName ?? this.companyName,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      qrCode: qrCode ?? this.qrCode,
      isPrimary: isPrimary ?? this.isPrimary,
      tabLabel: tabLabel ?? this.tabLabel,
      captionName: captionName ?? this.captionName,
      isTemporary: isTemporary ?? this.isTemporary,
      companyLogo: companyLogo == '' ? '' : (companyLogo ?? this.companyLogo),
      designation: designation ?? this.designation,
      backgroundImage: (backgroundImage == '' || backgroundImage == 'clear') ? null : (backgroundImage ?? this.backgroundImage),
      backgroundColor: (backgroundColor == '' || backgroundColor == 'clear') ? null : (backgroundColor ?? this.backgroundColor),
      textColor: textColor ?? this.textColor,
      bgImageColor: bgImageColor ?? this.bgImageColor,
      opacity: opacity ?? this.opacity,
      profileImageName: profileImageName == '' ? '' : (profileImageName ?? this.profileImageName),
      isSuspended: isSuspended ?? this.isSuspended,
      isOrganization: isOrganization ?? this.isOrganization,
      profileUrl: profileUrl ?? this.profileUrl,
      templateId: templateId ?? this.templateId,
      templateKey: templateKey ?? this.templateKey,
      businessLocation: clearBusinessLocation
          ? null
          : (businessLocation ?? this.businessLocation),
      isSearchEnabled: isSearchEnabled ?? this.isSearchEnabled,
      primaryCategoryId: primaryCategoryId ?? this.primaryCategoryId,
      searchCategory: searchCategory ?? this.searchCategory,
      searchParentCategoryName:
          searchParentCategoryName ?? this.searchParentCategoryName,
      professions: professions ?? this.professions,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'user_id': userId,
      'card_id': cardId,
      'work_profile_id': workProfileId,
      'account_user_id': accountUserId,
      'card_no': cardNo,
      'name': name,
      'company_name': companyName,
      'phone': phone,
      'email': email,
      'qr_code': qrCode,
      'is_primary': isPrimary,
      'tab_label': tabLabel,
      'caption_name': captionName,
      'is_temporary': isTemporary,
      'company_logo': companyLogo,
      'designation': designation,
      'background_image': backgroundImage,
      'bg_color': backgroundColor,
      'text_color': textColor,
      'bg_image_color': bgImageColor,
      'opacity': opacity,
      'profile_image': profileImageName,
      'is_suspended': isSuspended,
      'is_organization': isOrganization,
      'profile_url': profileUrl,
      'template_id': templateId,
      'template_key': templateKey,
      if (businessLocation != null) 'businessLocation': businessLocation!.toJson(),
      'is_search_enabled': isSearchEnabled,
      if (primaryCategoryId != null) 'primary_category_id': primaryCategoryId,
      if (searchCategory != null) 'category': searchCategory,
      if (searchParentCategoryName != null)
        'parent_category_name': searchParentCategoryName,
      if (professions.isNotEmpty) 'professions': professions,
    };
  }
}

class CardProfileDetails {
  // Main User fields
  String firstName;
  String lastName;
  String email;
  String phone;
  String gender;
  String pincode;
  String cityId;
  String stateId;
  String city;
  String state;
  String district;
  bool officeSelected;
  String address;

  // Work Profile fields
  String companyName;
  String designation;
  String companyAddress;
  String companyPincode;
  String companyCityId;
  String companyStateId;
  String companyCity;
  String companyState;
  String companyDistrict;
  bool companyOfficeSelected;
  List<String> companyEmails;
  List<String> contactNumbers;
  List<String> whatsappNumbers;
  String fbLink;
  String instaLink;
  String linkedin;
  String xLink;
  List<Map<String, String>> website; // website links: name/url
  String aboutCompany;
  List<VideoItem> videos;
  List<String> get youtubeLinks => videos.map((v) => v.url).toList();
  set youtubeLinks(List<String> links) {
    final existingMap = {for (var v in videos) v.url: v};
    videos = links
        .where((l) => l.trim().isNotEmpty)
        .map((l) => existingMap[l] ?? VideoItem.fromUrl(l))
        .toList();
  }
  List<String> existingPhotos;
  String profileImageName;
  String companyLogoName;
  String qrLink;
  bool isSuspended;
  bool hasExplicitSuspension;
  BusinessLocationData? businessLocation;

  CardProfileDetails({
    this.firstName = '',
    this.lastName = '',
    this.email = '',
    this.phone = '',
    this.gender = '',
    this.pincode = '',
    this.cityId = '',
    this.stateId = '',
    this.city = '',
    this.state = '',
    this.district = '',
    this.officeSelected = false,
    this.address = '',
    this.companyName = '',
    this.designation = '',
    this.companyAddress = '',
    this.companyPincode = '',
    this.companyCityId = '',
    this.companyStateId = '',
    this.companyCity = '',
    this.companyState = '',
    this.companyDistrict = '',
    this.companyOfficeSelected = false,
    this.companyEmails = const [],
    this.contactNumbers = const [],
    this.whatsappNumbers = const [],
    this.fbLink = '',
    this.instaLink = '',
    this.linkedin = '',
    this.xLink = '',
    this.website = const [],
    this.aboutCompany = '',
    List<String> youtubeLinks = const [],
    List<VideoItem>? videos,
    this.existingPhotos = const [],
    this.profileImageName = '',
    this.companyLogoName = '',
    this.qrLink = '',
    this.isSuspended = false,
    this.hasExplicitSuspension = false,
    this.businessLocation,
  }) : videos = videos ??
            youtubeLinks
                .where((l) => l.trim().isNotEmpty)
                .map((l) => VideoItem.fromUrl(l))
                .toList();

  factory CardProfileDetails.fromJson(Map<String, dynamic> json) {
    final user = json['user'] as Map<String, dynamic>? ?? {};
    final work = json['work'] as Map<String, dynamic>? ?? {};
    
    // Process list fields
    String extractEntryText(dynamic entry) {
      if (entry == null) return '';
      if (entry is Map) {
        return (entry['url'] ?? entry['link'] ?? entry['embed_url'] ?? '').toString().trim();
      }
      final raw = entry.toString().trim();
      if (raw.toLowerCase() == 'null' || raw == '[object Object]') return '';
      return raw;
    }

    List<String> parseList(dynamic val) {
      if (val is List) {
        return val.map(extractEntryText).where((e) => e.isNotEmpty).toList();
      }
      if (val is String && val.trim().isNotEmpty) {
        try {
          final decoded = jsonDecode(val);
          if (decoded is List) {
            return decoded.map(extractEntryText).where((e) => e.isNotEmpty).toList();
          }
          if (decoded is Map) {
            final extracted = extractEntryText(decoded);
            return extracted.isNotEmpty ? [extracted] : [];
          }
        } catch (_) {}
        final clean = extractEntryText(val);
        return clean.isNotEmpty ? [clean] : [];
      }
      return [];
    }

    List<Map<String, String>> parseWebsites(dynamic val) {
      List<Map<String, String>> result = [];
      if (val is List) {
        for (var item in val) {
          if (item is String) {
            result.add({'name': '', 'url': item});
          } else if (item is Map) {
            result.add({
              'name': item['name']?.toString() ?? '',
              'url': item['url']?.toString() ?? '',
            });
          }
        }
      } else if (val is String && val.trim().isNotEmpty) {
        try {
          final decoded = jsonDecode(val);
          if (decoded is List) {
            for (var item in decoded) {
              if (item is String) {
                result.add({'name': '', 'url': item});
              } else if (item is Map) {
                result.add({
                  'name': item['name']?.toString() ?? '',
                  'url': item['url']?.toString() ?? '',
                });
              }
            }
          }
        } catch (_) {}
      }
      return result;
    }

    final companyEmails = parseList(work['email'] ?? work['company_email']);
    final contactNumbers = parseList(work['phone'] ?? work['company_phone']);
    final whatsappNumbers = parseList(work['whatsapp_number']);

    final resolvedCompanyAddress = work['address1']?.toString() ?? work['company_address']?.toString() ?? work['address']?.toString() ?? '';
    final resolvedCompanyPincode = work['pincode']?.toString() ?? work['company_pincode']?.toString() ?? '';
    final resolvedCompanyCityId = work['city_id']?.toString() ?? work['company_city_id']?.toString() ?? '';
    final resolvedCompanyStateId = work['state_id']?.toString() ?? work['company_state_id']?.toString() ?? '';

    String pickNonEmpty(List<dynamic> candidates) {
      for (final c in candidates) {
        if (c == null) continue;
        final s = c.toString().trim();
        if (s.isNotEmpty && s.toLowerCase() != 'null' && s.toLowerCase() != 'undefined') {
          return s;
        }
      }
      return '';
    }

    final dynamic workSuspendedRaw = work['is_card_suspended'] ??
        work['is_suspended'] ??
        work['suspended'] ??
        (work['status']?.toString().trim().toLowerCase() == 'suspended'
            ? true
            : (work['status']?.toString().trim().toLowerCase() == 'active'
                ? false
                : null));
    final dynamic rootSuspendedRaw =
        json['is_card_suspended'] ?? json['is_suspended'] ?? json['suspended'];
    final dynamic primaryUserSuspendedRaw =
        work.isEmpty ? (user['is_suspended'] ?? user['suspended']) : null;
    final dynamic effectiveSuspendedRaw =
        workSuspendedRaw ?? rootSuspendedRaw ?? primaryUserSuspendedRaw;

    return CardProfileDetails(
      firstName: user['first_name']?.toString() ?? '',
      lastName: user['last_name']?.toString() ?? '',
      email: user['email']?.toString() ?? '',
      phone: user['phone']?.toString() ?? user['mobile']?.toString() ?? '',
      gender: user['gender']?.toString() ?? '',
      pincode: user['pincode'] != null ? user['pincode'].toString() : '',
      cityId: user['city_id'] != null ? user['city_id'].toString() : '',
      stateId: user['state_id'] != null ? user['state_id'].toString() : '',
      city: user['city']?.toString() ?? '',
      state: user['state']?.toString() ?? '',
      district: user['district']?.toString() ?? '',
      officeSelected: user['pincode'] != null && user['city_id'] != null,
      address: user['address']?.toString() ?? '',
      companyName: work['company_name']?.toString() ?? '',
      designation: work['designation']?.toString() ?? '',
      companyAddress: resolvedCompanyAddress,
      companyPincode: resolvedCompanyPincode,
      companyCityId: resolvedCompanyCityId,
      companyStateId: resolvedCompanyStateId,
      companyCity: work['city']?.toString() ?? '',
      companyState: work['state']?.toString() ?? '',
      companyDistrict: work['district']?.toString() ?? '',
      companyOfficeSelected: resolvedCompanyPincode.isNotEmpty && resolvedCompanyCityId.isNotEmpty,
      companyEmails: companyEmails,
      contactNumbers: contactNumbers,
      whatsappNumbers: whatsappNumbers,
      fbLink: work['facebook_link']?.toString() ?? '',
      instaLink: work['instagram_link']?.toString() ?? '',
      linkedin: work['linkedin_link']?.toString() ?? '',
      xLink: work['twitter_link']?.toString() ?? '',
      website: parseWebsites(work['website']),
      aboutCompany: work['description']?.toString() ?? '',
      videos: () {
        if (work['videos'] is List && (work['videos'] as List).isNotEmpty) {
          return (work['videos'] as List).map((e) {
            if (e is Map<String, dynamic>) return VideoItem.fromJson(e);
            if (e is Map) return VideoItem.fromJson(Map<String, dynamic>.from(e));
            return VideoItem.fromUrl(e.toString());
          }).toList();
        }
        final rawLinks = parseList(work['youtube_links']);
        return rawLinks
            .where((l) => l.trim().isNotEmpty)
            .map((l) => VideoItem.fromUrl(l))
            .toList();
      }(),
      existingPhotos: const [], // Loaded later or defaulted
      profileImageName: pickNonEmpty([
        work['profile_image'],
        work['image'],
        user['profile_image'],
        user['image'],
      ]),
      companyLogoName: pickNonEmpty([
        work['logo'],
        work['company_logo'],
        work['companyLogo'],
        json['company_logo'],
        json['logo'],
        user['company_logo'],
        user['logo'],
      ]),
      qrLink: work['qr_code']?.toString() ?? user['qr_code']?.toString() ?? '',
      isSuspended: parseCardSuspendedFlag(effectiveSuspendedRaw),
      hasExplicitSuspension: effectiveSuspendedRaw != null,
      businessLocation: BusinessLocationData.fromJson(work) ??
          BusinessLocationData.fromJson(json) ??
          BusinessLocationData.fromJson(user),
    );
  }

  CardProfileDetails clone() {
    return CardProfileDetails(
      firstName: firstName,
      lastName: lastName,
      email: email,
      phone: phone,
      gender: gender,
      pincode: pincode,
      cityId: cityId,
      stateId: stateId,
      city: city,
      state: state,
      district: district,
      officeSelected: officeSelected,
      address: address,
      companyName: companyName,
      designation: designation,
      companyAddress: companyAddress,
      companyPincode: companyPincode,
      companyCityId: companyCityId,
      companyStateId: companyStateId,
      companyCity: companyCity,
      companyState: companyState,
      companyDistrict: companyDistrict,
      companyOfficeSelected: companyOfficeSelected,
      companyEmails: List.from(companyEmails),
      contactNumbers: List.from(contactNumbers),
      whatsappNumbers: List.from(whatsappNumbers),
      fbLink: fbLink,
      instaLink: instaLink,
      linkedin: linkedin,
      xLink: xLink,
      website: website.map((e) => Map<String, String>.from(e)).toList(),
      aboutCompany: aboutCompany,
      videos: videos.map((e) => e.clone()).toList(),
      existingPhotos: List.from(existingPhotos),
      profileImageName: profileImageName,
      companyLogoName: companyLogoName,
      qrLink: qrLink,
      isSuspended: isSuspended,
      hasExplicitSuspension: hasExplicitSuspension,
      businessLocation: businessLocation,
    );
  }
}
