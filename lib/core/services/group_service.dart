import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_contacts/flutter_contacts.dart' as fc;
import 'package:smartcard_flutter/core/services/backend_sync_service.dart';
import 'package:smartcard_flutter/core/services/group_storage.dart';

class GroupService {
  final GroupStorage _storage = GroupStorage();
  static bool _didInitialServerRestore = false;
  static Future<void>? _initialRestoreFuture;

  /// Syncs a single group's privacy-safe IDs (device_contact_ids + card_contact_ids) to server.
  Future<void> _syncGroupToServer(String groupId, String groupName) async {
    if (groupId.trim().isEmpty || groupName.trim().isEmpty) return;
    await _storage.init();
    final ids = _storage.getContactIdsForGroup(groupId).toList();
    final deviceIds = <String>[];
    final cardIds = <int>[];
    for (final rawId in ids) {
      if (rawId.startsWith('card_')) {
        final parsed = int.tryParse(rawId.substring(5));
        if (parsed != null && parsed > 0) cardIds.add(parsed);
      } else {
        deviceIds.add(rawId);
      }
    }
    await BackendSyncService().syncContactGroups([
      {
        'local_group_id': groupId,
        'name': groupName,
        'device_contact_ids': deviceIds,
        'card_contact_ids': cardIds,
      }
    ]);
  }

  /// Syncs all local groups (IDs only, no personal info) to the server database.
  Future<void> syncAllGroupsToServer(List<fc.Group> groups) async {
    if (groups.isEmpty) return;
    await _storage.init();
    final payload = <Map<String, dynamic>>[];
    for (final g in groups) {
      final gid = (g.id ?? '').trim();
      if (gid.isEmpty) continue;
      final ids = _storage.getContactIdsForGroup(gid).toList();
      final deviceIds = <String>[];
      final cardIds = <int>[];
      for (final rawId in ids) {
        if (rawId.startsWith('card_')) {
          final parsed = int.tryParse(rawId.substring(5));
          if (parsed != null && parsed > 0) cardIds.add(parsed);
        } else {
          deviceIds.add(rawId);
        }
      }
      payload.add({
        'local_group_id': gid,
        'name': g.name,
        'device_contact_ids': deviceIds,
        'card_contact_ids': cardIds,
      });
    }
    await BackendSyncService().syncContactGroups(payload);
  }

  /// Restores saved group -> contact ID mappings from server (useful after reinstall/new device).
  Future<void> restoreGroupsFromServer() async {
    await _storage.init();
    final remoteGroups = await BackendSyncService().fetchContactGroups();
    for (final g in remoteGroups) {
      final localId = g['local_group_id']?.toString().trim() ?? '';
      if (localId.isEmpty || localId == BackendSyncService.favoritesSyncGroupId) {
        continue;
      }
      final restoredIds = <String>[];
      if (g['device_contact_ids'] is List) {
        for (final did in (g['device_contact_ids'] as List)) {
          final s = did?.toString().trim() ?? '';
          if (s.isNotEmpty) restoredIds.add(s);
        }
      }
      if (g['card_contact_ids'] is List) {
        for (final cid in (g['card_contact_ids'] as List)) {
          final s = cid?.toString().trim() ?? '';
          if (s.isNotEmpty) restoredIds.add('card_$s');
        }
      }
      if (restoredIds.isNotEmpty) {
        await _storage.addContactsToGroup(localId, restoredIds);
      }
    }
  }

  /// Fetch all contact groups directly from Android Contacts Provider
  Future<List<fc.Group>> getAllGroups({bool withContactCount = true}) async {
    await _storage.init();
    if (!_didInitialServerRestore) {
      _didInitialServerRestore = true;
      _initialRestoreFuture = restoreGroupsFromServer();
    }
    try {
      if (_initialRestoreFuture != null) {
        try {
          await _initialRestoreFuture;
        } catch (_) {}
      }
      final groups = await fc.FlutterContacts.groups.getAll(
        withContactCount: withContactCount,
      );
      // Sort alphabetically by group name
      groups.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      unawaited(syncAllGroupsToServer(groups));
      return groups;
    } catch (e) {
      debugPrint('Error fetching contact groups from native API: $e');
      return [];
    }
  }

  /// Create a new contact group (e.g., "Family", "Office", "Friends", "Work")
  Future<fc.Group?> createGroup(String name) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) return null;

    try {
      final created = await fc.FlutterContacts.groups.create(trimmedName);
      final createdId = (created.id ?? '').trim();
      if (createdId.isNotEmpty) {
        unawaited(_syncGroupToServer(createdId, created.name));
      }
      return created;
    } catch (e) {
      debugPrint('Error creating contact group "$name": $e');
      return null;
    }
  }

  /// Rename an existing contact group
  Future<bool> updateGroup(String groupId, String newName) async {
    final trimmedName = newName.trim();
    if (groupId.isEmpty || trimmedName.isEmpty) return false;

    try {
      final group = fc.Group(id: groupId, name: trimmedName);
      await fc.FlutterContacts.groups.update(group);
      unawaited(_syncGroupToServer(groupId, trimmedName));
      return true;
    } catch (e) {
      debugPrint('Error updating group "$groupId": $e');
      return false;
    }
  }

  /// Delete a contact group.
  /// NOTE: This only deletes the group definition; member contacts are NOT deleted from the device.
  Future<bool> deleteGroup(String groupId) async {
    if (groupId.isEmpty) return false;

    await _storage.deleteGroup(groupId);
    unawaited(BackendSyncService().deleteContactGroupOnServer(groupId));

    try {
      await fc.FlutterContacts.groups.delete(groupId);
      return true;
    } catch (e) {
      debugPrint('Error deleting group "$groupId": $e');
      return true; // Still true since local storage cleaned it up
    }
  }

  /// Add one or more contacts to a specific group
  Future<bool> addContactsToGroup({
    required String groupId,
    required List<String> contactIds,
  }) async {
    if (groupId.isEmpty || contactIds.isEmpty) return false;

    // 1. Store in reliable persistent storage
    await _storage.addContactsToGroup(groupId, contactIds);

    // 2. Also invoke native Android OS Contacts API
    try {
      await fc.FlutterContacts.groups.addContacts(
        groupId: groupId,
        contactIds: contactIds,
      );
    } catch (e) {
      debugPrint('Native group addContacts error (non-fatal, stored locally): $e');
    }
    unawaited(getAllGroups(withContactCount: false).then(syncAllGroupsToServer));
    return true;
  }

  /// Remove one or more contacts from a specific group
  Future<bool> removeContactsFromGroup({
    required String groupId,
    required List<String> contactIds,
  }) async {
    if (groupId.isEmpty || contactIds.isEmpty) return false;

    // 1. Remove from persistent storage
    await _storage.removeContactsFromGroup(groupId, contactIds);

    // 2. Also invoke native Android OS Contacts API
    try {
      await fc.FlutterContacts.groups.removeContacts(
        groupId: groupId,
        contactIds: contactIds,
      );
    } catch (e) {
      debugPrint('Native group removeContacts error (non-fatal, stored locally): $e');
    }
    unawaited(getAllGroups(withContactCount: false).then(syncAllGroupsToServer));
    return true;
  }

  /// Get list of groups for a specific contact
  Future<List<fc.Group>> getGroupsForContact(String contactId) async {
    if (contactId.isEmpty) return [];

    try {
      return await fc.FlutterContacts.groups.getOf(contactId);
    } catch (e) {
      debugPrint('Error fetching groups for contact "$contactId": $e');
      return [];
    }
  }

  /// Get contact IDs assigned to a group
  Set<String> getContactIdsForGroup(String groupId) {
    return _storage.getContactIdsForGroup(groupId);
  }

  /// Get group IDs assigned to a contact
  Set<String> getGroupIdsForContact(String contactId) {
    return _storage.getGroupIdsForContact(contactId);
  }

  /// Get count of members in group
  int getContactCountForGroup(String groupId) {
    return _storage.getContactCountForGroup(groupId);
  }
}
