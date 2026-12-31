import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:smartcard_flutter/core/database/sqlite_database.dart';
import 'package:smartcard_flutter/core/database/hive_scan_database.dart';
import 'package:smartcard_flutter/features/contacts_screen/data/models/scanned_contact_model.dart';
import 'package:smartcard_flutter/features/contacts_screen/data/models/app_contact.dart';
import 'package:smartcard_flutter/features/contacts_screen/data/models/card_duplicate_check.dart';
import 'package:smartcard_flutter/core/services/contact_import_service.dart';
import 'package:smartcard_flutter/core/services/contact_saver_service.dart';
import 'package:smartcard_flutter/core/services/backend_sync_service.dart';
import 'package:smartcard_flutter/core/services/export_service.dart';
import 'package:smartcard_flutter/core/services/firebase_contact_sync_service.dart';
import 'package:smartcard_flutter/core/services/location_helper.dart';
import 'package:smartcard_flutter/core/utils/upload_url_resolver.dart';
import 'package:smartcard_flutter/core/utils/phone_normalizer.dart';
import 'package:smartcard_flutter/core/utils/company_normalizer.dart';
import 'package:smartcard_flutter/features/contacts_screen/data/repositories/contact_repository.dart';


@immutable
class ContactState {
  final List<ScannedContactModel> allContacts;
  final List<ScannedContactModel> filteredContacts;
  final List<ScannedContactModel> smartCardContacts;
  final List<ScannedContactModel> scannedContacts;
  final int dataVersion;
  final bool isLoading;
  final bool isRefreshing;
  final bool isMatchingPhones;
  final String searchQuery;
  final String activeFilter;
  final int cachedMatchedCount;
  final int cachedScannedCount;
  final int cachedPhoneCount;
  final bool hasLoadedContacts;

  const ContactState({
    this.allContacts = const [],
    this.filteredContacts = const [],
    this.smartCardContacts = const [],
    this.scannedContacts = const [],
    this.dataVersion = 0,
    this.isLoading = false,
    this.isRefreshing = false,
    this.isMatchingPhones = false,
    this.searchQuery = '',
    this.activeFilter = 'All',
    this.cachedMatchedCount = 0,
    this.cachedScannedCount = 0,
    this.cachedPhoneCount = 0,
    this.hasLoadedContacts = false,
  });

  List<ScannedContactModel> get contacts => filteredContacts;
  int get scannedContactsCount => hasLoadedContacts
      ? scannedContacts.length
      : (scannedContacts.isNotEmpty ? scannedContacts.length : cachedScannedCount);
}

class ContactViewModel extends Notifier<ContactState> {
  bool _attached = false;
  bool _initialized = false;

  ContactViewModel() {
    _ensureInitialized();
  }

  void _ensureInitialized() {
    if (_initialized) return;
    _initialized = true;
    _initViewModel();
  }

  @override
  ContactState build() {
    _attached = true;
    ref.onDispose(() => _attached = false);
    _ensureInitialized();
    return _buildState();
  }

  ContactState _buildState() {
    return ContactState(
      allContacts: _allContacts,
      filteredContacts: _filteredContacts,
      smartCardContacts: _smartCardContacts,
      scannedContacts: _scannedContacts,
      dataVersion: _dataVersion,
      isLoading: _isLoading,
      isRefreshing: _isRefreshing,
      isMatchingPhones: _isMatchingPhones,
      searchQuery: _searchQuery,
      activeFilter: _activeFilter,
      cachedMatchedCount: _cachedMatchedCount,
      cachedScannedCount: _cachedScannedCount,
      cachedPhoneCount: _cachedPhoneCount,
      hasLoadedContacts: _hasLoadedContacts,
    );
  }

  void _notify() {
    if (!_attached) return;
    state = _buildState();
  }
  final ContactRepository _repository = ContactRepository();

  List<ScannedContactModel> _allContacts = [];
  List<ScannedContactModel> _filteredContacts = [];

  // Dedicated precomputed lists for O(1) tab access without UI thread lag
  List<ScannedContactModel> _smartCardContacts = [];
  List<ScannedContactModel> _scannedContacts = [];
  int _dataVersion = 0;
  int _sqliteLoadSequence = 0;

  bool _isLoading = false;
  bool _isRefreshing = false;
  bool _isMatchingPhones = false;
  bool _hasLoadedContacts = false;
  bool _didAttemptFirebaseRestore = false;
  Future<void>? _inFlightBackendLoad;
  String? _ownUserId;
  Set<String> _ownNormalizedPhones = {};
  DateTime? _lastMatchTimestamp;
  String _searchQuery = '';
  String _activeFilter = 'All'; // Default to 'All' so all synced & phone contacts show initially

  // Tracks contact IDs currently being deleted — blocks reconcile from re-adding them
  final Set<String> _deletingIds = {};

  // Pagination
  int _currentPage = 1;
  static const int _pageSize = 50;

  // Global static memory cache for instant 0ms restoration across app restarts & viewmodel instantiation
  static List<ScannedContactModel>? _globalMemoryContacts;
  static int _globalCachedSmartCardCount = 0;
  static int _globalCachedScannedCount = 0;
  static int _globalCachedPhoneCount = 0;

  void _initViewModel({bool autoLoad = true}) {
    // 1. Instantly restore persisted scan records and smart cards from Hive storage
    try {
      final hiveScans = HiveScanDatabase.getAllScannedRecords();
      final hiveSmart = HiveScanDatabase.getAllSmartCardRecords();
      if (hiveScans.isNotEmpty || hiveSmart.isNotEmpty) {
        _allContacts = _deduplicateScannedContacts([...hiveScans, ...hiveSmart]);
        _recomputeCounts();
        _applyFilters();
      }
    } catch (e) {
      debugPrint('⚠️ ContactViewModel Hive initial load warning: $e');
    }

    if (_globalMemoryContacts != null && _globalMemoryContacts!.isNotEmpty) {
      _allContacts = _deduplicateScannedContacts([..._allContacts, ..._globalMemoryContacts!]);
      _recomputeCounts();
      _applyFilters();
    } else {
      _cachedMatchedCount = _globalCachedSmartCardCount;
      _cachedScannedCount = _globalCachedScannedCount;
      _cachedPhoneCount = _globalCachedPhoneCount;
    }
    _loadCachedCountsFromStorage();
    if (autoLoad) {
      _initAndLoad();
    }
  }

  /// Resets in-memory static caches (useful for testing or full app state resets).
  static void resetGlobalMemoryCacheForTesting() {
    _globalMemoryContacts = null;
    _globalCachedSmartCardCount = 0;
    _globalCachedScannedCount = 0;
    _globalCachedPhoneCount = 0;
  }

  Future<void> _loadCachedCountsFromStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final smartCount = prefs.getInt('cached_smart_card_count_v1') ?? 0;
      final scanCount = prefs.getInt('cached_scanned_count_v1') ?? 0;
      final phoneCount = prefs.getInt('cached_phone_count_v1') ?? 0;
      bool changed = false;
      if (smartCount > 0 && _cachedMatchedCount == 0) {
        _cachedMatchedCount = smartCount;
        _globalCachedSmartCardCount = smartCount;
        changed = true;
      }
      if (scanCount > 0 && _cachedScannedCount == 0) {
        _cachedScannedCount = scanCount;
        _globalCachedScannedCount = scanCount;
        changed = true;
      }
      if (phoneCount > 0 && _cachedPhoneCount == 0) {
        _cachedPhoneCount = phoneCount;
        _globalCachedPhoneCount = phoneCount;
        changed = true;
      }
      if (changed) {
        _notify();
      }
    } catch (_) {}
  }

  Future<void> _initAndLoad() async {
    try {
      await _refreshCurrentUserIdentity();
      final uid = _ownUserId;
      if (uid != null && uid.isNotEmpty) {
        final switched = await SqliteDatabase.ensureActiveUserScope(uid);
        if (switched) {
          _allContacts = [];
          _smartCardContacts = [];
          _scannedContacts = [];
          _filteredContacts = [];
          _hasLoadedContacts = false;
          _didAttemptFirebaseRestore = false;
          _cachedMatchedCount = 0;
          _cachedScannedCount = 0;
          _cachedPhoneCount = 0;
          _globalMemoryContacts = null;
          _globalCachedSmartCardCount = 0;
          _globalCachedScannedCount = 0;
          _globalCachedPhoneCount = 0;
          _notify();
        }
      }
    } catch (_) {}

    await Future.wait([
      _loadLifetimeScanCount(),
      _loadSqliteContacts(),
    ]);
    await loadContactsFromBackend();
  }

  Future<void> _refreshCurrentUserIdentity() async {
    String? uid;
    try {
      const storage = FlutterSecureStorage();
      uid = await storage.read(key: 'user_id');
    } catch (_) {}

    final ownPhones = <String>{};
    try {
      final prefs = await SharedPreferences.getInstance();
      if (uid == null || uid.trim().isEmpty) {
        uid = prefs.getString('user_id') ?? prefs.getString('auth_user_id');
      }

      final rawProfile = prefs.getString('cached_user_profile');
      if (rawProfile != null && rawProfile.isNotEmpty) {
        try {
          final decoded = jsonDecode(rawProfile);
          if (decoded is Map) {
            final profId = decoded['id']?.toString().trim() ??
                decoded['user_id']?.toString().trim() ??
                '';
            if ((uid == null || uid.trim().isEmpty) && profId.isNotEmpty) {
              uid = profId;
            }
            for (final key in const [
              'phone',
              'mobile',
              'alternative_phone',
              'alternativePhone',
              'whatsapp',
              'whatsApp',
            ]) {
              final rawPhone = decoded[key]?.toString().trim() ?? '';
              final p10 = PhoneNormalizer.last10(rawPhone);
              if (p10.length >= 7) ownPhones.add(p10);
            }
          }
        } catch (_) {}
      }
    } catch (_) {}

    _ownUserId = uid?.trim();
    _ownNormalizedPhones = ownPhones;
  }

  List<ScannedContactModel> get contacts => _filteredContacts;
  List<ScannedContactModel> get allContacts => _allContacts;
  List<ScannedContactModel> get smartCardContacts => _smartCardContacts;
  List<ScannedContactModel> get scannedContacts => _scannedContacts;
  int get dataVersion => _dataVersion;
  bool get isLoading => _isLoading;
  bool get isRefreshing => _isRefreshing;
  bool get isMatchingPhones => _isMatchingPhones;
  String get searchQuery => _searchQuery;
  String get activeFilter => _activeFilter;

  int _lifetimeScanCount = 0;
  int _cachedMatchedCount = 0;
  int _cachedPhoneCount = 0;
  int _cachedScannedCount = 0;

  static const Set<String> _genuineScanSources = {
    'scan',
    'scanned',
    'card_scan',
    'business_card',
    'ocr',
    'qr',
    'nfc',
  };

  static bool isScannedContactRecord(ScannedContactModel c) {
    if (c.id.startsWith('phone_') ||
        c.id.startsWith('matched_') ||
        c.id.startsWith('smart_')) {
      return false;
    }
    final src = (c.source ?? '').trim().toLowerCase();
    if (src == 'phone' || src == 'smart_card') {
      return false;
    }
    if (_genuineScanSources.contains(src) || c.id.startsWith('scan_')) {
      return true;
    }
    return c.imagePath != null && c.imagePath!.trim().isNotEmpty;
  }

  static Iterable<String> _allContactPhones(ScannedContactModel c) sync* {
    if (c.phone.trim().isNotEmpty) yield c.phone;
    if (c.alternativePhone != null && c.alternativePhone!.trim().isNotEmpty) {
      yield c.alternativePhone!;
    }
    for (final ap in c.additionalPhones) {
      if (ap.trim().isNotEmpty) yield ap;
    }
  }

  bool _isOwnUserMatch(String? userId, String? matchedPhone, String? matchedTenDigit) {
    final uid = (userId ?? '').trim();
    if (_ownUserId != null && _ownUserId!.isNotEmpty && uid == _ownUserId) {
      return true;
    }
    final ten = PhoneNormalizer.last10(matchedTenDigit ?? '');
    if (ten.length >= 7 && _ownNormalizedPhones.contains(ten)) return true;
    final p10 = PhoneNormalizer.last10(matchedPhone ?? '');
    if (p10.length >= 7 && _ownNormalizedPhones.contains(p10)) return true;
    return false;
  }

  bool _isOwnMatchedEntry(ScannedContactModel c) {
    if (!c.id.startsWith('matched_')) return false;
    final uid = (c.matchedUserId ?? '').trim();
    if (_ownUserId != null && _ownUserId!.isNotEmpty &&
        (uid == _ownUserId || c.id == 'matched_${_ownUserId!}')) {
      return true;
    }
    return _allContactPhones(c).any((p) {
      final p10 = PhoneNormalizer.last10(p);
      return p10.length >= 7 && _ownNormalizedPhones.contains(p10);
    });
  }

  void _persistHiveSnapshots() {
    HiveScanDatabase.saveAllScannedRecords(_scannedContacts);
    HiveScanDatabase.saveAllSmartCardRecords(_smartCardContacts);
  }

  void _recomputeCounts() {
    int matched = 0;
    int phone = 0;
    int scanned = 0;
    final List<ScannedContactModel> smartList = [];
    final List<ScannedContactModel> scanList = [];

    final Set<String> seenSmartUserIds = {};
    final Set<String> seenSmartPhones = {};
    final Set<String> seenSmartIds = {};
    final Set<String> seenScanKeys = {};

    for (final c in _allContacts) {
      if (_isOwnMatchedEntry(c)) continue;

      final bool isLocalPhone = c.id.startsWith('phone_');
      if (isLocalPhone || c.source == 'phone') {
        phone++;
      }

      if (c.isSmartCardUser) {
        final uid = (c.matchedUserId ?? '').trim();
        final bool hasUid = uid.isNotEmpty && uid.toLowerCase() != 'null';
        final phones10 = _allContactPhones(c)
            .map(PhoneNormalizer.last10)
            .where((p) => p.length >= 7)
            .toList();

        final bool alreadySeen =
            (hasUid && seenSmartUserIds.contains(uid)) ||
            phones10.any(seenSmartPhones.contains) ||
            (!hasUid && phones10.isEmpty && seenSmartIds.contains(c.id));

        if (!alreadySeen) {
          if (hasUid) seenSmartUserIds.add(uid);
          seenSmartPhones.addAll(phones10);
          seenSmartIds.add(c.id);
          matched++;
          smartList.add(c);
        }
        // Keep SmartCard users exclusively in the Smart Card tab (prevents SmartCard <-> Scans duplication)
        continue;
      }

      // Include only genuine scanned visiting/business/OCR cards (excludes legacy 'phone' rows)
      if (isScannedContactRecord(c)) {
        final p10 = PhoneNormalizer.last10(c.phone);
        final compKey = c.company.trim().toLowerCase();
        final scanKey = p10.length >= 7 ? '$p10|$compKey' : 'id:${c.id}';
        if (seenScanKeys.add(scanKey)) {
          scanned++;
          scanList.add(c);
        }
      }
    }

    _smartCardContacts = smartList;
    _scannedContacts = scanList;
    _dataVersion++;

    if (_hasLoadedContacts || matched > 0) {
      _cachedMatchedCount = matched;
    }
    if (_hasLoadedContacts || scanned > 0) {
      _cachedScannedCount = scanned;
    }

    _cachedPhoneCount = phone;

    _globalMemoryContacts = List.from(_allContacts);
    _globalCachedSmartCardCount = _cachedMatchedCount;
    _globalCachedScannedCount = _cachedScannedCount;
    _globalCachedPhoneCount = _cachedPhoneCount;

    if (_cachedScannedCount > _lifetimeScanCount) {
      _lifetimeScanCount = _cachedScannedCount;
    }
    _saveCachedCountsToStorage();
  }

  Future<void> _saveCachedCountsToStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_hasLoadedContacts || _cachedMatchedCount > 0) {
        await prefs.setInt('cached_smart_card_count_v1', _cachedMatchedCount);
      }
      if (_hasLoadedContacts || _cachedScannedCount > 0) {
        await prefs.setInt('cached_scanned_count_v1', _cachedScannedCount);
      }
      if (_hasLoadedContacts || _cachedPhoneCount > 0) {
        await prefs.setInt('cached_phone_count_v1', _cachedPhoneCount);
      }
    } catch (_) {}
  }

  int get totalContactsCount => _allContacts.length;
  int get phoneContactsCount => _cachedPhoneCount;
  int get matchedContactsCount => _cachedMatchedCount;
  int get smartCardContactsCount {
    if (_hasLoadedContacts) return _smartCardContacts.length;
    if (_smartCardContacts.isNotEmpty) return _smartCardContacts.length;
    if (_cachedMatchedCount > 0) return _cachedMatchedCount;
    return _globalCachedSmartCardCount;
  }

  int get scannedContactsCount {
    if (_hasLoadedContacts) return _scannedContacts.length;
    if (_scannedContacts.isNotEmpty) return _scannedContacts.length;
    if (_cachedScannedCount > 0) return _cachedScannedCount;
    return _globalCachedScannedCount;
  }
  int get lifetimeScanCount => scannedContactsCount > _lifetimeScanCount ? scannedContactsCount : _lifetimeScanCount;

  /// Records a scan event instantly and persists across app restarts + server DB
  Future<void> recordScan() async {
    _lifetimeScanCount++;
    if (_cachedScannedCount > _lifetimeScanCount) {
      _lifetimeScanCount = _cachedScannedCount;
    }
    await _saveLifetimeScanCount(_lifetimeScanCount);
    _notify();
    BackendSyncService().syncScanCountToServer(_lifetimeScanCount).catchError((_) => false);
  }

  Future<void> _loadLifetimeScanCount() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      const storage = FlutterSecureStorage();

      final count1 = prefs.getInt('stats_lifetime_scan_count') ?? 0;
      final count2 = prefs.getInt('stats_scanned_cards') ?? 0;
      int maxLoaded = count1 > count2 ? count1 : count2;

      if (maxLoaded <= 0) {
        final secVal = await storage.read(key: 'stats_lifetime_scan_count') ??
            await storage.read(key: 'stats_scanned_cards');
        if (secVal != null) {
          maxLoaded = int.tryParse(secVal) ?? 0;
        }
      }

      _lifetimeScanCount = maxLoaded;
      _notify();

      // Merge with server-side persistent lifetime scan count (MAX of local and server)
      BackendSyncService().fetchLifetimeScanCount().then((serverCount) async {
        if (serverCount > _lifetimeScanCount) {
          await _saveLifetimeScanCount(serverCount);
          _notify();
        }
      }).catchError((_) {});
    } catch (_) {}
  }

  Future<void> _saveLifetimeScanCount(int count) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      const storage = FlutterSecureStorage();

      if (count >= _lifetimeScanCount) {
        _lifetimeScanCount = count;
      }

      await prefs.setInt('stats_lifetime_scan_count', _lifetimeScanCount);
      await prefs.setInt('stats_scanned_cards', _lifetimeScanCount);

      await storage.write(key: 'stats_lifetime_scan_count', value: _lifetimeScanCount.toString());
      await storage.write(key: 'stats_scanned_cards', value: _lifetimeScanCount.toString());
    } catch (_) {}
  }

  void setActiveFilter(String filter) {
    if (_activeFilter != filter) {
      _activeFilter = filter;
      _currentPage = 1;
      _applyFilters();
    }
  }

  // ---------------------------------------------
  // HELPERS
  // ---------------------------------------------

  String _phone(String v) => v.replaceAll(RegExp(r'\D'), '');

  bool _phoneMatch(String a, String b) {
    if (PhoneNormalizer.isSame(a, b)) return true;
    final pa = _phone(a);
    final pb = _phone(b);
    return pa.length >= 7 && pb.length >= 7 && (pa.endsWith(pb.substring(pb.length >= 10 ? pb.length - 10 : 0)) || pb.endsWith(pa.substring(pa.length >= 10 ? pa.length - 10 : 0)));
  }

  bool _emailMatch(String a, String b) {
    final ea = a.trim().toLowerCase();
    final eb = b.trim().toLowerCase();
    return ea.isNotEmpty && ea == eb;
  }

  bool _contactMatches(ScannedContactModel c, String id, String phone, String email, String name, [String? company]) {
    if (c.id == id && id.isNotEmpty) return true;
    final rawTargetId = id.replaceFirst('phone_', '').replaceFirst('matched_', '');
    final rawCId = c.id.replaceFirst('phone_', '').replaceFirst('matched_', '');
    if (rawTargetId.isNotEmpty && rawCId == rawTargetId) return true;

    // Distinct scanned cards/profiles with different IDs should NEVER match/merge!
    final bool cIsScanned = c.source != 'phone' && !c.id.startsWith('phone_') && !c.id.startsWith('matched_');
    final bool targetIsScanned = !id.startsWith('phone_') && !id.startsWith('matched_') && id.isNotEmpty;
    if (cIsScanned && targetIsScanned && c.id != id) {
      return false; // Distinct cards — keep separate!
    }

    final cleanComp1 = (company ?? '').trim();
    final cleanComp2 = c.company.trim();

    // If either company is specified, they must match to be considered the same profile
    if (cleanComp1.isNotEmpty || cleanComp2.isNotEmpty) {
      if (!CompanyNormalizer.isSimilar(cleanComp1, cleanComp2)) {
        return false; // Distinct company profiles!
      }
    }

    // If names differ, they are distinct profiles
    final cleanName1 = name.trim().toLowerCase();
    final cleanName2 = c.name.trim().toLowerCase();
    if (cleanName1.isNotEmpty && cleanName2.isNotEmpty && cleanName1 != cleanName2) {
      return false;
    }

    // Only allow merging phone-imported contacts with server match
    if (c.source == 'phone' || c.id.startsWith('phone_')) {
      if (phone.isNotEmpty && _phoneMatch(c.phone, phone)) return true;
      if (email.isNotEmpty && _emailMatch(c.email, email)) return true;
    }
    return false;
  }

  // ---------------------------------------------
  // LOAD
  // ---------------------------------------------

  List<ScannedContactModel> _deduplicateScannedContacts(List<ScannedContactModel> list) {
    final Set<String> seenIds = {};
    final Map<String, int> seenCanonicalIdMap = {};
    final Map<String, int> seenProfileKeyMap = {};
    final List<ScannedContactModel> deduplicated = [];

    for (final c in list) {
      if (c.id.isEmpty) continue;
      final rawId = c.id.replaceFirst('phone_', '').replaceFirst('matched_', '');
      final canonicalId = rawId.isNotEmpty ? rawId : c.id;

      if (!seenIds.add(c.id)) {
        continue;
      }

      // If an existing item shares the same canonical ID (e.g. phone_123 vs matched_123), merge them!
      if (rawId.isNotEmpty && (c.id.startsWith('phone_') || c.id.startsWith('matched_'))) {
        final existingCanonicalIdx = seenCanonicalIdMap[canonicalId];
        if (existingCanonicalIdx != null) {
          final existing = deduplicated[existingCanonicalIdx];
          final merged = existing.copyWith(
            isMatched: existing.isMatched || c.isMatched,
            deviceContactId: (existing.deviceContactId != null && existing.deviceContactId!.isNotEmpty)
                ? existing.deviceContactId
                : c.deviceContactId,
            matchedUserId: (existing.matchedUserId != null && existing.matchedUserId!.isNotEmpty)
                ? existing.matchedUserId
                : c.matchedUserId,
            matchedProfileImage: (existing.matchedProfileImage != null && existing.matchedProfileImage!.isNotEmpty)
                ? existing.matchedProfileImage
                : c.matchedProfileImage,
            profileImage: (existing.profileImage != null && existing.profileImage!.isNotEmpty)
                ? existing.profileImage
                : c.profileImage,
            company: existing.company.isNotEmpty ? existing.company : c.company,
            designation: existing.designation.isNotEmpty ? existing.designation : c.designation,
            email: existing.email.isNotEmpty ? existing.email : c.email,
            website: existing.website.isNotEmpty ? existing.website : c.website,
            address: existing.address.isNotEmpty ? existing.address : c.address,
            cardUrl: (existing.cardUrl != null && existing.cardUrl!.isNotEmpty) ? existing.cardUrl : c.cardUrl,
            matchedCards: (existing.matchedCards != null && existing.matchedCards!.isNotEmpty)
                ? existing.matchedCards
                : c.matchedCards,
            totalCardsCount: existing.totalCardsCount ?? c.totalCardsCount,
          );
          deduplicated[existingCanonicalIdx] = merged;
          continue;
        }
      }

      // Check for exact profile match within the same record domain (Scan vs Phone/Matched)
      // so phone/matched contacts NEVER swallow scanned cards and reduce the Scans count.
      final bool isScanRecord = isScannedContactRecord(c);
      final cleanPhone = PhoneNormalizer.last10(c.phone);
      final cleanComp = c.company.trim().toLowerCase();
      final cleanName = c.name.trim().toLowerCase();
      final profileKey = cleanPhone.length >= 7
          ? '${isScanRecord ? 'S' : 'P'}|$cleanPhone|$cleanComp|$cleanName'
          : '';

      if (profileKey.isNotEmpty && seenProfileKeyMap.containsKey(profileKey)) {
        final existingIdx = seenProfileKeyMap[profileKey]!;
        final existing = deduplicated[existingIdx];

        // Merge fields: prefer whichever has matched data, photo, or deviceContactId
        final merged = existing.copyWith(
          isMatched: existing.isMatched || c.isMatched,
          deviceContactId: (existing.deviceContactId != null && existing.deviceContactId!.isNotEmpty)
              ? existing.deviceContactId
              : c.deviceContactId,
          matchedUserId: (existing.matchedUserId != null && existing.matchedUserId!.isNotEmpty)
              ? existing.matchedUserId
              : c.matchedUserId,
          matchedProfileImage: (existing.matchedProfileImage != null && existing.matchedProfileImage!.isNotEmpty)
              ? existing.matchedProfileImage
              : c.matchedProfileImage,
          profileImage: (existing.profileImage != null && existing.profileImage!.isNotEmpty)
              ? existing.profileImage
              : c.profileImage,
          company: existing.company.isNotEmpty ? existing.company : c.company,
          designation: existing.designation.isNotEmpty ? existing.designation : c.designation,
          email: existing.email.isNotEmpty ? existing.email : c.email,
          website: existing.website.isNotEmpty ? existing.website : c.website,
          address: existing.address.isNotEmpty ? existing.address : c.address,
          cardUrl: (existing.cardUrl != null && existing.cardUrl!.isNotEmpty) ? existing.cardUrl : c.cardUrl,
          matchedCards: (existing.matchedCards != null && existing.matchedCards!.isNotEmpty)
              ? existing.matchedCards
              : c.matchedCards,
          totalCardsCount: existing.totalCardsCount ?? c.totalCardsCount,
        );
        deduplicated[existingIdx] = merged;
        continue;
      }

      if (rawId.isNotEmpty && (c.id.startsWith('phone_') || c.id.startsWith('matched_'))) {
        seenCanonicalIdMap[canonicalId] = deduplicated.length;
      }
      if (profileKey.isNotEmpty) {
        seenProfileKeyMap[profileKey] = deduplicated.length;
      }
      deduplicated.add(c);
    }

    return deduplicated;
  }

  /// Finds an existing contact by phone number (checks primary, alt, and extra phones).
  ScannedContactModel? findContactByPhone(String phone) {
    final p10 = PhoneNormalizer.last10(phone);
    if (p10.length < 7) return null;
    for (final c in _allContacts) {
      if (_allContactPhones(c).any((p) => PhoneNormalizer.isSame(p, phone))) {
        return c;
      }
    }
    return null;
  }

  /// Returns all contacts sharing the same normalized phone number (last 10 digits).
  List<ScannedContactModel> getContactsForPhone(String phone) {
    final p10 = PhoneNormalizer.last10(phone);
    if (p10.length < 7) return [];
    return _allContacts
        .where((c) => _allContactPhones(c).any((p) => PhoneNormalizer.last10(p) == p10))
        .toList();
  }

  /// Saves [incoming] as a brand-new independent record (different company, same phone).
  Future<ScannedContactModel> saveAsNewCompanyRecord(ScannedContactModel incoming) async {
    final newId = 'scan_${DateTime.now().microsecondsSinceEpoch}_${Random().nextInt(999999)}';
    final newContact = incoming.copyWith(id: newId);
    await SqliteDatabase.saveContact(newContact);
    await HiveScanDatabase.saveScannedRecord(newContact);
    await _loadSqliteContacts();
    _notify();

    // Background cloud backup to Firebase Firestore
    FirebaseContactSyncService().syncContactToFirebase(newContact);
    return newContact;
  }

  /// Saves a newly scanned card when it has the same phone number as an existing contact,
  /// preserving all companies into a single profile.
  Future<ScannedContactModel> saveMultiCompanyScan({
    required ScannedContactModel incoming,
    required ScannedContactModel existing,
    required Map<String, dynamic> chosenFields,
  }) async {
    _sqliteLoadSequence++;

    // 1. Compile incoming company profile
    final incomingCompProfile = <String, dynamic>{
      'company': chosenFields['company']?.toString() ?? incoming.company,
      'designation': chosenFields['designation']?.toString() ?? incoming.designation,
      'email': chosenFields['email']?.toString() ?? incoming.email,
      'website': chosenFields['website']?.toString() ?? incoming.website,
      'address': chosenFields['address']?.toString() ?? incoming.address,
      if (incoming.imagePath != null) 'imagePath': incoming.imagePath,
    };

    // 2. Merge company profiles into the single existing record's additionalCompanies list
    final List<Map<String, dynamic>> existingAdditional = List.from(existing.additionalCompanies);
    final inCompName = incomingCompProfile['company']?.toString().trim().toLowerCase() ?? '';
    final chosenCompany = chosenFields['company']?.toString().trim() ?? incoming.company.trim();

    // If existing company is different from chosen company, preserve existing in additionalCompanies
    if (existing.company.trim().isNotEmpty &&
        chosenCompany.isNotEmpty &&
        existing.company.trim().toLowerCase() != chosenCompany.toLowerCase() &&
        !existingAdditional.any((c) => (c['company']?.toString().trim().toLowerCase() ?? '') == existing.company.trim().toLowerCase())) {
      existingAdditional.add({
        'company': existing.company,
        'designation': existing.designation,
        'email': existing.email,
        'website': existing.website,
        'address': existing.address,
        if (existing.imagePath != null) 'imagePath': existing.imagePath,
      });
    }

    if (inCompName.isNotEmpty &&
        inCompName != chosenCompany.toLowerCase() &&
        !existingAdditional.any((c) => (c['company']?.toString().trim().toLowerCase() ?? '') == inCompName)) {
      existingAdditional.add(incomingCompProfile);
    }

    // 3. Create new profile with chosen fields and preserve links to other companies
    final newId = incoming.id.isNotEmpty && incoming.id != existing.id
        ? incoming.id
        : 'scan_${DateTime.now().microsecondsSinceEpoch}_${Random().nextInt(999999)}';

    final savedNewProfile = incoming.copyWith(
      id: newId,
      name: chosenFields['name']?.toString().isNotEmpty == true ? chosenFields['name']!.toString() : (incoming.name.isNotEmpty ? incoming.name : existing.name),
      company: chosenCompany.isNotEmpty ? chosenCompany : incoming.company,
      designation: chosenFields['designation']?.toString().isNotEmpty == true ? chosenFields['designation']!.toString() : (incoming.designation.isNotEmpty ? incoming.designation : existing.designation),
      email: chosenFields['email']?.toString().isNotEmpty == true ? chosenFields['email']!.toString() : (incoming.email.isNotEmpty ? incoming.email : existing.email),
      website: chosenFields['website']?.toString().isNotEmpty == true ? chosenFields['website']!.toString() : (incoming.website.isNotEmpty ? incoming.website : existing.website),
      address: chosenFields['address']?.toString().isNotEmpty == true ? chosenFields['address']!.toString() : (incoming.address.isNotEmpty ? incoming.address : existing.address),
      additionalCompanies: existingAdditional,
      updatedAt: DateTime.now(),
    );

    // Save existing record ensuring it is kept in database
    await SqliteDatabase.saveContact(existing);
    await HiveScanDatabase.saveScannedRecord(existing);

    // Save newly scanned company profile as a separate record
    await SqliteDatabase.saveContact(savedNewProfile);
    await HiveScanDatabase.saveScannedRecord(savedNewProfile);

    _mergeContacts([existing, savedNewProfile]);

    await _loadSqliteContacts();
    _recomputeCounts();
    _notify();

    FirebaseContactSyncService().syncContactToFirebase(savedNewProfile);
    return savedNewProfile;
  }

  Future<void> _loadSqliteContacts() async {
    final seq = ++_sqliteLoadSequence;
    try {
      if (_ownUserId == null && _ownNormalizedPhones.isEmpty) {
        await _refreshCurrentUserIdentity();
      }
      final cached = await SqliteDatabase.getAllContactsAsync();
      final hiveScans = HiveScanDatabase.getAllScannedRecords();
      final hiveSmart = HiveScanDatabase.getAllSmartCardRecords();
      if (seq != _sqliteLoadSequence) return;
      final combined = _deduplicateScannedContacts([...cached, ...hiveScans, ...hiveSmart]);
      if (combined.isNotEmpty) {
        if (seq != _sqliteLoadSequence) return;
        combined.removeWhere((c) => _deletingIds.contains(c.id) || _isOwnMatchedEntry(c));
        _allContacts = combined;
        _allContacts.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        _hasLoadedContacts = true;
        _recomputeCounts();
        _isLoading = false;
        _applyFilters();
        _precacheMatchedImages();
        _notify();
        _persistHiveSnapshots();
      }
    } catch (e) {
      debugPrint('Error loading SQLite contacts: $e');
    }
  }

  void _precacheMatchedImages() {
    // Run asynchronously without blocking frame rendering
    Future.microtask(() {
      for (final c in _allContacts) {
        final img = c.matchedProfileImage ?? c.profileImage;
        if (img != null && img.isNotEmpty && (img.startsWith('http://') || img.startsWith('https://') || !img.contains('data:'))) {
          final cleanUrl = UploadUrlResolver.resolve(img, type: 'profile');
          if (cleanUrl.isNotEmpty && (cleanUrl.startsWith('http://') || cleanUrl.startsWith('https://'))) {
            try {
              final provider = CachedNetworkImageProvider(
                cleanUrl,
                cacheKey: cleanUrl.split('?').first,
              );
              provider.resolve(const ImageConfiguration());
            } catch (_) {}
          }
        }
      }
    });
  }

  Future<void> loadContactsFromBackend({int page = 1}) {
    if (_inFlightBackendLoad != null) {
      return _inFlightBackendLoad!;
    }
    final future = _performLoadContactsFromBackend(page: page);
    _inFlightBackendLoad = future;
    future.whenComplete(() {
      if (identical(_inFlightBackendLoad, future)) {
        _inFlightBackendLoad = null;
      }
    });
    return future;
  }

  Future<void> _performLoadContactsFromBackend({int page = 1}) async {
    if (_allContacts.isEmpty) {
      _isLoading = true;
      _notify();
    } else {
      _isRefreshing = true;
    }

    try {
      await _refreshCurrentUserIdentity();
      await _flushPendingDeletions();

      final rawContacts = await _repository.getContacts(page: page, limit: 500);
      final serverContacts = <ScannedContactModel>[];

      for (final item in rawContacts) {
        if (item is Map<String, dynamic>) {
          try {
            final parsed = ScannedContactModel.fromJson(item);
            serverContacts.add(
              parsed.copyWith(
                source: (item['source'] != null && item['source'].toString().isNotEmpty)
                    ? item['source'].toString()
                    : parsed.source,
                syncStatus: 'synced',
              ),
            );
          } catch (e) {
            debugPrint('Error parsing contact item: $e');
          }
        }
      }

      // Filter out any contacts that are currently being deleted to prevent re-adding them
      // STRICTLY filter by contact ID so independent records sharing a phone number are preserved
      final safeServerContacts = serverContacts.where((c) {
        return !_deletingIds.contains(c.id);
      }).toList();

      await SqliteDatabase.reconcileSmartCardContacts(safeServerContacts);

      final cached = await SqliteDatabase.getAllContactsAsync();
      // Only retain unsynced local Hive scans so server-deleted records never resurrect from Hive
      final unsyncedHiveScans = HiveScanDatabase.getAllScannedRecords()
          .where((c) => c.syncStatus == 'pending' || c.id.startsWith('scan_'))
          .toList();
      final merged = _deduplicateScannedContacts([...cached, ...unsyncedHiveScans])
          .where((c) => !_deletingIds.contains(c.id) && !_isOwnMatchedEntry(c))
          .toList();
      _allContacts = merged;
      _allContacts.sort((a, b) => b.createdAt.compareTo(a.createdAt));

      // Keep Firestore backup updated for genuine scans, and restore ONLY during empty recovery
      try {
        unawaited(FirebaseContactSyncService().syncAllLocalScansToFirebase());
        final hasExistingScans = _allContacts.any(isScannedContactRecord);
        if (!_didAttemptFirebaseRestore && safeServerContacts.isEmpty && !hasExistingScans) {
          _didAttemptFirebaseRestore = true;
          final restored = await FirebaseContactSyncService().restoreContactsFromFirebase();
          if (restored.isNotEmpty) {
            final refreshedHive = HiveScanDatabase.getAllScannedRecords();
            _allContacts = _deduplicateScannedContacts([..._allContacts, ...refreshedHive])
                .where((c) => !_deletingIds.contains(c.id) && !_isOwnMatchedEntry(c))
                .toList();
            _allContacts.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          }
        }
      } catch (e) {
        debugPrint('⚠️ Firebase sync/restore during load error: $e');
      }

      // Restore favorites from server favorites sync record after uninstall/reinstall
      ({
        Set<String> deviceIds,
        Set<int> cardIds,
        Set<String> phoneDigits,
        Set<String> emails,
      })? remoteFavs;
      try {
        remoteFavs = await BackendSyncService().fetchFavoritesFromServer();
        if (remoteFavs != null) {
          for (int i = 0; i < _allContacts.length; i++) {
            final c = _allContacts[i];
            if (c.isFavorite) continue;
            final cid = int.tryParse(c.id);
            final p10 = PhoneNormalizer.last10(c.phone);
            final cleanEmail = c.email.trim().toLowerCase();
            final bool matchId = cid != null && remoteFavs.cardIds.contains(cid);
            final bool matchDevId = c.deviceContactId != null &&
                remoteFavs.deviceIds.contains(c.deviceContactId);
            final bool matchPhone =
                p10.length >= 7 && remoteFavs.phoneDigits.contains(p10);
            final bool matchEmail =
                cleanEmail.isNotEmpty && remoteFavs.emails.contains(cleanEmail);
            if (matchId || matchDevId || matchPhone || matchEmail) {
              final favUpdated = c.copyWith(isFavorite: true);
              _allContacts[i] = favUpdated;
              unawaited(SqliteDatabase.saveContact(favUpdated));
            }
          }
        }
      } catch (_) {}

      _hasLoadedContacts = true;
      _recomputeCounts();
      _persistHiveSnapshots();

      await _saveLifetimeScanCount(scannedContactsCount);
      _applyFilters();

      // Retroactively sync any local scanned cards / local favorite changes not yet in server PostgreSQL
      unawaited(_syncMissingLocalScansAndFavoritesToServer(safeServerContacts, remoteFavs));
    } catch (e) {
      debugPrint('Error loading contacts from backend: $e');
      await _loadSqliteContacts();
    } finally {
      _isRefreshing = false;
      _isLoading = false;
      _notify();
    }
  }

  // ---------------------------------------------
  // SEARCH & PAGINATION
  // ---------------------------------------------

  void setSearchQuery(String query) {
    _searchQuery = query;
    _currentPage = 1;
    _applyFilters();
  }

  void loadMore() {
    if ((_currentPage * _pageSize) < _allContacts.length) {
      _currentPage++;
      _applyFilters();
    }
  }

  void _applyFilters() {
    List<ScannedContactModel> filtered = _allContacts;

    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      filtered = filtered.where((c) {
        return c.name.toLowerCase().contains(q) ||
            c.phone.contains(q) ||
            (c.alternativePhone?.contains(q) ?? false) ||
            c.email.toLowerCase().contains(q) ||
            c.company.toLowerCase().contains(q);
      }).toList();
    }

    if (_activeFilter == 'Phone') {
      filtered = filtered.where((c) => c.source == 'phone' || c.id.startsWith('phone_')).toList();
    } else if (_activeFilter == 'Matched') {
      filtered = filtered.where((c) => c.isMatched || (c.matchedUserId != null && c.matchedUserId!.isNotEmpty) || (c.matchedCards != null && c.matchedCards!.isNotEmpty)).toList();
    } else if (_activeFilter == 'Scanned') {
      filtered = filtered.where((c) {
        if (c.source == 'phone' || c.id.startsWith('phone_')) return false;
        return true;
      }).toList();
    } else if (_activeFilter == 'Favorites') {
      filtered = filtered.where((c) => c.isFavorite).toList();
    }

    final end = (_currentPage * _pageSize).clamp(0, filtered.length);
    _filteredContacts = filtered.sublist(0, end);
    _notify();
  }

  // ---------------------------------------------
  // PHONE MATCHING WITH BACKEND (Batched & Persisted)
  // ---------------------------------------------

  static String? _firstNonNullString(Iterable<dynamic> candidates) {
    for (final c in candidates) {
      final str = c?.toString().trim() ?? '';
      if (str.isNotEmpty && str.toLowerCase() != 'null') {
        return str;
      }
    }
    return null;
  }

  static String? _resolveMatchedImage(Map<String, dynamic> itm) {
    final direct = _firstNonNullString([
      itm['profileImage'],
      itm['profile_image'],
      itm['profileImageName'],
      itm['profile_image_name'],
      itm['matched_profile_image'],
      itm['matchedProfileImage'],
      itm['user_image'],
      itm['userImage'],
      itm['user_photo'],
      itm['userPhoto'],
      itm['avatar'],
      itm['image'],
      itm['photo'],
      itm['logo'],
      itm['company_logo'],
      itm['companyLogo'],
    ]);
    if (direct != null) return direct;

    final cardsList = (itm['cards'] as Iterable?) ?? (itm['matchedCards'] as Iterable?);
    if (cardsList == null) return null;

    for (final card in cardsList) {
      if (card is! Map) continue;
      final cardImg = _firstNonNullString([
        card['profileImageName'],
        card['profile_image_name'],
        card['profileImage'],
        card['profile_image'],
        card['user_image'],
        card['userImage'],
        card['user_photo'],
        card['userPhoto'],
        card['avatar'],
        card['image'],
        card['photo'],
        card['logo'],
        card['company_logo'],
        card['companyLogo'],
        card['front_image'],
        card['card_image'],
        card['image_url'],
        card['url'],
      ]);
      if (cardImg != null) return cardImg;
    }
    return null;
  }

  static List<Map<String, dynamic>>? _parseMatchedCards(Map<String, dynamic> item) {
    final raw = (item['cards'] as Iterable?) ?? (item['matchedCards'] as Iterable?);
    return raw?.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  static int? _parseCardCount(Map<String, dynamic> item) {
    final raw = item['cardCount'];
    return raw is int ? raw : int.tryParse(raw?.toString() ?? '');
  }

  static BusinessLocationData? _extractMatchedLocation(
    Map<String, dynamic> item,
    List<Map<String, dynamic>>? cards,
  ) {
    final direct = BusinessLocationData.fromJson(item);
    if (direct != null) return direct;
    if (cards != null) {
      for (final card in cards) {
        final loc = BusinessLocationData.fromJson(card);
        if (loc != null) return loc;
      }
    }
    return null;
  }

  Future<void> updateContactBusinessLocation(
    String contactId,
    BusinessLocationData location,
  ) async {
    final idx = _allContacts.indexWhere((c) => c.id == contactId);
    if (idx == -1) return;
    final current = _allContacts[idx];
    if (current.businessLocation == location) return;
    final updated = current.copyWith(
      businessLocation: location,
      address: current.address.trim().isNotEmpty ? current.address : location.address,
      company: current.company.trim().isNotEmpty ? current.company : location.businessName,
    );
    _allContacts[idx] = updated;
    await SqliteDatabase.saveContact(updated);
    _recomputeCounts();
    _persistHiveSnapshots();
    _applyFilters();
    _notify();
  }

  Future<void> matchPhoneContactsWithServer({
    bool force = false,
    List<String>? devicePhones,
    Map<String, String>? phoneToNameMap,
    Map<String, String>? phoneToDevIdMap,
  }) async {
    if (_isMatchingPhones) return;

    final now = DateTime.now();
    if (!force && _lastMatchTimestamp != null && now.difference(_lastMatchTimestamp!).inMinutes < 15) {
      debugPrint('Skipping phone matching API: throttled within 15 mins.');
      return;
    }

    _isMatchingPhones = true;
    _notify();

    try {
      await _refreshCurrentUserIdentity();

      final phoneNumbers = <String>{};
      final devicePhoneTenSet = <String>{};

      for (final c in _allContacts) {
        if (_isOwnMatchedEntry(c)) continue;
        for (final p in _allContactPhones(c)) {
          final cleaned = p.trim();
          final p10 = PhoneNormalizer.last10(cleaned);
          if (cleaned.isNotEmpty && !_ownNormalizedPhones.contains(p10)) {
            phoneNumbers.add(cleaned);
          }
        }
      }

      if (devicePhones != null) {
        for (final p in devicePhones) {
          final cleaned = p.trim();
          if (cleaned.isEmpty) continue;
          final p10 = PhoneNormalizer.last10(cleaned);
          if (_ownNormalizedPhones.contains(p10)) continue;
          phoneNumbers.add(cleaned);
          if (p10.length >= 7) devicePhoneTenSet.add(p10);
        }
      }

      final phoneList = phoneNumbers.toList();
      if (phoneList.isEmpty) return;

      // Batch phone numbers in chunks of 200 for fast & safe payload delivery
      const chunkSize = 200;
      final rawMatches = <dynamic>[];

      for (var i = 0; i < phoneList.length; i += chunkSize) {
        final chunk = phoneList.sublist(
          i,
          (i + chunkSize > phoneList.length) ? phoneList.length : i + chunkSize,
        );
        try {
          final batchMatches = await _repository.matchPhoneContacts(chunk);
          if (batchMatches.isNotEmpty) {
            rawMatches.addAll(batchMatches);
          }
        } catch (err) {
          debugPrint('Error matching batch $i to ${i + chunk.length}: $err');
        }
      }

      final bool hasDevicePhones = devicePhones != null && devicePhones.isNotEmpty;
      if (hasDevicePhones) {
        _lastMatchTimestamp = DateTime.now();
      }
      if (rawMatches.isEmpty) return;

      final pendingTombstones = await SqliteDatabase.getPendingDeletionTombstonesAsync();
      final pendingDeletionIds = pendingTombstones
          .map((t) => (t['id'] ?? '').trim())
          .where((id) => id.isNotEmpty)
          .toSet();

      bool updatedAny = false;
      final Map<String, ScannedContactModel> byId = {
        for (final c in _allContacts) c.id: c,
      };

      for (final item in rawMatches) {
        if (item is! Map<String, dynamic>) continue;

        final matchedPhone = item['matchedPhone']?.toString().trim() ?? '';
        final matchedTenDigit = item['matchedTenDigit']?.toString().trim() ?? '';
        final itemUserId = item['userId']?.toString().trim() ?? '';

        if (matchedPhone.isEmpty && matchedTenDigit.isEmpty) continue;
        if (_isOwnUserMatch(itemUserId, matchedPhone, matchedTenDigit)) continue;

        final contactsToUpdate = byId.values.where((c) {
          if (itemUserId.isNotEmpty && (c.matchedUserId?.trim() ?? '') == itemUserId) {
            return true;
          }
          return _allContactPhones(c).any((cp) {
            final digits = _phone(cp);
            return (matchedTenDigit.isNotEmpty && digits.endsWith(matchedTenDigit)) ||
                (matchedPhone.isNotEmpty && _phoneMatch(cp, matchedPhone));
          });
        }).toList();

        final resolvedProfileImg = _resolveMatchedImage(item);
        final resolvedCompanyName = _firstNonNullString([item['company'], item['companyName']]) ?? '';
        final resolvedCards = _parseMatchedCards(item);
        final resolvedCardCount = _parseCardCount(item);
        final resolvedProfessions = <String>{
          if (item['professions'] is List)
            ...(item['professions'] as List)
                .map((p) => p?.toString().trim() ?? '')
                .where((p) => p.isNotEmpty && p.toLowerCase() != 'null'),
          if (resolvedCards != null)
            for (final card in resolvedCards)
              if (card['professions'] is List)
                ...(card['professions'] as List)
                    .map((p) => p?.toString().trim() ?? '')
                    .where((p) => p.isNotEmpty && p.toLowerCase() != 'null'),
        }.toList();
        final resolvedCategory = _firstNonNullString([item['category']]);
        final resolvedDesignation = _firstNonNullString([item['designation'], item['category']]);
        final resolvedCardUrl = _firstNonNullString([item['cardUrl']]);
        final resolvedAddress = _firstNonNullString([item['address']]) ?? '';
        final resolvedDistrict = _firstNonNullString([item['district'], item['city']]);
        final resolvedState = _firstNonNullString([item['state']]);
        final resolvedPincode = _firstNonNullString([item['pincode'], item['pin_code']]);
        final resolvedLocation = _extractMatchedLocation(item, resolvedCards);

        final resolvedName = _firstNonNullString([item['name'], item['displayName']]);
        final resolvedEmail = _firstNonNullString([item['email']]);
        final resolvedWebsite = _firstNonNullString([item['website'], item['websiteUrl']]);
        final resolvedDevContactId = phoneToDevIdMap != null
            ? (phoneToDevIdMap[matchedTenDigit] ??
                phoneToDevIdMap[matchedPhone] ??
                phoneToDevIdMap[_phone(matchedPhone)])
            : null;

        if (contactsToUpdate.isNotEmpty) {
          for (final contact in contactsToUpdate) {
            final freshName = (resolvedName != null &&
                    resolvedName.toLowerCase() != 'smartcard user')
                ? resolvedName
                : contact.name;
            final updated = contact.copyWith(
              isMatched: true,
              deviceContactId: contact.deviceContactId ?? resolvedDevContactId,
              name: freshName,
              company: resolvedCompanyName.isNotEmpty ? resolvedCompanyName : contact.company,
              matchedUserId: itemUserId.isNotEmpty ? itemUserId : contact.matchedUserId,
              totalCardsCount: resolvedCardCount ?? contact.totalCardsCount,
              primaryDesignation: resolvedCategory ?? resolvedDesignation ?? contact.primaryDesignation,
              designation: (resolvedDesignation != null && resolvedDesignation.isNotEmpty)
                  ? resolvedDesignation
                  : contact.designation,
              email: (resolvedEmail != null && resolvedEmail.isNotEmpty) ? resolvedEmail : contact.email,
              website: (resolvedWebsite != null && resolvedWebsite.isNotEmpty) ? resolvedWebsite : contact.website,
              cardUrl: resolvedCardUrl ?? contact.cardUrl,
              matchedProfileImage: resolvedProfileImg ?? contact.matchedProfileImage,
              matchedCards: resolvedCards ?? contact.matchedCards,
              address: resolvedAddress.isNotEmpty ? resolvedAddress : contact.address,
              district: (resolvedDistrict != null && resolvedDistrict.isNotEmpty) ? resolvedDistrict : contact.district,
              stateName: (resolvedState != null && resolvedState.isNotEmpty) ? resolvedState : contact.stateName,
              pinCode: (resolvedPincode != null && resolvedPincode.isNotEmpty) ? resolvedPincode : contact.pinCode,
              businessLocation: resolvedLocation ?? contact.businessLocation,
              corporateTags: resolvedProfessions.isNotEmpty
                  ? resolvedProfessions
                  : contact.corporateTags,
              updatedAt: DateTime.now(),
            );
            if (updated != contact) {
              byId[updated.id] = updated;
              await SqliteDatabase.saveContact(updated);
              updatedAny = true;
            }
          }
        } else if (hasDevicePhones) {
          final normTen = matchedTenDigit.isNotEmpty
              ? matchedTenDigit
              : PhoneNormalizer.last10(matchedPhone);
          if (normTen.length < 7 || !devicePhoneTenSet.contains(normTen)) {
            continue;
          }

          final suffix = itemUserId.isNotEmpty
              ? itemUserId
              : (matchedTenDigit.isNotEmpty ? matchedTenDigit : matchedPhone);
          final newId = 'matched_$suffix';
          if (_deletingIds.contains(newId) ||
              pendingDeletionIds.contains(newId) ||
              byId.containsKey(newId)) {
            continue;
          }

          String contactName = _firstNonNullString([item['name'], item['displayName']]) ?? '';
          if (contactName.isEmpty || contactName.toLowerCase() == 'smartcard user') {
            contactName = phoneToNameMap != null
                ? (phoneToNameMap[normTen] ??
                    phoneToNameMap[matchedPhone] ??
                    'SmartCard User')
                : 'SmartCard User';
          }

          final bool inheritFav = byId.values.any((c) =>
              c.isFavorite &&
              _allContactPhones(c).any((p) => PhoneNormalizer.last10(p) == normTen));

          final newMatched = ScannedContactModel(
            id: newId,
            deviceContactId: resolvedDevContactId,
            name: contactName,
            company: resolvedCompanyName,
            designation: resolvedDesignation ?? '',
            phone: matchedPhone.isNotEmpty ? matchedPhone : matchedTenDigit,
            email: item['email']?.toString() ?? '',
            website: '',
            address: resolvedAddress,
            district: resolvedDistrict,
            stateName: resolvedState,
            pinCode: resolvedPincode,
            socialLinks: const [],
            source: 'phone',
            isFavorite: inheritFav,
            isMatched: true,
            matchedUserId: itemUserId.isNotEmpty ? itemUserId : null,
            totalCardsCount: resolvedCardCount,
            primaryDesignation: resolvedCategory ?? resolvedDesignation,
            cardUrl: resolvedCardUrl,
            matchedProfileImage: resolvedProfileImg,
            matchedCards: resolvedCards,
            businessLocation: resolvedLocation,
            corporateTags: resolvedProfessions,
            createdAt: DateTime.now(),
          );
          byId[newMatched.id] = newMatched;
          await SqliteDatabase.saveContact(newMatched);
          updatedAny = true;
        }
      }

      if (updatedAny) {
        _allContacts = byId.values
            .where((c) => !_deletingIds.contains(c.id) && !_isOwnMatchedEntry(c))
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        _hasLoadedContacts = true;
        _recomputeCounts();
        _persistHiveSnapshots();
        _applyFilters();
        _precacheMatchedImages();
      }
    } catch (e) {
      debugPrint('Error matching phone contacts with server: $e');
    } finally {
      _isMatchingPhones = false;
      _notify();
    }
  }

  // ---------------------------------------------
  // MERGE (dedup by id / phone / email)
  // ---------------------------------------------

  void _mergeContacts(List<ScannedContactModel> incoming) {
    for (final contact in incoming) {
      if (_deletingIds.contains(contact.id)) continue;
      final bool incomingIsScan = isScannedContactRecord(contact);
      final idx = _allContacts.indexWhere(
        (c) =>
            isScannedContactRecord(c) == incomingIsScan &&
            _contactMatches(c, contact.id, contact.phone, contact.email, contact.name, contact.company),
      );

      if (idx != -1) {
        final old = _allContacts[idx];
        final bool oldIsScanned = isScannedContactRecord(old);
        final bool incomingIsPhone = !incomingIsScan;

        if (oldIsScanned && incomingIsPhone) {
          // Keep old scanned ID and source, but merge any extra details from phone contact
          _allContacts[idx] = old.copyWith(
            profileImage: old.profileImage?.isNotEmpty == true ? old.profileImage : contact.profileImage,
            imagePath: old.imagePath?.isNotEmpty == true ? old.imagePath : contact.imagePath,
            company: old.company.isNotEmpty ? old.company : contact.company,
            designation: old.designation.isNotEmpty ? old.designation : contact.designation,
            email: old.email.isNotEmpty ? old.email : contact.email,
            isMatched: old.isMatched || contact.isMatched,
            matchedUserId: old.matchedUserId ?? contact.matchedUserId,
            matchedProfileImage: old.matchedProfileImage ?? contact.matchedProfileImage,
            matchedCards: old.matchedCards ?? contact.matchedCards,
            cardUrl: (old.cardUrl?.isNotEmpty == true) ? old.cardUrl : contact.cardUrl,
          );
        } else {
          _allContacts[idx] = contact.copyWith(
            id: (oldIsScanned) ? old.id : contact.id,
            source: (oldIsScanned) ? old.source : contact.source,
            isMatched: old.isMatched || contact.isMatched,
            matchedUserId: old.matchedUserId ?? contact.matchedUserId,
            matchedProfileImage: old.matchedProfileImage ?? contact.matchedProfileImage,
            matchedCards: old.matchedCards ?? contact.matchedCards,
            cardUrl: (contact.cardUrl?.isNotEmpty == true) ? contact.cardUrl : old.cardUrl,
            profileImage: contact.profileImage?.isNotEmpty == true ? contact.profileImage : old.profileImage,
            imagePath: contact.imagePath?.isNotEmpty == true ? contact.imagePath : old.imagePath,
          );
        }
      } else {
        _allContacts.add(contact);
      }
    }
    _allContacts.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    _recomputeCounts();
  }

  // ---------------------------------------------
  // DUPLICATE DETECTION & MERGE
  // ---------------------------------------------

  /// Evaluates [incoming] scanned card against existing database & in-memory contacts.
  /// Distinguishes between:
  ///   - [CardDuplicateType.exactDuplicate]: Same card (identical ID, digital card URL, or same phone + same name/company)
  ///   - [CardDuplicateType.sameNumberDifferentCard]: Same card/phone number, but different physical card / person
  ///   - [CardDuplicateType.none]: Unique new card
  CardDuplicateCheck checkCardDuplicate(
    ScannedContactModel incoming, {
    List<AppContact>? phoneContacts,
  }) {
    final inPhone = incoming.phone.trim();
    final inPhone10 = PhoneNormalizer.last10(inPhone);
    final inEmail = incoming.email.trim().toLowerCase();
    final inName = incoming.name.trim().toLowerCase();
    final inCompany = incoming.company.trim().toLowerCase();
    final inCardUrl = (incoming.cardUrl ?? '').trim().toLowerCase();
    final inMatchedUserId = (incoming.matchedUserId ?? '').trim();

    CardDuplicateCheck? pendingSameNumberCheck;

    for (final c in _allContacts) {
      // 1. Exact ID match
      if (incoming.id.isNotEmpty && c.id == incoming.id) {
        return CardDuplicateCheck(
          type: CardDuplicateType.exactDuplicate,
          existingContact: c,
          matchedField: 'ID',
        );
      }

      // 2. Exact Card URL match (Digital SmartCard link)
      if (inCardUrl.isNotEmpty && (c.cardUrl ?? '').trim().isNotEmpty) {
        if (c.cardUrl!.trim().toLowerCase() == inCardUrl) {
          return CardDuplicateCheck(
            type: CardDuplicateType.exactDuplicate,
            existingContact: c,
            matchedField: 'Card URL',
          );
        }
      }

      // 3. Exact Matched User ID match
      if (inMatchedUserId.isNotEmpty && (c.matchedUserId ?? '').trim().isNotEmpty) {
        if (c.matchedUserId!.trim() == inMatchedUserId) {
          return CardDuplicateCheck(
            type: CardDuplicateType.exactDuplicate,
            existingContact: c,
            matchedField: 'User Card ID',
          );
        }
      }

      // 4. Phone Match Evaluation (Primary, Alternative, or Additional Phones)
      bool phoneMatched = false;
      String? matchedPhone;
      if (inPhone10.length >= 7) {
        if (PhoneNormalizer.isSame(c.phone, inPhone)) {
          phoneMatched = true;
          matchedPhone = c.phone;
        } else if (c.alternativePhone != null && PhoneNormalizer.isSame(c.alternativePhone!, inPhone)) {
          phoneMatched = true;
          matchedPhone = c.alternativePhone;
        } else {
          for (final ap in c.additionalPhones) {
            if (PhoneNormalizer.isSame(ap, inPhone)) {
              phoneMatched = true;
              matchedPhone = ap;
              break;
            }
          }
        }
      }

      if (phoneMatched) {
        final cName = c.name.trim().toLowerCase();
        final cCompany = c.company.trim();

        // 1. Both have company info specified
        if (inCompany.isNotEmpty && cCompany.isNotEmpty) {
          if (CompanyNormalizer.isSimilar(inCompany, cCompany)) {
            // Same phone + same or similar company -> CASE A: Duplicate / Scam Alert
            return CardDuplicateCheck(
              type: CardDuplicateType.exactDuplicate,
              existingContact: c,
              matchedField: 'Phone: $matchedPhone & Company: ${c.company}',
            );
          }

          // Check if incoming company matches any company in additionalCompanies
          for (final ac in c.additionalCompanies) {
            final acComp = ac['company']?.toString().trim() ?? '';
            if (acComp.isNotEmpty && CompanyNormalizer.isSimilar(inCompany, acComp)) {
              return CardDuplicateCheck(
                type: CardDuplicateType.exactDuplicate,
                existingContact: c,
                matchedField: 'Phone: $matchedPhone & Company: $acComp',
              );
            }
          }

          // Same phone + different company -> candidate for CASE B.
          // Don't return immediately; keep searching in case another card sharing this phone is an exact match!
          pendingSameNumberCheck ??= CardDuplicateCheck(
            type: CardDuplicateType.sameNumberDifferentCard,
            existingContact: c,
            matchedField: 'Phone: $matchedPhone',
          );
          continue;
        }

        // 2. Company information is missing from one or both cards
        // Requirement 8: "If company information is missing from either card, do not automatically
        // classify it as a different company solely because the company field is empty."
        final bool bothNamesPresent = inName.isNotEmpty && cName.isNotEmpty;
        final bool nameMatches = bothNamesPresent &&
            (inName == cName || inName.contains(cName) || cName.contains(inName));
        final bool emailMatches = inEmail.isNotEmpty && inEmail == c.email.trim().toLowerCase();

        if (bothNamesPresent && !nameMatches && !emailMatches) {
          // Distinctly different person names sharing phone -> CASE B
          pendingSameNumberCheck ??= CardDuplicateCheck(
            type: CardDuplicateType.sameNumberDifferentCard,
            existingContact: c,
            matchedField: 'Phone: $matchedPhone',
          );
          continue;
        }

        // Same person name, matching email, or one name empty -> CASE A: Exact Duplicate
        return CardDuplicateCheck(
          type: CardDuplicateType.exactDuplicate,
          existingContact: c,
          matchedField: 'Phone: $matchedPhone',
        );
      }

      // 5. Email Match
      if (inEmail.isNotEmpty && c.email.trim().isNotEmpty) {
        if (c.email.trim().toLowerCase() == inEmail) {
          final cName = c.name.trim().toLowerCase();
          final bool nameMatches = inName.isEmpty || cName.isEmpty || inName == cName || inName.contains(cName) || cName.contains(inName);
          if (nameMatches) {
            return CardDuplicateCheck(
              type: CardDuplicateType.exactDuplicate,
              existingContact: c,
              matchedField: 'Email: ${c.email}',
            );
          } else {
            pendingSameNumberCheck ??= CardDuplicateCheck(
              type: CardDuplicateType.sameNumberDifferentCard,
              existingContact: c,
              matchedField: 'Email: ${c.email}',
            );
          }
        }
      }
    }

    // 6. Check phone contacts if provided and phone was not matched in scanned cards
    if (phoneContacts != null && inPhone10.length >= 7) {
      for (final pc in phoneContacts) {
        bool pcMatched = false;
        String? pcMatchedPhone;
        for (final p in pc.phones) {
          if (PhoneNormalizer.isSame(p.number, inPhone)) {
            pcMatched = true;
            pcMatchedPhone = p.number;
            break;
          }
        }
        if (pcMatched) {
          final pcScanned = ScannedContactModel(
            id: pc.id,
            name: pc.displayName,
            phone: pcMatchedPhone ?? inPhone,
            company: pc.company ?? '',
            designation: pc.jobTitle ?? '',
            email: pc.primaryEmail,
            website: pc.websites.isNotEmpty ? pc.websites.first.url : '',
            address: pc.addresses.isNotEmpty ? pc.addresses.first.address : '',
            source: 'phone',
            socialLinks: const [],
            createdAt: DateTime.now(),
          );
          final pcComp = (pc.company ?? '').trim();
          final pcName = pc.displayName.trim().toLowerCase();

          if (inCompany.isNotEmpty && pcComp.isNotEmpty && CompanyNormalizer.isSimilar(inCompany, pcComp)) {
            return CardDuplicateCheck(
              type: CardDuplicateType.exactDuplicate,
              existingContact: pcScanned,
              matchedField: 'Phone: $pcMatchedPhone & Company: $pcComp',
            );
          } else if (inName.isNotEmpty && pcName.isNotEmpty && inName == pcName && (inCompany.isEmpty || pcComp.isEmpty)) {
            return CardDuplicateCheck(
              type: CardDuplicateType.exactDuplicate,
              existingContact: pcScanned,
              matchedField: 'Phone: $pcMatchedPhone & Name: ${pc.displayName}',
            );
          } else {
            pendingSameNumberCheck ??= CardDuplicateCheck(
              type: CardDuplicateType.sameNumberDifferentCard,
              existingContact: pcScanned,
              matchedField: 'Phone: $pcMatchedPhone',
            );
          }
        }
      }
    }

    if (pendingSameNumberCheck != null) {
      return pendingSameNumberCheck;
    }

    return const CardDuplicateCheck(type: CardDuplicateType.none);
  }

  /// Backward-compatible helper returning existing duplicate if any.
  ScannedContactModel? findDuplicate(ScannedContactModel incoming) {
    final check = checkCardDuplicate(incoming);
    return check.isDuplicate ? check.existingContact : null;
  }

  /// Returns true if [phone] already exists in any stored contact (normalized).
  bool phoneAlreadyExists(String phone) {
    final p10 = PhoneNormalizer.last10(phone);
    if (p10.length < 7) return false;
    return _allContacts.any(
      (c) => _allContactPhones(c).any((p) => PhoneNormalizer.isSame(p, phone)),
    );
  }

  // ---------------------------------------------
  // MERGE
  // ---------------------------------------------

  /// Merges [incoming] into [existing] contact.
  /// Rules:
  ///   - Preserve all existing non-empty fields.
  ///   - Combine all phone numbers safely into additionalPhones, deduplicated.
  ///   - Combine emails, websites, physical addresses, social links.
  ///   - Preserve profile photos and digital SmartCard matching references.
  ///   - Remove duplicate ID if different so only one master card remains.
  ///   - Never silently delete existing data.
  Future<void> mergeScannedContact(
    ScannedContactModel existing,
    ScannedContactModel incoming,
  ) async {
    _sqliteLoadSequence++;
    // Build merged all-phones list
    final allPhones = <String>[
      existing.phone,
      ...existing.additionalPhones,
      if (existing.alternativePhone != null && existing.alternativePhone!.isNotEmpty)
        existing.alternativePhone!,
    ];

    // Add incoming.phone only if not already stored
    if (incoming.phone.isNotEmpty && !PhoneNormalizer.existsIn(incoming.phone, allPhones)) {
      allPhones.add(incoming.phone);
    }
    // Also include incoming additional/alternative phones
    for (final ap in incoming.additionalPhones) {
      if (ap.isNotEmpty && !PhoneNormalizer.existsIn(ap, allPhones)) {
        allPhones.add(ap);
      }
    }
    if (incoming.alternativePhone != null &&
        incoming.alternativePhone!.isNotEmpty &&
        !PhoneNormalizer.existsIn(incoming.alternativePhone!, allPhones)) {
      allPhones.add(incoming.alternativePhone!);
    }

    // Deduplicate additionalPhones (exclude primary phone)
    final extraPhones = PhoneNormalizer.deduplicate(
      allPhones.where((p) => !PhoneNormalizer.isSame(p, existing.phone)).toList(),
    );

    // Merge emails — preserve existing; add incoming only if different + valid
    final String mergedEmail;
    final inEmail = incoming.email.trim();
    final exEmail = existing.email.trim();
    if (exEmail.isNotEmpty) {
      mergedEmail = exEmail;
    } else if (inEmail.isNotEmpty) {
      mergedEmail = inEmail;
    } else {
      mergedEmail = '';
    }

    // Combine social links safely
    final Set<String> mergedSocial = {...existing.socialLinks, ...incoming.socialLinks};

    final merged = existing.copyWith(
      company: existing.company.isNotEmpty ? existing.company : incoming.company,
      designation: existing.designation.isNotEmpty ? existing.designation : incoming.designation,
      website: existing.website.isNotEmpty ? existing.website : incoming.website,
      address: existing.address.isNotEmpty ? existing.address : incoming.address,
      email: mergedEmail,
      additionalPhones: extraPhones,
      socialLinks: mergedSocial.toList(),
      // Preserve images
      profileImage: existing.profileImage?.isNotEmpty == true ? existing.profileImage : incoming.profileImage,
      imagePath: existing.imagePath?.isNotEmpty == true ? existing.imagePath : incoming.imagePath,
      // Preserve digital card matches
      isMatched: existing.isMatched || incoming.isMatched,
      matchedUserId: existing.matchedUserId ?? incoming.matchedUserId,
      matchedCards: existing.matchedCards ?? incoming.matchedCards,
      cardUrl: existing.cardUrl ?? incoming.cardUrl,
      syncStatus: 'pending',
    );

    // Remove separate duplicate record if incoming had a distinct ID in database
    if (incoming.id.isNotEmpty && incoming.id != existing.id) {
      await SqliteDatabase.deleteContact(incoming.id);
      await HiveScanDatabase.deleteRecordAny(incoming.id);
      _allContacts.removeWhere((c) => c.id == incoming.id);
    }

    await SqliteDatabase.saveContact(merged);
    await HiveScanDatabase.saveScannedRecord(merged);
    _mergeContacts([merged]);
    _recomputeCounts();
    await _saveLifetimeScanCount(scannedContactsCount);
    _applyFilters();
    _notify();

    // Sync merged record to backend
    BackendSyncService().uploadContact(merged).then((success) {
      if (success) SqliteDatabase.updateSyncStatus(merged.id, 'synced');
    }).catchError((_) {});

    // Sync merged record to Firebase Firestore
    FirebaseContactSyncService().syncContactToFirebase(merged);

    debugPrint('✅ Merged contact ${incoming.name} → ${existing.name} (master phone: ${merged.phone}, extra phones: ${merged.additionalPhones.length})');
  }

  // ---------------------------------------------
  // ADD / EDIT (3-Tier: SQLite -> Device Phonebook -> Live Server)
  // ---------------------------------------------

  /// Atomically saves or updates an app profile across Hive, SQLite, Firebase, and Native Contacts.
  /// Step 1: Save locally in Hive & SQLite.
  /// Step 2: Sync to Firebase Firestore.
  /// Step 3: Synchronize all numbers into 1 native device contact.
  /// Step 4: Immediately update UI without requiring app restart.
  Future<ScannedContactModel> saveOrUpdateProfile(ScannedContactModel profile) async {
    _sqliteLoadSequence++;
    final effectiveId = (profile.id.trim().isNotEmpty && profile.id != 'null')
        ? profile.id
        : 'scan_${DateTime.now().microsecondsSinceEpoch}_${Random().nextInt(999999)}';
    final effectiveSource = (profile.source != null && profile.source!.isNotEmpty && profile.source != 'phone')
        ? profile.source!
        : 'scanned';

    var valid = profile.copyWith(
      id: effectiveId,
      source: effectiveSource,
      updatedAt: DateTime.now(),
    );

    // 1. Save locally in SQLite & Hive (Instant UI response)
    await SqliteDatabase.saveContact(valid);
    await HiveScanDatabase.saveScannedRecord(valid);
    _mergeContacts([valid]);
    _recomputeCounts();
    if (scannedContactsCount > _lifetimeScanCount) {
      _lifetimeScanCount = scannedContactsCount;
    }
    await _saveLifetimeScanCount(_lifetimeScanCount);
    _applyFilters();
    _notify();

    // 2. Synchronize with Native Device Contacts (all phone numbers in 1 device contact)
    try {
      final savedDeviceId = await ContactSaverService.saveToDevice(valid);
      if (savedDeviceId != null && savedDeviceId.isNotEmpty) {
        valid = valid.copyWith(deviceContactId: savedDeviceId);
        await SqliteDatabase.saveContact(valid);
        await HiveScanDatabase.saveScannedRecord(valid);
        _mergeContacts([valid]);
        _notify();
      }
    } catch (e) {
      debugPrint('⚠️ Device contact sync error: $e');
    }

    // 3. Immediately trigger background upload to Live Server Database & Firebase Firestore
    try {
      FirebaseContactSyncService().syncContactToFirebase(valid);
    } catch (e) {
      debugPrint('⚠️ Firebase sync error: $e');
    }

    try {
      BackendSyncService().uploadContact(valid).catchError((_) => false);
    } catch (_) {}

    return valid;
  }

  Future<void> addScannedContact(ScannedContactModel scanned) async {
    await saveOrUpdateProfile(scanned);
  }

  // ---------------------------------------------
  // DELETE (Simultaneous 3-Tier: UI -> SQLite -> Device Phonebook -> Live Server)
  // ---------------------------------------------

  Future<void> deleteContact(String id, {ScannedContactModel? target}) async {
    _sqliteLoadSequence++;
    final contact = target ??
        _allContacts.firstWhere(
          (c) => c.id == id,
          orElse: () => ScannedContactModel(
            id: id,
            name: '',
            company: '',
            designation: '',
            phone: '',
            email: '',
            website: '',
            address: '',
            socialLinks: const [],
            createdAt: DateTime.now(),
          ),
        );

    final phone = contact.phone.trim();
    final name = contact.name.trim();
    final company = contact.company.trim();
    final targetId = id.trim();
    final rawId = targetId.replaceFirst('phone_', '').replaceFirst('matched_', '');
    final devContactId = contact.deviceContactId ?? (rawId.isNotEmpty ? rawId : null);

    // ── STEP 0: Write tombstone ─────────────────────────────────────────────────
    _deletingIds.add(targetId);
    if (rawId.isNotEmpty) {
      _deletingIds.add(rawId);
      _deletingIds.add('phone_$rawId');
      _deletingIds.add('matched_$rawId');
    }
    // Only tombstone exact ID variants — NEVER phone or email so other profiles remain safe!
    await SqliteDatabase.addPendingDeletion(targetId);
    if (rawId.isNotEmpty && rawId != targetId) {
      await SqliteDatabase.addPendingDeletion(rawId);
      await SqliteDatabase.addPendingDeletion('phone_$rawId');
      await SqliteDatabase.addPendingDeletion('matched_$rawId');
    }

    // ── STEP 1: Find ONLY profiles matching THIS specific ID, linked deviceContactId, or exact company match ───
    final Set<String> targetIdVariants = {targetId};
    if (rawId.isNotEmpty) {
      targetIdVariants.add(rawId);
      targetIdVariants.add('phone_$rawId');
      targetIdVariants.add('matched_$rawId');
    }
    if (devContactId != null && devContactId.isNotEmpty) {
      targetIdVariants.add(devContactId);
      targetIdVariants.add('phone_$devContactId');
      targetIdVariants.add('matched_$devContactId');
    }

    final toDelete = <ScannedContactModel>[];
    for (final c in _allContacts) {
      final cRawId = c.id.replaceFirst('phone_', '').replaceFirst('matched_', '');
      final bool isExactIdMatch = targetIdVariants.contains(c.id) ||
          (rawId.isNotEmpty && (c.id == rawId || cRawId == rawId));

      final bool isDevIdMatch = devContactId != null && devContactId.isNotEmpty &&
          (c.deviceContactId == devContactId || cRawId == devContactId);

      // Safe fallback when deviceContactId was not set: match only if phone AND company match!
      final bool isPhoneAndCompMatch = phone.isNotEmpty &&
          _phoneMatch(c.phone, phone) &&
          company.isNotEmpty && CompanyNormalizer.isSimilar(c.company, company) &&
          (name.isEmpty || c.name.isEmpty || c.name.trim().toLowerCase() == name.toLowerCase());

      if (isExactIdMatch || isDevIdMatch || isPhoneAndCompMatch) {
        toDelete.add(c);
      }
    }

    // ── STEP 2: Instant UI removal from _allContacts & notifyListeners ─────────
    final Set<String> removedIds = Set.from(targetIdVariants);
    for (final c in toDelete) {
      removedIds.add(c.id);
      _deletingIds.add(c.id);
    }

    _allContacts = _allContacts.where((c) => !removedIds.contains(c.id)).toList();
    _recomputeCounts();
    _persistHiveSnapshots();
    _applyFilters();
    _notify();

    // ── STEP 3: Remove from local SQLite database and Hive ──────────────────────
    for (final rid in removedIds) {
      await SqliteDatabase.deleteContact(rid);
      await HiveScanDatabase.deleteRecordAny(rid);
      FirebaseContactSyncService().deleteContactFromFirebase(rid);
    }
    await HiveScanDatabase.deleteMatchingRecords(
      id: targetId,
      deviceContactId: devContactId,
    );

    // ── STEP 4: Delete only this profile's corresponding Native Device Contact ──────────
    // Note: Do NOT delete by phone number alone, so other company/personal profiles sharing this phone are preserved!
    try {
      final bool isPhoneContact = contact.source == 'phone' || targetId.startsWith('phone_') || (devContactId != null && targetId == devContactId);
      if (isPhoneContact && devContactId != null && devContactId.isNotEmpty) {
        final bool otherProfileUsesDevIdOrPhone = _allContacts.any(
          (c) => !removedIds.contains(c.id) && (
            (c.deviceContactId != null && c.deviceContactId == devContactId) ||
            (phone.isNotEmpty && _phoneMatch(c.phone, phone))
          ),
        );
        if (!otherProfileUsesDevIdOrPhone) {
          await ContactSaverService.deleteDeviceContact(devContactId);
          debugPrint('📱 Contact $devContactId permanently deleted from native device address book.');
        } else {
          debugPrint('📱 Preserved native device contact $devContactId as another profile is linked to it.');
        }
      }
    } catch (e) {
      debugPrint('⚠️ Error deleting from device address book: $e');
    }

    // ── STEP 5: Delete from Live Server Database ───────────────────────────────
    try {
      await _repository.deleteContact(targetId);
      await SqliteDatabase.removePendingDeletion(targetId);
      if (rawId.isNotEmpty) {
        await SqliteDatabase.removePendingDeletion(rawId);
      }
      debugPrint('☁️ Contact $targetId permanently deleted from live server database.');
    } catch (e) {
      debugPrint('⚠️ Contact delete recorded in tombstone for background flush: $e');
    }

    // ── STEP 6: Delete from Firebase Firestore ───────────────────────────────
    for (final rid in removedIds) {
      FirebaseContactSyncService().deleteContactFromFirebase(rid);
    }

    // Done — remove from in-memory guard
    for (final rid in removedIds) {
      _deletingIds.remove(rid);
    }
  }

  /// Sync contacts deleted or modified in Google / Device address book in real-time across ALL tabs.
  /// Detects phone number removals from native contacts without deleting the whole profile (Requirement 9).
  Future<void> syncDeletedDeviceContacts(
    Set<String> validDeviceIds, {
    Set<String> validDevicePhones = const {},
    List<AppContact> currentDeviceContacts = const [],
  }) async {
    if (validDeviceIds.isEmpty && validDevicePhones.isEmpty) {
      return;
    }

    _sqliteLoadSequence++;
    bool changed = false;
    final List<ScannedContactModel> toRemove = [];

    // 1. Check for phone number changes on synced profiles (Requirement 9)
    if (currentDeviceContacts.isNotEmpty) {
      final dcMap = {for (final dc in currentDeviceContacts) dc.id: dc};
      for (int i = 0; i < _allContacts.length; i++) {
        final c = _allContacts[i];
        if (c.deviceContactId != null && dcMap.containsKey(c.deviceContactId)) {
          final dc = dcMap[c.deviceContactId]!;
          final devPhones = dc.phones.map((p) => p.number.trim()).where((p) => p.isNotEmpty).toList();
          if (devPhones.isNotEmpty) {
            final appPhones = [c.phone, if (c.alternativePhone != null) c.alternativePhone!, ...c.additionalPhones];
            bool diff = false;
            if (appPhones.length != devPhones.length) {
              diff = true;
            } else {
              for (final p in appPhones) {
                if (!devPhones.any((dp) => PhoneNormalizer.isSame(dp, p))) {
                  diff = true;
                  break;
                }
              }
            }
            if (diff) {
              final updated = c.copyWith(
                phone: devPhones.first,
                alternativePhone: devPhones.length > 1 ? devPhones[1] : null,
                clearAlternativePhone: devPhones.length <= 1,
                additionalPhones: devPhones.length > 2 ? devPhones.sublist(2) : const [],
                updatedAt: DateTime.now(),
              );
              _allContacts[i] = updated;
              await SqliteDatabase.saveContact(updated);
              await HiveScanDatabase.saveScannedRecord(updated);
              FirebaseContactSyncService().syncContactToFirebase(updated);
              changed = true;
            }
          }
        }
      }
    }

    for (int idx = 0; idx < _allContacts.length; idx++) {
      final c = _allContacts[idx];
      final rawId = c.id.replaceFirst('phone_', '').replaceFirst('matched_', '');

      // 1. If any profile has a linked native deviceContactId and that device contact was deleted:
      //    only delete phone/matched-derived entries; for genuine scans just unlink deviceContactId
      //    so scanned cards are never silently wiped on device sync or phone switch.
      final devId = c.deviceContactId?.trim() ?? '';
      final hasLinkedDevId = devId.isNotEmpty && !devId.startsWith('device_');
      final isLinkedDeviceDeleted = hasLinkedDevId && validDeviceIds.isNotEmpty && !validDeviceIds.contains(devId);

      // 2. Direct device ID deletion for phone-imported contacts
      final isDirectDeviceDeleted = (c.source == 'phone' || c.id.startsWith('phone_')) && rawId.isNotEmpty && validDeviceIds.isNotEmpty && !validDeviceIds.contains(rawId);

      if (isDirectDeviceDeleted) {
        toRemove.add(c);
      } else if (isLinkedDeviceDeleted) {
        if (isScannedContactRecord(c)) {
          final unlinked = c.copyWith(clearDeviceContactId: true, updatedAt: DateTime.now());
          _allContacts[idx] = unlinked;
          await SqliteDatabase.saveContact(unlinked);
          await HiveScanDatabase.saveScannedRecord(unlinked);
          changed = true;
        } else {
          toRemove.add(c);
        }
      }
    }

    if (toRemove.isNotEmpty) {
      final Set<String> toRemoveIds = toRemove.map((c) => c.id).toSet();
      _allContacts = _allContacts.where((item) => !toRemoveIds.contains(item.id)).toList();
      for (final c in toRemove) {
        await SqliteDatabase.deleteContact(c.id);
        await HiveScanDatabase.deleteRecordAny(c.id);
        await HiveScanDatabase.deleteMatchingRecords(
          id: c.id,
          deviceContactId: c.deviceContactId,
        );
        FirebaseContactSyncService().deleteContactFromFirebase(c.id);
        changed = true;
      }
    }

    if (changed) {
      _recomputeCounts();
      _persistHiveSnapshots();
      _applyFilters();
      _notify();
      debugPrint('⚡ [ContactViewModel] Processed device contact changes across SQLite, Hive, and memory.');
    }
  }


  // ---------------------------------------------
  // OFFLINE FLUSH (runs before every backend load)
  // ---------------------------------------------

  Future<void> _flushPendingDeletions() async {
    final tombstones = await SqliteDatabase.getPendingDeletionTombstonesAsync();
    for (final tomb in tombstones) {
      final id = tomb['id'] ?? '';
      final phone = tomb['phone'] ?? '';
      final email = tomb['email'] ?? '';
      try {
        await _repository.deleteContact(id, phone: phone.isNotEmpty ? phone : null, email: email.isNotEmpty ? email : null);
        await SqliteDatabase.removePendingDeletion(id);
        debugPrint('✅ Flushed pending deletion for contact $id (phone=$phone)');
      } catch (e) {
        final err = e.toString().toLowerCase();
        if (err.contains('404') || err.contains('not found')) {
          await SqliteDatabase.removePendingDeletion(id);
          debugPrint('✅ Pending deletion $id already gone from server, tombstone cleared.');
        } else {
          debugPrint('⚠️ Pending deletion flush failed for $id: $e (will retry next time)');
        }
      }
    }
  }

  // ---------------------------------------------
  // FAVOURITE
  // ---------------------------------------------

  Future<void> toggleFavorite(String id) async {
    final idx = _allContacts.indexWhere((c) => c.id == id);
    if (idx == -1) return;
    await setFavorite(id, !_allContacts[idx].isFavorite);
  }

  Future<void> setFavorite(String id, bool willBeFavorite) async {
    final idx = _allContacts.indexWhere((c) => c.id == id);
    if (idx == -1) return;
    final previous = _allContacts[idx];
    final updated = previous.copyWith(
      isFavorite: willBeFavorite,
      updatedAt: DateTime.now(),
    );
    _allContacts[idx] = updated;
    await SqliteDatabase.saveContact(updated);
    _recomputeCounts();
    _persistHiveSnapshots();
    _applyFilters();
    _notify();
    if (isScannedContactRecord(updated)) {
      unawaited(FirebaseContactSyncService().syncContactToFirebase(updated));
    }
    unawaited(_uploadFavoriteUpdateAndSyncGroup(updated, willBeFavorite));
  }

  Future<void> _uploadFavoriteUpdateAndSyncGroup(
    ScannedContactModel updated,
    bool willBeFavorite,
  ) async {
    var syncedContact = updated;
    if (isScannedContactRecord(updated)) {
      try {
        final res = await BackendSyncService().uploadContactDetails(updated);
        if (res['success'] == true) {
          final serverMap = res['data'] as Map<String, dynamic>?;
          final serverId = int.tryParse(serverMap?['id']?.toString() ?? '') ?? 0;
          if (serverId > 0 && updated.id != serverId.toString()) {
            syncedContact = await _adoptServerContactId(updated, serverId) ?? updated;
          } else {
            unawaited(SqliteDatabase.updateSyncStatus(updated.id, 'synced'));
          }
        }
      } catch (_) {}
    }

    final cid = int.tryParse(syncedContact.id);
    final devId = syncedContact.deviceContactId?.trim() ?? '';
    final p10 = PhoneNormalizer.last10(syncedContact.phone);
    final cleanEmail = syncedContact.email.trim().toLowerCase();

    if (willBeFavorite) {
      await BackendSyncService().syncMergedFavoritesToServer(
        addCardIds: {if (cid != null && cid > 0) cid},
        addDeviceIds: {if (devId.isNotEmpty) devId},
        addPhoneDigits: {if (p10.length >= 7) p10},
        addEmails: {if (cleanEmail.isNotEmpty) cleanEmail},
      );
    } else {
      final stillCardIds = <int>{};
      final stillDeviceIds = <String>{};
      final stillPhones = <String>{};
      final stillEmails = <String>{};
      for (final c in _allContacts) {
        if (!c.isFavorite) continue;
        final ocid = int.tryParse(c.id);
        if (ocid != null && ocid > 0) stillCardIds.add(ocid);
        if (c.deviceContactId != null && c.deviceContactId!.trim().isNotEmpty) {
          stillDeviceIds.add(c.deviceContactId!.trim());
        }
        final op10 = PhoneNormalizer.last10(c.phone);
        if (op10.length >= 7) stillPhones.add(op10);
        final oEmail = c.email.trim().toLowerCase();
        if (oEmail.isNotEmpty) stillEmails.add(oEmail);
      }
      await BackendSyncService().syncMergedFavoritesToServer(
        removeCardIds: {if (cid != null && cid > 0 && !stillCardIds.contains(cid)) cid},
        removeDeviceIds: {if (devId.isNotEmpty && !stillDeviceIds.contains(devId)) devId},
        removePhoneDigits: {if (p10.length >= 7 && !stillPhones.contains(p10)) p10},
        removeEmails: {if (cleanEmail.isNotEmpty && !stillEmails.contains(cleanEmail)) cleanEmail},
      );
    }
  }

  Future<ScannedContactModel?> _adoptServerContactId(
    ScannedContactModel localContact,
    int serverId,
  ) async {
    final oldId = localContact.id;
    final newId = serverId.toString();
    final updated = localContact.copyWith(id: newId, syncStatus: 'synced');

    if (oldId != newId) {
      await SqliteDatabase.deleteContact(oldId);
      await HiveScanDatabase.deleteRecordAny(oldId);
    }
    await SqliteDatabase.saveContact(updated);
    final idx = _allContacts.indexWhere((c) => c.id == oldId);
    if (idx != -1) {
      _allContacts[idx] = updated;
    } else {
      _mergeContacts([updated]);
    }
    _recomputeCounts();
    _persistHiveSnapshots();
    _applyFilters();
    _notify();
    return updated;
  }

  Future<void> _syncMissingLocalScansAndFavoritesToServer(
    List<ScannedContactModel> serverContacts,
    ({
      Set<String> deviceIds,
      Set<int> cardIds,
      Set<String> phoneDigits,
      Set<String> emails,
    })? remoteFavs,
  ) async {
    try {
      await BackendSyncService().syncPendingContacts();

      final serverIds = <String>{for (final s in serverContacts) s.id};
      final Map<String, ScannedContactModel> serverByPhone = {};
      final Map<String, ScannedContactModel> serverByEmail = {};
      for (final s in serverContacts) {
        final sp10 = PhoneNormalizer.last10(s.phone);
        if (sp10.length >= 7) serverByPhone[sp10] = s;
        final se = s.email.trim().toLowerCase();
        if (se.isNotEmpty) serverByEmail[se] = s;
      }

      final addCardIds = <int>{};
      final addDeviceIds = <String>{};
      final addPhones = <String>{};
      final addEmails = <String>{};

      for (final local in List<ScannedContactModel>.from(_allContacts)) {
        if (!isScannedContactRecord(local)) continue;
        final lp10 = PhoneNormalizer.last10(local.phone);
        final le = local.email.trim().toLowerCase();
        final serverMatch = serverIds.contains(local.id)
            ? serverContacts.firstWhere((s) => s.id == local.id)
            : (lp10.length >= 7 && serverByPhone.containsKey(lp10)
                ? serverByPhone[lp10]
                : (le.isNotEmpty ? serverByEmail[le] : null));

        final bool missingOnServer = serverMatch == null;
        final bool favoriteOutOfSync = serverMatch != null && local.isFavorite && !serverMatch.isFavorite;
        final bool needsServerId = local.id.startsWith('scan_');

        ScannedContactModel effective = local;
        if (missingOnServer || favoriteOutOfSync || local.syncStatus == 'pending' || needsServerId) {
          final targetToUpload = (serverMatch != null && int.tryParse(serverMatch.id) != null)
              ? local.copyWith(id: serverMatch.id)
              : local;
          final res = await BackendSyncService().uploadContactDetails(targetToUpload);
          if (res['success'] == true) {
            final serverMap = res['data'] as Map<String, dynamic>?;
            final serverId = int.tryParse(serverMap?['id']?.toString() ?? '') ?? 0;
            if (serverId > 0) {
              effective = await _adoptServerContactId(local, serverId) ?? targetToUpload;
            } else {
              await SqliteDatabase.updateSyncStatus(local.id, 'synced');
            }
          }
        }

        if (effective.isFavorite) {
          final cid = int.tryParse(effective.id);
          if (cid != null && cid > 0 && !(remoteFavs?.cardIds.contains(cid) ?? false)) {
            addCardIds.add(cid);
          }
          final devId = effective.deviceContactId?.trim() ?? '';
          if (devId.isNotEmpty && !(remoteFavs?.deviceIds.contains(devId) ?? false)) {
            addDeviceIds.add(devId);
          }
          final ep10 = PhoneNormalizer.last10(effective.phone);
          if (ep10.length >= 7 && !(remoteFavs?.phoneDigits.contains(ep10) ?? false)) {
            addPhones.add(ep10);
          }
          final ee = effective.email.trim().toLowerCase();
          if (ee.isNotEmpty && !(remoteFavs?.emails.contains(ee) ?? false)) {
            addEmails.add(ee);
          }
        }
      }

      if (addCardIds.isNotEmpty ||
          addDeviceIds.isNotEmpty ||
          addPhones.isNotEmpty ||
          addEmails.isNotEmpty) {
        await BackendSyncService().syncMergedFavoritesToServer(
          addCardIds: addCardIds,
          addDeviceIds: addDeviceIds,
          addPhoneDigits: addPhones,
          addEmails: addEmails,
        );
      }

      if (scannedContactsCount > 0) {
        unawaited(
          BackendSyncService().syncScanCountToServer(lifetimeScanCount).catchError((_) => false),
        );
      }
    } catch (e) {
      debugPrint('⚠️ Retroactive scan/favorite sync skipped: $e');
    }
  }

  /// Saves a newly scanned or edited contact directly to SQLite + Hive and updates state
  Future<void> saveScannedContact(ScannedContactModel contact) async {
    await SqliteDatabase.saveContact(contact);
    await HiveScanDatabase.saveScannedRecord(contact);
    if (contact.isSmartCardUser) {
      await HiveScanDatabase.saveSmartCardRecord(contact);
    }
    await _loadSqliteContacts();
    _recomputeCounts();
    _persistHiveSnapshots();
    _applyFilters();
    _notify();
    FirebaseContactSyncService().syncContactToFirebase(contact);
    BackendSyncService().uploadContactDetails(contact).then((res) async {
      if (res['success'] == true) {
        final serverMap = res['data'] as Map<String, dynamic>?;
        final serverId = int.tryParse(serverMap?['id']?.toString() ?? '') ?? 0;
        if (serverId > 0) {
          await _adoptServerContactId(contact, serverId);
        } else {
          await SqliteDatabase.updateSyncStatus(contact.id, 'synced');
        }
      }
    }).catchError((_) {});
  }

  /// Toggle or set a phone contact's Smart Card membership
  Future<bool> toggleSmartCardMembership(AppContact appContact, {bool? setMembership}) async {
    final cleanPhones = appContact.phones
        .map((p) => p.number.replaceAll(RegExp(r'\D'), ''))
        .where((p) => p.isNotEmpty)
        .toList();

    int existingIdx = -1;
    for (int i = 0; i < _allContacts.length; i++) {
      final c = _allContacts[i];
      if (c.deviceContactId == appContact.id && appContact.id.isNotEmpty) {
        existingIdx = i;
        break;
      }
      final cPhone = c.phone.replaceAll(RegExp(r'\D'), '');
      final c10 = cPhone.length >= 10 ? cPhone.substring(cPhone.length - 10) : cPhone;
      for (final p in cleanPhones) {
        final p10 = p.length >= 10 ? p.substring(p.length - 10) : p;
        if (p10.length >= 7 && c10.length >= 7 && (p10 == c10 || p.endsWith(c10) || cPhone.endsWith(p10))) {
          existingIdx = i;
          break;
        }
      }
      if (existingIdx != -1) break;
    }

    final bool currentlyIsSmart = existingIdx != -1 && _allContacts[existingIdx].isSmartCardUser;
    final bool targetMembership = setMembership ?? !currentlyIsSmart;

    if (targetMembership) {
      // Add as Smart Card user
      ScannedContactModel model;
      if (existingIdx != -1) {
        model = _allContacts[existingIdx].copyWith(
          isMatched: true,
          source: 'smart_card',
          deviceContactId: appContact.id.isNotEmpty ? appContact.id : _allContacts[existingIdx].deviceContactId,
          name: appContact.displayName.isNotEmpty ? appContact.displayName : _allContacts[existingIdx].name,
          phone: appContact.primaryPhone.isNotEmpty ? appContact.primaryPhone : _allContacts[existingIdx].phone,
          company: (appContact.company != null && appContact.company!.isNotEmpty)
              ? appContact.company
              : _allContacts[existingIdx].company,
          designation: (appContact.jobTitle != null && appContact.jobTitle!.isNotEmpty)
              ? appContact.jobTitle
              : _allContacts[existingIdx].designation,
          email: appContact.primaryEmail.isNotEmpty ? appContact.primaryEmail : _allContacts[existingIdx].email,
        );
        _allContacts[existingIdx] = model;
      } else {
        final stableId = 'smart_${appContact.id.isNotEmpty ? appContact.id : appContact.primaryPhone.replaceAll(RegExp(r'\D'), '')}';
        model = ScannedContactModel(
          id: stableId,
          deviceContactId: appContact.id,
          name: appContact.displayName.isNotEmpty ? appContact.displayName : 'Contact',
          company: appContact.company ?? '',
          designation: appContact.jobTitle ?? '',
          phone: appContact.primaryPhone,
          alternativePhone: appContact.phones.length > 1 ? appContact.phones[1].number : null,
          additionalPhones: appContact.phones.length > 2
              ? appContact.phones.skip(2).map((p) => p.number).toList()
              : const [],
          email: appContact.primaryEmail,
          website: appContact.primaryWebsite,
          address: appContact.primaryAddress,
          socialLinks: const [],
          source: 'smart_card',
          isMatched: true,
          createdAt: DateTime.now(),
        );
        _allContacts.insert(0, model);
      }

      await SqliteDatabase.saveContact(model);
      await HiveScanDatabase.saveSmartCardRecord(model);
    } else {
      // Unselect: remove Smart Card membership without deleting phone contact
      if (existingIdx != -1) {
        final current = _allContacts[existingIdx];
        await HiveScanDatabase.deleteSmartCardRecord(current.id);

        if (current.source == 'smart_card' || current.id.startsWith('smart_')) {
          final updated = current.copyWith(
            isMatched: false,
            source: 'phone',
            clearCardUrl: true,
            clearMatchedUserId: true,
          );
          _allContacts[existingIdx] = updated;
          await SqliteDatabase.saveContact(updated);
        } else {
          final updated = current.copyWith(
            isMatched: false,
            clearCardUrl: true,
            clearMatchedUserId: true,
          );
          _allContacts[existingIdx] = updated;
          await SqliteDatabase.saveContact(updated);
        }
      }
    }

    _recomputeCounts();
    _persistHiveSnapshots();
    _applyFilters();
    _notify();
    return targetMembership;
  }


  // ---------------------------------------------
  // PHONE BOOK IMPORT
  // ---------------------------------------------

  Future<void> importPhoneContacts({bool force = false}) async {
    _isRefreshing = true;
    _notify();
    try {
      await ContactImportService.importPhoneContacts(
        _allContacts,
        batchSize: 50,
        onTotalCountDiscovered: (totalCount) {
          debugPrint('📱 Discovered $totalCount total contacts in device phonebook.');
          _notify();
        },
        onBatchLoaded: (batch) async {
          if (batch.isNotEmpty) {
            await SqliteDatabase.saveContacts(batch);
            _mergeContacts(batch);
            _applyFilters();
            _notify();
          }
        },
      );
      await matchPhoneContactsWithServer(force: force);
    } catch (e) {
      debugPrint('Error importing phone contacts: $e');
    } finally {
      _isRefreshing = false;
      _loadSqliteContacts();
      _notify();
    }
  }

  // ---------------------------------------------
  // EXPORT
  // ---------------------------------------------

  Future<void> exportVcf() => ExportService.exportAsVcf(_filteredContacts);
  Future<void> exportCsv() => ExportService.exportAsCsv(_filteredContacts);

  // ---------------------------------------------
  // BACKGROUND SYNC (pending uploads)
  // ---------------------------------------------

  Future<void> syncContactsToApi() async {
    _isRefreshing = true;
    _notify();
    try {
      await _flushPendingDeletions();

      final pending = _allContacts
          .where((c) => c.syncStatus == 'pending' && c.source != 'phone')
          .toList();

      final synced = <ScannedContactModel>[];
      for (final contact in pending) {
        try {
          await _repository.saveContact({
            'name': contact.name,
            'phone': contact.phone,
            'email': contact.email,
            'company': contact.company,
            'designation': contact.designation,
            'address': contact.address,
            'website': contact.website,
          });
          final idx = _allContacts.indexWhere((c) => c.id == contact.id);
          if (idx != -1) {
            _allContacts[idx] = _allContacts[idx].copyWith(syncStatus: 'synced');
            synced.add(_allContacts[idx]);
          }
        } catch (e) {
          debugPrint('Sync failed for ${contact.name}: $e');
        }
      }
      if (synced.isNotEmpty) await SqliteDatabase.saveContacts(synced);
      _applyFilters();
    } catch (e) {
      debugPrint('Error during background sync: $e');
    } finally {
      _isRefreshing = false;
      _notify();
    }
  }
}


final contactViewModelProvider =
    NotifierProvider<ContactViewModel, ContactState>(ContactViewModel.new);
