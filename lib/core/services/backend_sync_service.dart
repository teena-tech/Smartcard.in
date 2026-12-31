import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:smartcard_flutter/core/services/dio_client.dart';
import 'package:smartcard_flutter/core/database/sqlite_database.dart';
import 'package:smartcard_flutter/features/contacts_screen/data/models/scanned_contact_model.dart';
import 'package:smartcard_flutter/core/services/api_config.dart';

class BackendSyncService {
  static final BackendSyncService _instance = BackendSyncService._internal();
  factory BackendSyncService() => _instance;

  final Dio _dio = DioClient().dio;
  bool _isSyncing = false;

  BackendSyncService._internal();

  /// Starts listening to connectivity changes to trigger automatic syncs.
  void initConnectivityListener() {
    Connectivity().onConnectivityChanged.listen((
      List<ConnectivityResult> results,
    ) {
      if (results.isNotEmpty && results.first != ConnectivityResult.none) {
        syncPendingContacts();
      }
    });
  }

  /// Syncs all locally queued contacts that are in 'pending' status.
  Future<void> syncPendingContacts() async {
    if (_isSyncing) return;

    final pending = await SqliteDatabase.getPendingContactsAsync();
    if (pending.isEmpty) {
      debugPrint('📬 Offline sync queue is empty. Nothing to sync.');
      return;
    }

    _isSyncing = true;
    debugPrint(
      '🔄 Found ${pending.length} pending contacts in sync queue. Syncing now...',
    );

    for (var contact in pending) {
      try {
        final success = await uploadContact(contact);
        if (success) {
          await SqliteDatabase.updateSyncStatus(contact.id, 'synced');
        }
      } catch (e) {
        debugPrint('🚨 Failed to sync contact ${contact.name}: $e');
        // Stop current sync batch, retry on next network change or manual trigger
        break;
      }
    }

    _isSyncing = false;
  }

  /// Uploads a single scanned contact to the backend REST API.
  ///
  /// Throws an [Exception] with a human-readable message on failure so the
  /// caller can surface it to the user (replacing the generic "Unknown API
  /// error" text that appeared previously).
  Future<bool> uploadContact(ScannedContactModel contact) async {
    try {
      // ── Resolve user_id from secure storage (with SharedPreferences fallback) ─
      const storage = FlutterSecureStorage();
      String? userId = await storage.read(key: 'user_id');
      if (userId == null || userId.isEmpty) {
        try {
          final prefs = await SharedPreferences.getInstance();
          userId = prefs.getString('user_id');
        } catch (_) {}
      }
      debugPrint('📤 BackendSync: resolved userId=$userId');

      final payload = _buildContactPayload(contact, userId);

      debugPrint(
        '📤 BackendSync: POST ${ApiConfig.qrContacts} | payload keys: ${payload.keys.join(', ')}',
      );

      final response = await _dio.post(
        ApiConfig.qrContacts,
        data: payload,
        options: Options(headers: {'x-background-sync': 'true'}),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        if (response.data is Map) {
          await _persistServerLifetimeScanCount((response.data as Map)['lifetime_scan_count']);
        }
        debugPrint('☁️ Successfully synced contact: ${contact.name}');
        return true;
      }

      debugPrint(
        '⚠️ Unexpected status code: ${response.statusCode} for contact: ${contact.name}',
      );
      return false;
    } on DioException catch (e) {
      // ── Extract meaningful server-side error message ─────────────────────
      String serverMessage;
      try {
        final data = e.response?.data;
        if (data is Map) {
          serverMessage = data['message']?.toString()
              ?? data['error']?.toString()
              ?? data['detail']?.toString()
              ?? 'Server error (${e.response?.statusCode})';
        } else if (data is String && data.isNotEmpty) {
          // Some backends return plain text errors
          serverMessage = data.length > 200 ? '${data.substring(0, 200)}...' : data;
        } else {
          serverMessage = e.message ?? 'Server error (${e.response?.statusCode})';
        }
      } catch (_) {
        serverMessage = e.message ?? 'Unknown server error';
      }
      debugPrint('🚨 BackendSync DioError: $serverMessage');
      throw Exception(serverMessage);
    } catch (e) {
      debugPrint('🚨 BackendSync unexpected error: $e');
      rethrow;
    }
  }

  /// Uploads contact details and returns duplicate/update status.
  Future<Map<String, dynamic>> uploadContactDetails(ScannedContactModel contact) async {
    try {
      const storage = FlutterSecureStorage();
      String? userId = await storage.read(key: 'user_id');
      if (userId == null || userId.isEmpty) {
        try {
          final prefs = await SharedPreferences.getInstance();
          userId = prefs.getString('user_id');
        } catch (_) {}
      }

      final payload = _buildContactPayload(contact, userId);

      final response = await _dio.post(
        ApiConfig.qrContacts,
        data: payload,
      );

      final data = response.data is Map ? response.data as Map<String, dynamic> : <String, dynamic>{};
      await _persistServerLifetimeScanCount(data['lifetime_scan_count']);
      final bool alreadySaved = data['already_saved'] == true;
      final String message = data['message']?.toString() ??
          (alreadySaved ? 'Contact already exists — updated with latest details!' : 'Contact saved successfully!');

      return {
        'success': true,
        'already_saved': alreadySaved,
        'message': message,
        if (data['data'] is Map) 'data': Map<String, dynamic>.from(data['data'] as Map),
        if (data['lifetime_scan_count'] != null) 'lifetime_scan_count': data['lifetime_scan_count'],
      };
    } catch (e) {
      return {
        'success': false,
        'already_saved': false,
        'message': e.toString().replaceAll('Exception: ', ''),
      };
    }
  }

  Map<String, dynamic> _buildContactPayload(ScannedContactModel contact, String? userId) {
    return <String, dynamic>{
      if (userId != null && userId.isNotEmpty) 'user_id': userId,
      'name': contact.name,
      'company': contact.company,
      'company_name': contact.company,
      'designation': contact.designation,
      'phone': contact.phone,
      'alternative_phone': contact.alternativePhone ?? '',
      if (contact.additionalPhones.isNotEmpty) 'additional_phones': contact.additionalPhones,
      'landline': contact.landline ?? '',
      'whatsapp': contact.whatsApp ?? '',
      'email': contact.email,
      'website': contact.website,
      'address': contact.address,
      'pin_code': contact.pinCode ?? '',
      'social_links': contact.socialLinks.join(','),
      'profile_image': contact.profileImage ?? contact.imagePath ?? '',
      'image_path': contact.imagePath ?? contact.profileImage ?? '',
      'company_logo': contact.companyLogo ?? '',
      'district': contact.district ?? '',
      'state_name': contact.stateName ?? '',
      'gender': contact.gender ?? '',
      'is_favorite': contact.isFavorite ? 1 : 0,
      'source': (contact.source != null && contact.source!.trim().isNotEmpty)
          ? contact.source!.trim()
          : 'scanned',
      if (contact.deviceContactId != null && contact.deviceContactId!.trim().isNotEmpty)
        'device_contact_id': contact.deviceContactId!.trim(),
      'is_matched': contact.isMatched,
      if (contact.matchedUserId != null && contact.matchedUserId!.trim().isNotEmpty)
        'matched_user_id': contact.matchedUserId!.trim(),
      if (contact.cardUrl != null && contact.cardUrl!.trim().isNotEmpty)
        'card_url': contact.cardUrl!.trim(),
      'scan_date_time': contact.createdAt.toIso8601String(),
      'created_at': contact.createdAt.toIso8601String(),
    };
  }

  /// Keeps local last/lifetime scan count monotonic: MAX(local, server).
  Future<void> _persistServerLifetimeScanCount(dynamic rawCount) async {
    final serverCount = int.tryParse(rawCount?.toString() ?? '');
    if (serverCount == null || serverCount <= 0) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final localCount = prefs.getInt('stats_lifetime_scan_count') ?? 0;
      final best = serverCount > localCount ? serverCount : localCount;
      await prefs.setInt('stats_lifetime_scan_count', best);
      await prefs.setInt('stats_scanned_cards', best);
      const storage = FlutterSecureStorage();
      await storage.write(key: 'stats_lifetime_scan_count', value: best.toString());
      await storage.write(key: 'stats_scanned_cards', value: best.toString());
    } catch (_) {}
  }

  /// Pushes the monotonic lifetime/last scan count to the server database.
  Future<bool> syncScanCountToServer(int count) async {
    if (count <= 0) return false;
    try {
      const storage = FlutterSecureStorage();
      String? userId = await storage.read(key: 'user_id');
      if (userId == null || userId.isEmpty) {
        try {
          final prefs = await SharedPreferences.getInstance();
          userId = prefs.getString('user_id');
        } catch (_) {}
      }
      if (userId == null || userId.trim().isEmpty) return false;

      final response = await _dio.put(
        ApiConfig.userProfile(userId.trim()),
        data: {'contact_scans': count},
        options: Options(headers: {'x-background-sync': 'true'}),
      );
      return response.statusCode == 200 || response.statusCode == 201;
    } catch (e) {
      debugPrint('⚠️ Scan count server sync failed (non-fatal): $e');
      return false;
    }
  }

  /// Fetches server-side lifetime/last scan count and merges MAX(local, server).
  Future<int> fetchLifetimeScanCount() async {
    try {
      final response = await _dio.get(
        ApiConfig.dashboardLanding,
        options: Options(headers: {'x-background-sync': 'true'}),
      );
      if (response.statusCode == 200 && response.data is Map) {
        final root = response.data as Map;
        final stats = (root['data'] is Map ? (root['data'] as Map)['stats'] : null) as Map?;
        if (stats != null) {
          final rawLifetime = stats['lifetime_scan_count'] ?? stats['scanned_contacts'];
          final serverCount = int.tryParse(rawLifetime?.toString() ?? '') ?? 0;
          if (serverCount > 0) {
            await _persistServerLifetimeScanCount(serverCount);
          }
          return serverCount;
        }
      }
    } catch (e) {
      debugPrint('⚠️ Lifetime scan count fetch failed (non-fatal): $e');
    }
    return 0;
  }

  /// Syncs privacy-safe contact groups (group names + contact IDs ONLY, no phonebook PII).
  Future<bool> syncContactGroups(List<Map<String, dynamic>> groups) async {
    if (groups.isEmpty) return true;
    try {
      final response = await _dio.post(
        ApiConfig.contactGroupsSync,
        data: {'groups': groups},
        options: Options(headers: {'x-background-sync': 'true'}),
      );
      return response.statusCode == 200 || response.statusCode == 201;
    } catch (e) {
      debugPrint('⚠️ Contact groups sync failed (non-fatal): $e');
      return false;
    }
  }

  /// Fetches saved contact groups (group names + contact IDs ONLY) from server.
  Future<List<Map<String, dynamic>>> fetchContactGroups() async {
    try {
      final response = await _dio.get(
        ApiConfig.contactGroups,
        options: Options(headers: {'x-background-sync': 'true'}),
      );
      if (response.statusCode == 200 && response.data is Map) {
        final rawList = (response.data as Map)['data'];
        if (rawList is List) {
          return rawList
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList();
        }
      }
    } catch (e) {
      debugPrint('⚠️ Contact groups fetch failed (non-fatal): $e');
    }
    return [];
  }

  static const String favoritesSyncGroupId = '__app_favorites__';

  Future<void> _favSyncChain = Future.value();
  ({
    Set<String> deviceIds,
    Set<int> cardIds,
    Set<String> phoneDigits,
    Set<String> emails,
  })? _cachedFavoritesSnapshot;

  Future<T> _enqueueFavSync<T>(Future<T> Function() action) {
    final completer = _favSyncChain.then((_) => action(), onError: (_) => action());
    _favSyncChain = completer.then((_) {}, onError: (_) {});
    return completer;
  }

  /// Merges device-contact favorites without wiping card_contact favorites or vice versa.
  Future<bool> syncMergedFavoritesToServer({
    Set<String> addDeviceIds = const {},
    Set<String> removeDeviceIds = const {},
    Set<int> addCardIds = const {},
    Set<int> removeCardIds = const {},
    Set<String> addPhoneDigits = const {},
    Set<String> removePhoneDigits = const {},
    Set<String> addEmails = const {},
    Set<String> removeEmails = const {},
  }) {
    return _enqueueFavSync<bool>(() async {
      _cachedFavoritesSnapshot ??= await fetchFavoritesFromServer();
      final base = _cachedFavoritesSnapshot;

      final deviceIds = <String>{
        ...?base?.deviceIds,
        ...addDeviceIds.map((e) => e.trim()).where((e) => e.isNotEmpty),
      }..removeAll(removeDeviceIds.map((e) => e.trim()).where((e) => e.isNotEmpty));

      final cardIds = <int>{
        ...?base?.cardIds,
        ...addCardIds.where((id) => id > 0),
      }..removeAll(removeCardIds);

      final phoneDigits = <String>{
        ...?base?.phoneDigits,
        ...addPhoneDigits.map((p) => p.trim()).where((p) => p.length >= 7),
      }..removeAll(removePhoneDigits.map((p) => p.trim()));

      final emails = <String>{
        ...?base?.emails,
        ...addEmails.map((e) => e.trim().toLowerCase()).where((e) => e.isNotEmpty),
      }..removeAll(removeEmails.map((e) => e.trim().toLowerCase()));

      _cachedFavoritesSnapshot = (
        deviceIds: Set<String>.from(deviceIds),
        cardIds: Set<int>.from(cardIds),
        phoneDigits: Set<String>.from(phoneDigits),
        emails: Set<String>.from(emails),
      );

      final encodedEntries = <String>[
        ...deviceIds,
        ...phoneDigits.map((p) => 'p:$p'),
        ...emails.map((e) => 'e:$e'),
      ];

      return syncContactGroups([
        {
          'local_group_id': favoritesSyncGroupId,
          'name': favoritesSyncGroupId,
          'authoritative': true,
          'device_contact_ids': encodedEntries,
          'card_contact_ids': cardIds.toList(),
        }
      ]);
    });
  }

  /// Syncs starred favorites (device IDs, card IDs, normalized phone digits, emails)
  /// to the server so Favorites survive app uninstall and reinstall.
  Future<bool> syncFavoritesToServer({
    required Set<String> deviceIds,
    required Set<int> cardIds,
    required Set<String> phoneDigits,
    required Set<String> emails,
  }) async {
    final cleanDeviceIds = deviceIds.map((e) => e.trim()).where((e) => e.isNotEmpty).toSet();
    final cleanCardIds = cardIds.where((id) => id > 0).toSet();
    final cleanPhones = phoneDigits.map((p) => p.trim()).where((p) => p.length >= 7).toSet();
    final cleanEmails = emails.map((e) => e.trim().toLowerCase()).where((e) => e.isNotEmpty).toSet();

    _cachedFavoritesSnapshot = (
      deviceIds: cleanDeviceIds,
      cardIds: cleanCardIds,
      phoneDigits: cleanPhones,
      emails: cleanEmails,
    );

    final encodedEntries = <String>[
      ...cleanDeviceIds,
      ...cleanPhones.map((p) => 'p:$p'),
      ...cleanEmails.map((e) => 'e:$e'),
    ];
    return syncContactGroups([
      {
        'local_group_id': favoritesSyncGroupId,
        'name': favoritesSyncGroupId,
        'authoritative': true,
        'device_contact_ids': encodedEntries,
        'card_contact_ids': cleanCardIds.toList(),
      }
    ]);
  }

  /// Restores starred favorites from the server after reinstall / new device.
  Future<({
    Set<String> deviceIds,
    Set<int> cardIds,
    Set<String> phoneDigits,
    Set<String> emails,
  })?> fetchFavoritesFromServer() async {
    try {
      final groups = await fetchContactGroups();
      for (final g in groups) {
        final localId = g['local_group_id']?.toString().trim() ?? '';
        if (localId != favoritesSyncGroupId) continue;

        final deviceIds = <String>{};
        final cardIds = <int>{};
        final phoneDigits = <String>{};
        final emails = <String>{};

        if (g['device_contact_ids'] is List) {
          for (final raw in (g['device_contact_ids'] as List)) {
            final s = raw?.toString().trim() ?? '';
            if (s.isEmpty) continue;
            if (s.startsWith('p:')) {
              final p = s.substring(2).trim();
              if (p.length >= 7) phoneDigits.add(p);
            } else if (s.startsWith('e:')) {
              final e = s.substring(2).trim().toLowerCase();
              if (e.isNotEmpty) emails.add(e);
            } else {
              deviceIds.add(s);
            }
          }
        }
        if (g['card_contact_ids'] is List) {
          for (final raw in (g['card_contact_ids'] as List)) {
            final cid = int.tryParse(raw?.toString().trim() ?? '');
            if (cid != null && cid > 0) cardIds.add(cid);
          }
        }
        final result = (
          deviceIds: deviceIds,
          cardIds: cardIds,
          phoneDigits: phoneDigits,
          emails: emails,
        );
        _cachedFavoritesSnapshot = result;
        return result;
      }
    } catch (e) {
      debugPrint('⚠️ Favorites fetch failed (non-fatal): $e');
    }
    return null;
  }

  /// Deletes a contact group definition from server (never touches device contacts).
  Future<bool> deleteContactGroupOnServer(String localGroupId) async {
    if (localGroupId.trim().isEmpty) return false;
    try {
      final response = await _dio.delete(
        ApiConfig.deleteContactGroup(localGroupId.trim()),
        options: Options(headers: {'x-background-sync': 'true'}),
      );
      return response.statusCode == 200 || response.statusCode == 204;
    } catch (e) {
      debugPrint('⚠️ Contact group delete sync failed (non-fatal): $e');
      return false;
    }
  }
}
