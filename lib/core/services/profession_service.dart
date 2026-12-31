import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:smartcard_flutter/core/services/api_config.dart';
import 'package:smartcard_flutter/core/services/dio_client.dart';

/// Represents a catalog or card-assigned profession item.
@immutable
class ProfessionItem {
  final int id;
  final String name;
  final String slug;
  final String icon;
  final String category;
  final String? subtitle;
  final String? directoryCategoryName;
  final int sortOrder;
  final int? position;

  const ProfessionItem({
    required this.id,
    required this.name,
    required this.slug,
    this.icon = 'work_outline',
    this.category = 'General',
    this.subtitle,
    this.directoryCategoryName,
    this.sortOrder = 0,
    this.position,
  });

  factory ProfessionItem.fromJson(Map<String, dynamic> json) {
    int parseInt(dynamic val, [int fallback = 0]) {
      if (val is int) return val;
      if (val is double) return val.toInt();
      return int.tryParse(val?.toString() ?? '') ?? fallback;
    }

    String? pickNullable(dynamic val) {
      if (val == null) return null;
      final clean = val.toString().trim();
      if (clean.isEmpty ||
          clean.toLowerCase() == 'null' ||
          clean.toLowerCase() == 'undefined') {
        return null;
      }
      return clean;
    }

    final name = (json['name'] ?? '').toString().trim();
    final slugRaw = pickNullable(json['slug']);
    return ProfessionItem(
      id: parseInt(json['id'] ?? json['profession_id']),
      name: name,
      slug: slugRaw ??
          name
              .toLowerCase()
              .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
              .replaceAll(RegExp(r'^-+|-+$'), ''),
      icon: pickNullable(json['icon']) ?? 'work_outline',
      category: pickNullable(json['category']) ?? 'General',
      subtitle: pickNullable(json['subtitle']),
      directoryCategoryName: pickNullable(
        json['directory_category_name'] ?? json['directoryCategoryName'],
      ),
      sortOrder: parseInt(json['sort_order'] ?? json['sortOrder']),
      position: json['position'] != null
          ? parseInt(json['position'])
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'slug': slug,
        'icon': icon,
        'category': category,
        if (subtitle != null) 'subtitle': subtitle,
        if (directoryCategoryName != null)
          'directory_category_name': directoryCategoryName,
        'sort_order': sortOrder,
        if (position != null) 'position': position,
      };

  ProfessionItem copyWith({
    int? id,
    String? name,
    String? slug,
    String? icon,
    String? category,
    String? subtitle,
    String? directoryCategoryName,
    int? sortOrder,
    int? position,
  }) {
    return ProfessionItem(
      id: id ?? this.id,
      name: name ?? this.name,
      slug: slug ?? this.slug,
      icon: icon ?? this.icon,
      category: category ?? this.category,
      subtitle: subtitle ?? this.subtitle,
      directoryCategoryName:
          directoryCategoryName ?? this.directoryCategoryName,
      sortOrder: sortOrder ?? this.sortOrder,
      position: position ?? this.position,
    );
  }

  /// Compact pill label used in Manage Card quick-add pills (e.g. "+ Doctor").
  String get shortChipLabel {
    final trimmed = name.trim();
    if (trimmed.contains('/')) {
      return trimmed.split('/').first.trim();
    }
    return trimmed;
  }

  /// Maps backend icon identifiers onto crisp Material icons.
  IconData get iconData {
    switch (icon.trim().toLowerCase()) {
      case 'code':
        return Icons.code_rounded;
      case 'web':
        return Icons.web_rounded;
      case 'business_center':
        return Icons.business_center_outlined;
      case 'medical_services':
        return Icons.medical_services_outlined;
      case 'gavel':
        return Icons.gavel_rounded;
      case 'architecture':
        return Icons.architecture_rounded;
      case 'camera_alt':
        return Icons.camera_alt_outlined;
      case 'engineering':
        return Icons.engineering_outlined;
      case 'campaign':
        return Icons.campaign_outlined;
      case 'weekend':
        return Icons.weekend_outlined;
      case 'calculate':
        return Icons.calculate_outlined;
      case 'receipt_long':
        return Icons.receipt_long_outlined;
      case 'trending_up':
        return Icons.trending_up_rounded;
      case 'verified_user':
        return Icons.verified_user_outlined;
      case 'apartment':
        return Icons.apartment_rounded;
      case 'construction':
        return Icons.construction_rounded;
      case 'palette':
        return Icons.palette_outlined;
      case 'ads_click':
        return Icons.ads_click_rounded;
      case 'smartphone':
        return Icons.smartphone_rounded;
      case 'support_agent':
        return Icons.support_agent_rounded;
      case 'analytics':
        return Icons.analytics_outlined;
      case 'medical_information':
        return Icons.medical_information_outlined;
      case 'accessibility_new':
        return Icons.accessibility_new_rounded;
      case 'medication':
        return Icons.medication_outlined;
      case 'visibility':
        return Icons.visibility_outlined;
      case 'event':
        return Icons.event_available_outlined;
      case 'flight':
        return Icons.flight_takeoff_rounded;
      case 'restaurant':
        return Icons.restaurant_menu_rounded;
      case 'school':
        return Icons.school_outlined;
      case 'fitness_center':
        return Icons.fitness_center_rounded;
      case 'content_cut':
        return Icons.content_cut_rounded;
      case 'electrical_services':
        return Icons.electrical_services_rounded;
      case 'plumbing':
        return Icons.plumbing_rounded;
      case 'carpenter':
        return Icons.carpenter_outlined;
      case 'ac_unit':
        return Icons.ac_unit_rounded;
      case 'build':
        return Icons.build_outlined;
      case 'print':
        return Icons.print_outlined;
      case 'storefront':
        return Icons.storefront_outlined;
      case 'pets':
        return Icons.pets_outlined;
      case 'local_shipping':
        return Icons.local_shipping_outlined;
      default:
        return Icons.work_outline_rounded;
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProfessionItem &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name;

  @override
  int get hashCode => Object.hash(id, name);
}

@immutable
class ProfessionCatalogResult {
  final List<ProfessionItem> professions;
  final int minSelection;
  final int maxSelection;

  const ProfessionCatalogResult({
    required this.professions,
    this.minSelection = 2,
    this.maxSelection = 3,
  });
}

/// Offline-safe catalog mirroring seeded PostgreSQL `professions` rows so tests
/// and offline states still render authentic professions cleanly.
const List<ProfessionItem> kDefaultProfessionsCatalog = [
  ProfessionItem(
    id: 1,
    name: 'Software Engineer',
    slug: 'software-engineer',
    icon: 'code',
    category: 'Technology & IT',
    subtitle: 'Full-stack, mobile & cloud software development',
    directoryCategoryName: 'Software Services',
    sortOrder: 1,
  ),
  ProfessionItem(
    id: 2,
    name: 'Web Designer',
    slug: 'web-designer',
    icon: 'web',
    category: 'Design & Creative',
    subtitle: 'UI/UX design, websites & digital experiences',
    directoryCategoryName: 'Designer',
    sortOrder: 2,
  ),
  ProfessionItem(
    id: 3,
    name: 'Business Consultant',
    slug: 'business-consultant',
    icon: 'business_center',
    category: 'Business & Advisory',
    subtitle: 'Strategy, operations & enterprise consulting',
    directoryCategoryName: 'Business Consulting',
    sortOrder: 3,
  ),
  ProfessionItem(
    id: 4,
    name: 'Doctor / Medical Specialist',
    slug: 'doctor-medical-specialist',
    icon: 'medical_services',
    category: 'Healthcare & Medical',
    subtitle: 'Clinical care, diagnostics & specialized medicine',
    directoryCategoryName: 'Doctor',
    sortOrder: 4,
  ),
  ProfessionItem(
    id: 5,
    name: 'Advocate / Legal Advisor',
    slug: 'advocate-legal-advisor',
    icon: 'gavel',
    category: 'Legal & Compliance',
    subtitle: 'Litigation, legal counsel, lawyer & contracts',
    directoryCategoryName: 'Lawyer',
    sortOrder: 5,
  ),
  ProfessionItem(
    id: 6,
    name: 'Architect',
    slug: 'architect',
    icon: 'architecture',
    category: 'Architecture & Design',
    subtitle: 'Building architecture, spatial planning & 3D design',
    directoryCategoryName: 'Architect',
    sortOrder: 6,
  ),
  ProfessionItem(
    id: 7,
    name: 'Photographer',
    slug: 'photographer',
    icon: 'camera_alt',
    category: 'Media & Creative',
    subtitle: 'Commercial, portrait, product & event photography',
    directoryCategoryName: 'Photography',
    sortOrder: 7,
  ),
  ProfessionItem(
    id: 8,
    name: 'Civil Engineer',
    slug: 'civil-engineer',
    icon: 'engineering',
    category: 'Engineering & Construction',
    subtitle: 'Structural engineering, construction & site supervision',
    directoryCategoryName: 'Civil Engineer',
    sortOrder: 8,
  ),
  ProfessionItem(
    id: 9,
    name: 'Marketing Manager',
    slug: 'marketing-manager',
    icon: 'campaign',
    category: 'Marketing & Growth',
    subtitle: 'Brand strategy, digital marketing & campaigns',
    directoryCategoryName: 'Digital Marketing',
    sortOrder: 9,
  ),
  ProfessionItem(
    id: 10,
    name: 'Interior Designer',
    slug: 'interior-designer',
    icon: 'weekend',
    category: 'Architecture & Design',
    subtitle: 'Residential & commercial interior planning',
    directoryCategoryName: 'Interior Designer',
    sortOrder: 10,
  ),
  ProfessionItem(
    id: 11,
    name: 'Chartered Accountant',
    slug: 'chartered-accountant',
    icon: 'calculate',
    category: 'Finance & Tax',
    subtitle: 'Auditing, GST filing, accounting & tax advisory',
    directoryCategoryName: 'Chartered Accountant',
    sortOrder: 11,
  ),
  ProfessionItem(
    id: 12,
    name: 'Tax Consultant',
    slug: 'tax-consultant',
    icon: 'receipt_long',
    category: 'Finance & Tax',
    subtitle: 'Income tax, corporate tax & regulatory compliance',
    directoryCategoryName: 'Tax Consultant',
    sortOrder: 12,
  ),
  ProfessionItem(
    id: 13,
    name: 'Financial Advisor',
    slug: 'financial-advisor',
    icon: 'trending_up',
    category: 'Finance & Tax',
    subtitle: 'Wealth management, investments & portfolio advisory',
    directoryCategoryName: 'Financial Advisor',
    sortOrder: 13,
  ),
  ProfessionItem(
    id: 14,
    name: 'Insurance Advisor',
    slug: 'insurance-advisor',
    icon: 'verified_user',
    category: 'Finance & Tax',
    subtitle: 'Life, health & commercial insurance advisory',
    directoryCategoryName: 'Insurance Agent',
    sortOrder: 14,
  ),
  ProfessionItem(
    id: 15,
    name: 'Real Estate Consultant',
    slug: 'real-estate-consultant',
    icon: 'apartment',
    category: 'Property & Real Estate',
    subtitle: 'Property sales, leasing & commercial brokerage',
    directoryCategoryName: 'Real Estate',
    sortOrder: 15,
  ),
  ProfessionItem(
    id: 16,
    name: 'Builder & Contractor',
    slug: 'builder-contractor',
    icon: 'construction',
    category: 'Engineering & Construction',
    subtitle: 'Turnkey building construction & contracting',
    directoryCategoryName: 'Builder',
    sortOrder: 16,
  ),
  ProfessionItem(
    id: 17,
    name: 'Graphic Designer',
    slug: 'graphic-designer',
    icon: 'palette',
    category: 'Design & Creative',
    subtitle: 'Brand identity, print graphics & visual communication',
    directoryCategoryName: 'Designer',
    sortOrder: 17,
  ),
  ProfessionItem(
    id: 18,
    name: 'Digital Marketer',
    slug: 'digital-marketer',
    icon: 'ads_click',
    category: 'Marketing & Growth',
    subtitle: 'SEO, performance ads & social media marketing',
    directoryCategoryName: 'Digital Marketing',
    sortOrder: 18,
  ),
  ProfessionItem(
    id: 19,
    name: 'Mobile App Developer',
    slug: 'mobile-app-developer',
    icon: 'smartphone',
    category: 'Technology & IT',
    subtitle: 'Android, iOS & Flutter cross-platform apps',
    directoryCategoryName: 'Software Services',
    sortOrder: 19,
  ),
  ProfessionItem(
    id: 20,
    name: 'IT Support Specialist',
    slug: 'it-support-specialist',
    icon: 'support_agent',
    category: 'Technology & IT',
    subtitle: 'Networking, hardware setup & cloud IT support',
    directoryCategoryName: 'IT Support',
    sortOrder: 20,
  ),
  ProfessionItem(
    id: 21,
    name: 'Data Analyst',
    slug: 'data-analyst',
    icon: 'analytics',
    category: 'Technology & IT',
    subtitle: 'Business intelligence, dashboards & data analytics',
    directoryCategoryName: 'Software Services',
    sortOrder: 21,
  ),
  ProfessionItem(
    id: 22,
    name: 'Dentist',
    slug: 'dentist',
    icon: 'medical_information',
    category: 'Healthcare & Medical',
    subtitle: 'Dental care, orthodontics & cosmetic dentistry',
    directoryCategoryName: 'Dental Clinic',
    sortOrder: 22,
  ),
  ProfessionItem(
    id: 23,
    name: 'Physiotherapist',
    slug: 'physiotherapist',
    icon: 'accessibility_new',
    category: 'Healthcare & Medical',
    subtitle: 'Rehabilitation, pain relief & sports therapy',
    directoryCategoryName: 'Physiotherapy',
    sortOrder: 23,
  ),
  ProfessionItem(
    id: 24,
    name: 'Pharmacist',
    slug: 'pharmacist',
    icon: 'medication',
    category: 'Healthcare & Medical',
    subtitle: 'Retail pharmacy & clinical pharmaceutical care',
    directoryCategoryName: 'Pharmacy',
    sortOrder: 24,
  ),
  ProfessionItem(
    id: 25,
    name: 'Optician',
    slug: 'optician',
    icon: 'visibility',
    category: 'Healthcare & Medical',
    subtitle: 'Eyewear, vision testing & optical care',
    directoryCategoryName: 'Optician',
    sortOrder: 25,
  ),
  ProfessionItem(
    id: 26,
    name: 'Event Manager',
    slug: 'event-manager',
    icon: 'event',
    category: 'Events & Hospitality',
    subtitle: 'Corporate events, weddings & live productions',
    directoryCategoryName: 'Event Management',
    sortOrder: 26,
  ),
  ProfessionItem(
    id: 27,
    name: 'Travel Consultant',
    slug: 'travel-consultant',
    icon: 'flight',
    category: 'Events & Hospitality',
    subtitle: 'Tour packages, ticketing & corporate travel',
    directoryCategoryName: 'Travel Agency',
    sortOrder: 27,
  ),
  ProfessionItem(
    id: 28,
    name: 'Caterer & Chef',
    slug: 'caterer-chef',
    icon: 'restaurant',
    category: 'Events & Hospitality',
    subtitle: 'Bespoke catering, culinary & hospitality services',
    directoryCategoryName: 'Catering',
    sortOrder: 28,
  ),
  ProfessionItem(
    id: 29,
    name: 'Educator / Trainer',
    slug: 'educator-trainer',
    icon: 'school',
    category: 'Education & Coaching',
    subtitle: 'Academic coaching, corporate training & tutoring',
    directoryCategoryName: 'School & Training',
    sortOrder: 29,
  ),
  ProfessionItem(
    id: 30,
    name: 'Fitness Coach',
    slug: 'fitness-coach',
    icon: 'fitness_center',
    category: 'Health & Wellness',
    subtitle: 'Personal training, nutrition & wellness coaching',
    directoryCategoryName: 'Gym & Fitness',
    sortOrder: 30,
  ),
  ProfessionItem(
    id: 31,
    name: 'Salon & Beauty Stylist',
    slug: 'salon-beauty-stylist',
    icon: 'content_cut',
    category: 'Lifestyle & Retail',
    subtitle: 'Hair styling, grooming & beauty services',
    directoryCategoryName: 'Salon',
    sortOrder: 31,
  ),
  ProfessionItem(
    id: 32,
    name: 'Electrician',
    slug: 'electrician',
    icon: 'electrical_services',
    category: 'Home & Skilled Trades',
    subtitle: 'Residential, industrial wiring & electrical repair',
    directoryCategoryName: 'Electrician',
    sortOrder: 32,
  ),
  ProfessionItem(
    id: 33,
    name: 'Plumber',
    slug: 'plumber',
    icon: 'plumbing',
    category: 'Home & Skilled Trades',
    subtitle: 'Plumbing installation, piping & leak repair',
    directoryCategoryName: 'Plumber',
    sortOrder: 33,
  ),
  ProfessionItem(
    id: 34,
    name: 'Carpenter',
    slug: 'carpenter',
    icon: 'carpenter',
    category: 'Home & Skilled Trades',
    subtitle: 'Custom woodwork, furniture & modular fittings',
    directoryCategoryName: 'Carpenter',
    sortOrder: 34,
  ),
  ProfessionItem(
    id: 35,
    name: 'HVAC / AC Technician',
    slug: 'hvac-ac-technician',
    icon: 'ac_unit',
    category: 'Home & Skilled Trades',
    subtitle: 'Air conditioning installation & refrigeration service',
    directoryCategoryName: 'AC Repair',
    sortOrder: 35,
  ),
  ProfessionItem(
    id: 36,
    name: 'Auto Mechanic',
    slug: 'auto-mechanic',
    icon: 'build',
    category: 'Automotive & Logistics',
    subtitle: 'Vehicle diagnostics, maintenance & mechanical care',
    directoryCategoryName: 'Mechanic',
    sortOrder: 36,
  ),
  ProfessionItem(
    id: 37,
    name: 'Printing & Signage Specialist',
    slug: 'printing-signage-specialist',
    icon: 'print',
    category: 'Media & Creative',
    subtitle: 'Commercial printing, LED signage & packaging',
    directoryCategoryName: 'Printing & Signage',
    sortOrder: 37,
  ),
  ProfessionItem(
    id: 38,
    name: 'Entrepreneur / Business Owner',
    slug: 'entrepreneur-business-owner',
    icon: 'storefront',
    category: 'Business & Advisory',
    subtitle: 'Company founder, managing director & trade owner',
    directoryCategoryName: 'Business Consulting',
    sortOrder: 38,
  ),
  ProfessionItem(
    id: 39,
    name: 'Veterinarian & Pet Care',
    slug: 'veterinarian-pet-care',
    icon: 'pets',
    category: 'Healthcare & Medical',
    subtitle: 'Pet clinic, veterinary medicine & animal care',
    directoryCategoryName: 'Pet Care & Vet',
    sortOrder: 39,
  ),
  ProfessionItem(
    id: 40,
    name: 'Logistics & Courier Specialist',
    slug: 'logistics-courier-specialist',
    icon: 'local_shipping',
    category: 'Automotive & Logistics',
    subtitle: 'Express delivery, freight & supply chain services',
    directoryCategoryName: 'Courier Service',
    sortOrder: 40,
  ),
];

class ProfessionService {
  ProfessionService({Dio? dio}) : _dioOverride = dio;
  static ProfessionService instance = ProfessionService();

  final Dio? _dioOverride;
  Dio get _dio => _dioOverride ?? DioClient().dio;

  List<ProfessionItem>? _cachedCatalog;

  void clearCache() {
    _cachedCatalog = null;
  }

  Future<ProfessionCatalogResult> fetchProfessions({
    String? query,
    String? category,
    bool forceRefresh = false,
  }) async {
    final cleanQ = (query ?? '').trim();
    final cleanCat = (category ?? '').trim();
    if (!forceRefresh &&
        cleanQ.isEmpty &&
        cleanCat.isEmpty &&
        _cachedCatalog != null &&
        _cachedCatalog!.isNotEmpty) {
      return ProfessionCatalogResult(professions: _cachedCatalog!);
    }

    final qp = <String, dynamic>{
      if (cleanQ.isNotEmpty) 'q': cleanQ,
      if (cleanCat.isNotEmpty) 'category': cleanCat,
    };

    try {
      final response = await _dio.get(
        ApiConfig.professions,
        queryParameters: qp.isEmpty ? null : qp,
        options: Options(headers: {'x-background-sync': 'true'}),
      );
      final raw = response.data;
      final data = raw is Map<String, dynamic>
          ? raw
          : (raw is Map ? Map<String, dynamic>.from(raw) : const <String, dynamic>{});
      final list = (data['professions'] as List?) ??
          (data['items'] as List?) ??
          const [];

      final parsed = list
          .whereType<Map>()
          .map((e) => ProfessionItem.fromJson(Map<String, dynamic>.from(e)))
          .where((p) => p.id > 0 && p.name.isNotEmpty)
          .toList();

      if (cleanQ.isEmpty && cleanCat.isEmpty && parsed.isNotEmpty) {
        _cachedCatalog = parsed;
      }

      return ProfessionCatalogResult(
        professions: parsed,
        minSelection: int.tryParse(data['min_selection']?.toString() ?? '') ?? 2,
        maxSelection: int.tryParse(data['max_selection']?.toString() ?? '') ?? 3,
      );
    } on DioException catch (e) {
      throw Exception(
        DioClient.getErrorMessage(e, 'Unable to load professions catalog.'),
      );
    }
  }

  Future<List<ProfessionItem>> fetchCardProfessions({
    required String userId,
    required int cardId,
  }) async {
    final cleanUid = userId.trim();
    if (cleanUid.isEmpty || cardId <= 0) return const [];

    try {
      final response = await _dio.get(
        ApiConfig.cardProfessions(cleanUid, cardId),
        options: Options(headers: {'x-background-sync': 'true'}),
      );
      final raw = response.data;
      final data = raw is Map<String, dynamic>
          ? raw
          : (raw is Map ? Map<String, dynamic>.from(raw) : const <String, dynamic>{});
      final list = (data['professions'] as List?) ?? const [];
      return list
          .whereType<Map>()
          .map((e) => ProfessionItem.fromJson(Map<String, dynamic>.from(e)))
          .where((p) => p.id > 0 && p.name.isNotEmpty)
          .toList();
    } on DioException catch (e) {
      throw Exception(
        DioClient.getErrorMessage(e, 'Unable to fetch saved professions.'),
      );
    }
  }

  Future<List<ProfessionItem>> saveCardProfessions({
    required String userId,
    required int cardId,
    required List<int> professionIds,
  }) async {
    final cleanUid = userId.trim();
    if (cleanUid.isEmpty || cardId <= 0) {
      throw Exception('Valid user and card ID are required.');
    }

    final body = {'profession_ids': professionIds};

    try {
      Response response;
      try {
        response = await _dio.put(
          ApiConfig.cardProfessions(cleanUid, cardId),
          data: body,
        );
      } on DioException catch (e) {
        if (e.response?.statusCode == 405) {
          response = await _dio.post(
            ApiConfig.cardProfessions(cleanUid, cardId),
            data: body,
          );
        } else {
          rethrow;
        }
      }

      final raw = response.data;
      final data = raw is Map<String, dynamic>
          ? raw
          : (raw is Map ? Map<String, dynamic>.from(raw) : const <String, dynamic>{});
      final list = (data['professions'] as List?) ?? const [];
      return list
          .whereType<Map>()
          .map((e) => ProfessionItem.fromJson(Map<String, dynamic>.from(e)))
          .where((p) => p.id > 0 && p.name.isNotEmpty)
          .toList();
    } on DioException catch (e) {
      throw Exception(
        DioClient.getErrorMessage(e, 'Unable to save professions.'),
      );
    }
  }
}
