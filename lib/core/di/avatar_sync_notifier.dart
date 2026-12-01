import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartcard_flutter/core/utils/local_media_store.dart';
import 'package:smartcard_flutter/core/utils/upload_url_resolver.dart';
import 'package:smartcard_flutter/features/profile_screen/data/models/user_model.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/data/models/card_model.dart';

/// Resolved avatar payload for immediate local preview + versioned remote URL.
@immutable
class ResolvedAvatarData {
  final String? localFilePath;
  final String? imageUrl;
  final int version;

  const ResolvedAvatarData({
    this.localFilePath,
    this.imageUrl,
    required this.version,
  });

  bool get hasVisual =>
      (localFilePath != null && localFilePath!.isNotEmpty) ||
      (imageUrl != null && imageUrl!.isNotEmpty);
}

@immutable
class AvatarSyncState {
  /// In-session or pending offline local profile image path (durable app dir).
  final String? localProfilePath;

  /// Latest confirmed or optimistic remote profile image value.
  final String? remoteProfileUrl;

  /// Monotonically incremented whenever profile image changes.
  final int profileImageVersion;

  /// True when the user explicitly deleted their profile photo.
  final bool profileCleared;

  /// True while profile upload/delete request is executing in background.
  final bool isUploadingProfile;

  /// True if a picked photo could not yet be uploaded and needs local display across restarts.
  final bool hasPendingProfileSync;

  /// Per-card local preview paths for company logos (keyed by workProfileId; 0 = fallback).
  final Map<int, String> localLogoPathsByCard;

  /// Per-card version counter for company logos so `CachedNetworkImage` busts caches cleanly.
  final Map<int, int> logoVersionsByCard;

  /// True when company logo upload is running.
  final bool isUploadingLogo;

  /// Per-card local preview paths for profile photos (keyed by workProfileId).
  final Map<int, String> localProfilePathsByCard;

  /// Per-card version counter for profile photos so `CachedNetworkImage` busts caches cleanly.
  final Map<int, int> profileVersionsByCard;

  const AvatarSyncState({
    this.localProfilePath,
    this.remoteProfileUrl,
    this.profileImageVersion = 0,
    this.profileCleared = false,
    this.isUploadingProfile = false,
    this.hasPendingProfileSync = false,
    this.localLogoPathsByCard = const {},
    this.logoVersionsByCard = const {},
    this.isUploadingLogo = false,
    this.localProfilePathsByCard = const {},
    this.profileVersionsByCard = const {},
  });

  AvatarSyncState copyWith({
    String? localProfilePath,
    bool clearLocalProfilePath = false,
    String? remoteProfileUrl,
    bool clearRemoteProfileUrl = false,
    int? profileImageVersion,
    bool? profileCleared,
    bool? isUploadingProfile,
    bool? hasPendingProfileSync,
    Map<int, String>? localLogoPathsByCard,
    Map<int, int>? logoVersionsByCard,
    bool? isUploadingLogo,
    Map<int, String>? localProfilePathsByCard,
    Map<int, int>? profileVersionsByCard,
  }) {
    return AvatarSyncState(
      localProfilePath: clearLocalProfilePath
          ? null
          : (localProfilePath ?? this.localProfilePath),
      remoteProfileUrl: clearRemoteProfileUrl
          ? null
          : (remoteProfileUrl ?? this.remoteProfileUrl),
      profileImageVersion: profileImageVersion ?? this.profileImageVersion,
      profileCleared: profileCleared ?? this.profileCleared,
      isUploadingProfile: isUploadingProfile ?? this.isUploadingProfile,
      hasPendingProfileSync:
          hasPendingProfileSync ?? this.hasPendingProfileSync,
      localLogoPathsByCard:
          localLogoPathsByCard ?? this.localLogoPathsByCard,
      logoVersionsByCard: logoVersionsByCard ?? this.logoVersionsByCard,
      isUploadingLogo: isUploadingLogo ?? this.isUploadingLogo,
      localProfilePathsByCard:
          localProfilePathsByCard ?? this.localProfilePathsByCard,
      profileVersionsByCard:
          profileVersionsByCard ?? this.profileVersionsByCard,
    );
  }
}

/// Centralized cross-screen state coordinator for user avatars and company logos.
/// Ensures all screens immediately reflect local previews, share one cache-busted
/// version counter, and recover durable media across app restarts.
class AvatarSyncNotifier extends Notifier<AvatarSyncState> {
  static String _localPathKey(String userId) => 'avatar_local_path_$userId';
  static String _remoteUrlKey(String userId) => 'avatar_remote_url_$userId';
  static String _versionKey(String userId) => 'avatar_version_$userId';
  static String _pendingKey(String userId) => 'avatar_pending_sync_$userId';
  static String _clearedKey(String userId) => 'avatar_cleared_$userId';
  static String _logoLocalKey(String userId, int wpId) =>
      'logo_local_path_${userId}_$wpId';
  static String _logoVersionKey(String userId, int wpId) =>
      'logo_version_${userId}_$wpId';
  static String _cardProfileLocalKey(String userId, int wpId) =>
      'profile_local_path_${userId}_$wpId';
  static String _cardProfileVersionKey(String userId, int wpId) =>
      'profile_version_${userId}_$wpId';

  @override
  AvatarSyncState build() {
    return AvatarSyncState(
      profileImageVersion: UploadUrlResolver.cacheVersion,
    );
  }

  /// Hydrates persisted avatar metadata & version from SharedPreferences at app launch.
  Future<void> hydrateForUser(String userId) async {
    if (userId.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedVersion = prefs.getInt(_versionKey(userId));
      final savedRemote = prefs.getString(_remoteUrlKey(userId));
      final savedLocal = prefs.getString(_localPathKey(userId));
      final pendingSync = prefs.getBool(_pendingKey(userId)) ?? false;
      final wasCleared = prefs.getBool(_clearedKey(userId)) ?? false;

      String? validLocal;
      if (!kIsWeb && savedLocal != null && savedLocal.isNotEmpty) {
        final f = File(savedLocal.replaceFirst('file://', ''));
        if (await f.exists()) {
          validLocal = savedLocal;
        }
      }

      // Restore per-card logo & profile local paths if still pending or cached on disk
      final restoredLogos = <int, String>{};
      final restoredLogoVersions = <int, int>{};
      final restoredCardProfiles = <int, String>{};
      final restoredCardProfileVersions = <int, int>{};
      final logoPrefix = 'logo_local_path_${userId}_';
      final verPrefix = 'logo_version_${userId}_';
      final cardProfilePrefix = 'profile_local_path_${userId}_';
      final cardProfileVerPrefix = 'profile_version_${userId}_';
      for (final key in prefs.getKeys()) {
        if (key.startsWith(logoPrefix)) {
          final wpId = int.tryParse(key.substring(logoPrefix.length)) ?? 0;
          final path = prefs.getString(key);
          if (!kIsWeb && path != null && path.isNotEmpty) {
            if (await File(path.replaceFirst('file://', '')).exists()) {
              restoredLogos[wpId] = path;
            }
          }
        } else if (key.startsWith(verPrefix)) {
          final wpId = int.tryParse(key.substring(verPrefix.length)) ?? 0;
          final ver = prefs.getInt(key);
          if (ver != null) {
            restoredLogoVersions[wpId] = ver;
          }
        } else if (key.startsWith(cardProfilePrefix)) {
          final wpId =
              int.tryParse(key.substring(cardProfilePrefix.length)) ?? 0;
          final path = prefs.getString(key);
          if (!kIsWeb && path != null && path.isNotEmpty) {
            if (await File(path.replaceFirst('file://', '')).exists()) {
              restoredCardProfiles[wpId] = path;
            }
          }
        } else if (key.startsWith(cardProfileVerPrefix)) {
          final wpId =
              int.tryParse(key.substring(cardProfileVerPrefix.length)) ?? 0;
          final ver = prefs.getInt(key);
          if (ver != null) {
            restoredCardProfileVersions[wpId] = ver;
          }
        }
      }

      // Preserve higher in-session version if already bumped
      final effectiveVersion = (savedVersion != null &&
              savedVersion > state.profileImageVersion)
          ? savedVersion
          : state.profileImageVersion;

      state = state.copyWith(
        // Only auto-restore local file on cold start if server sync was pending
        // or no remote URL was confirmed yet.
        localProfilePath: state.localProfilePath ??
            ((pendingSync || (savedRemote ?? '').isEmpty) ? validLocal : null),
        remoteProfileUrl: state.remoteProfileUrl ?? savedRemote,
        profileImageVersion: effectiveVersion,
        hasPendingProfileSync: state.hasPendingProfileSync || pendingSync,
        profileCleared: state.profileCleared || wasCleared,
        localLogoPathsByCard: {
          ...restoredLogos,
          ...state.localLogoPathsByCard,
        },
        logoVersionsByCard: {
          ...restoredLogoVersions,
          ...state.logoVersionsByCard,
        },
        localProfilePathsByCard: {
          ...restoredCardProfiles,
          ...state.localProfilePathsByCard,
        },
        profileVersionsByCard: {
          ...restoredCardProfileVersions,
          ...state.profileVersionsByCard,
        },
      );
    } catch (_) {}
  }

  /// Copies picked image into durable storage and broadcasts immediate local preview
  /// to every listening screen before network upload finishes.
  ///
  /// When [isPrimary] is false and [workProfileId] is provided, only that specific
  /// alternative card's local preview & version are updated — global/primary app
  /// avatars remain untouched.
  Future<String> beginProfileUpload(
    String pickedPath, {
    String? userId,
    int? workProfileId,
    bool isPrimary = true,
    Iterable<String?> previousUrls = const [],
  }) async {
    final durablePath = await LocalMediaStore.persistPickedMedia(
      pickedPath,
      category: 'profile',
    );
    UploadUrlResolver.bustCache();
    final nextVersion = UploadUrlResolver.cacheVersion;

    final updatedCardLocals =
        Map<int, String>.from(state.localProfilePathsByCard);
    final updatedCardVersions =
        Map<int, int>.from(state.profileVersionsByCard);
    String? oldCardLocal;
    if (workProfileId != null) {
      oldCardLocal = updatedCardLocals[workProfileId];
      updatedCardLocals[workProfileId] = durablePath;
      updatedCardVersions[workProfileId] = nextVersion;
    }

    if (!isPrimary && workProfileId != null) {
      state = state.copyWith(
        localProfilePathsByCard: updatedCardLocals,
        profileVersionsByCard: updatedCardVersions,
        isUploadingProfile: true,
      );
      if (oldCardLocal != null && oldCardLocal != durablePath) {
        LocalMediaStore.deleteOwnedFile(oldCardLocal);
      }
      await LocalMediaStore.evictImageCaches(previousUrls, type: 'profile');
      if (userId != null && userId.isNotEmpty) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(
              _cardProfileLocalKey(userId, workProfileId), durablePath);
          await prefs.setInt(
              _cardProfileVersionKey(userId, workProfileId), nextVersion);
        } catch (_) {}
      }
      return durablePath;
    }

    final previousLocal = state.localProfilePath;
    state = state.copyWith(
      localProfilePath: durablePath,
      profileImageVersion: nextVersion,
      profileCleared: false,
      isUploadingProfile: true,
      hasPendingProfileSync: true,
      localProfilePathsByCard: updatedCardLocals,
      profileVersionsByCard: updatedCardVersions,
    );

    if (previousLocal != null && previousLocal != durablePath) {
      LocalMediaStore.deleteOwnedFile(previousLocal);
    }
    await LocalMediaStore.evictImageCaches(
      [...previousUrls, state.remoteProfileUrl],
      type: 'profile',
    );

    if (userId != null && userId.isNotEmpty) {
      await _persistProfilePrefs(
        userId: userId,
        localPath: durablePath,
        remoteUrl: state.remoteProfileUrl,
        version: nextVersion,
        pendingSync: true,
        cleared: false,
      );
      if (workProfileId != null) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(
              _cardProfileLocalKey(userId, workProfileId), durablePath);
          await prefs.setInt(
              _cardProfileVersionKey(userId, workProfileId), nextVersion);
        } catch (_) {}
      }
    }
    return durablePath;
  }

  /// Completes a profile image upload, bumps cache version, evicts old network caches,
  /// and persists metadata for app restarts.
  Future<void> completeProfileUpload({
    String? userId,
    int? workProfileId,
    bool isPrimary = true,
    String? remoteUrl,
    String? localPath,
  }) async {
    UploadUrlResolver.bustCache();
    final nextVersion = UploadUrlResolver.cacheVersion;
    final cleanRemote = (remoteUrl ?? '').trim();

    final updatedCardVersions =
        Map<int, int>.from(state.profileVersionsByCard);
    final updatedCardLocals =
        Map<int, String>.from(state.localProfilePathsByCard);
    if (workProfileId != null) {
      updatedCardVersions[workProfileId] = nextVersion;
      if (localPath != null && localPath.isNotEmpty) {
        updatedCardLocals[workProfileId] = localPath;
      }
    }

    if (!isPrimary && workProfileId != null) {
      await LocalMediaStore.evictImageCaches([cleanRemote], type: 'profile');
      state = state.copyWith(
        localProfilePathsByCard: updatedCardLocals,
        profileVersionsByCard: updatedCardVersions,
        isUploadingProfile: false,
      );
      if (userId != null && userId.isNotEmpty) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setInt(
              _cardProfileVersionKey(userId, workProfileId), nextVersion);
        } catch (_) {}
      }
      return;
    }

    await LocalMediaStore.evictImageCaches(
      [state.remoteProfileUrl, cleanRemote],
      type: 'profile',
    );

    final effectiveLocal = localPath ?? state.localProfilePath;
    state = state.copyWith(
      localProfilePath: effectiveLocal,
      remoteProfileUrl:
          cleanRemote.isNotEmpty ? cleanRemote : state.remoteProfileUrl,
      profileImageVersion: nextVersion,
      profileCleared: false,
      isUploadingProfile: false,
      hasPendingProfileSync: false,
      localProfilePathsByCard: updatedCardLocals,
      profileVersionsByCard: updatedCardVersions,
    );

    if (userId != null && userId.isNotEmpty) {
      await _persistProfilePrefs(
        userId: userId,
        localPath: effectiveLocal,
        remoteUrl: cleanRemote.isNotEmpty ? cleanRemote : state.remoteProfileUrl,
        version: nextVersion,
        pendingSync: false,
        cleared: false,
      );
    }
  }

  /// Marks an upload failure without discarding a valid saved local preview if desired,
  /// or reverts to server URL when [revertLocal] is true.
  Future<void> failProfileUpload({
    String? userId,
    int? workProfileId,
    bool isPrimary = true,
    bool revertLocal = false,
  }) async {
    if (!isPrimary && workProfileId != null) {
      final updatedCardLocals =
          Map<int, String>.from(state.localProfilePathsByCard);
      final oldCardLocal = revertLocal
          ? updatedCardLocals.remove(workProfileId)
          : updatedCardLocals[workProfileId];
      state = state.copyWith(
        localProfilePathsByCard: updatedCardLocals,
        isUploadingProfile: false,
      );
      if (revertLocal && oldCardLocal != null) {
        await LocalMediaStore.deleteOwnedFile(oldCardLocal);
        if (userId != null && userId.isNotEmpty) {
          try {
            final prefs = await SharedPreferences.getInstance();
            await prefs.remove(_cardProfileLocalKey(userId, workProfileId));
          } catch (_) {}
        }
      }
      return;
    }

    final oldLocal = state.localProfilePath;
    state = state.copyWith(
      clearLocalProfilePath: revertLocal,
      isUploadingProfile: false,
      hasPendingProfileSync: !revertLocal && oldLocal != null,
    );
    if (revertLocal && oldLocal != null) {
      await LocalMediaStore.deleteOwnedFile(oldLocal);
    }
    if (userId != null && userId.isNotEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        if (revertLocal) {
          await prefs.remove(_localPathKey(userId));
          await prefs.setBool(_pendingKey(userId), false);
        }
      } catch (_) {}
    }
  }

  /// Syncs profile image observed from backend API if user hasn't cleared it.
  Future<void> syncFromServer(
    String? remoteUrl, {
    String? userId,
  }) async {
    final trimmed = (remoteUrl ?? '').trim();
    if (trimmed.isEmpty ||
        trimmed.toLowerCase() == 'null' ||
        trimmed.toLowerCase() == 'undefined') {
      return;
    }
    // If an explicit deletion occurred, ignore stale cached server values only while no new upload happened
    if (state.profileCleared && trimmed == state.remoteProfileUrl) {
      return;
    }
    if (trimmed != state.remoteProfileUrl || state.profileCleared) {
      state = state.copyWith(
        remoteProfileUrl: trimmed,
        profileCleared: false,
      );
      if (userId != null && userId.isNotEmpty) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_remoteUrlKey(userId), trimmed);
          await prefs.setBool(_clearedKey(userId), false);
        } catch (_) {}
      }
    }
  }

  /// Clears profile image across screens and removes cached/owned files.
  /// When [isPrimary] is false and [workProfileId] is provided, only that
  /// alternative card's profile photo state is cleared.
  Future<void> clearProfileImage({
    String? userId,
    int? workProfileId,
    bool isPrimary = true,
    Iterable<String?> previousUrls = const [],
  }) async {
    UploadUrlResolver.bustCache();
    final nextVersion = UploadUrlResolver.cacheVersion;

    final updatedCardLocals =
        Map<int, String>.from(state.localProfilePathsByCard);
    final updatedCardVersions =
        Map<int, int>.from(state.profileVersionsByCard);
    final oldCardLocal =
        workProfileId != null ? updatedCardLocals.remove(workProfileId) : null;
    if (workProfileId != null) {
      updatedCardVersions[workProfileId] = nextVersion;
    }

    if (!isPrimary && workProfileId != null) {
      await LocalMediaStore.evictImageCaches(previousUrls, type: 'profile');
      state = state.copyWith(
        localProfilePathsByCard: updatedCardLocals,
        profileVersionsByCard: updatedCardVersions,
        isUploadingProfile: false,
      );
      await LocalMediaStore.deleteOwnedFile(oldCardLocal);
      if (userId != null && userId.isNotEmpty) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.remove(_cardProfileLocalKey(userId, workProfileId));
          await prefs.setInt(
              _cardProfileVersionKey(userId, workProfileId), nextVersion);
        } catch (_) {}
      }
      return;
    }

    final oldLocal = state.localProfilePath;

    await LocalMediaStore.evictImageCaches(
      [...previousUrls, state.remoteProfileUrl],
      type: 'profile',
    );

    state = state.copyWith(
      clearLocalProfilePath: true,
      remoteProfileUrl: '',
      profileImageVersion: nextVersion,
      profileCleared: true,
      isUploadingProfile: false,
      hasPendingProfileSync: false,
      localProfilePathsByCard: updatedCardLocals,
      profileVersionsByCard: updatedCardVersions,
    );

    await LocalMediaStore.deleteOwnedFile(oldLocal);
    if (oldCardLocal != null && oldCardLocal != oldLocal) {
      await LocalMediaStore.deleteOwnedFile(oldCardLocal);
    }
    if (userId != null && userId.isNotEmpty) {
      await _persistProfilePrefs(
        userId: userId,
        localPath: null,
        remoteUrl: '',
        version: nextVersion,
        pendingSync: false,
        cleared: true,
      );
      if (workProfileId != null) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.remove(_cardProfileLocalKey(userId, workProfileId));
          await prefs.setInt(
              _cardProfileVersionKey(userId, workProfileId), nextVersion);
        } catch (_) {}
      }
    }
  }

  /// Immediately updates local preview & version for a company logo on [workProfileId].
  Future<String> beginLogoUpload(
    String pickedPath, {
    required int workProfileId,
    String? userId,
    Iterable<String?> previousUrls = const [],
  }) async {
    final durablePath = await LocalMediaStore.persistPickedMedia(
      pickedPath,
      category: 'logo',
    );
    UploadUrlResolver.bustCache();
    final nextVersion = UploadUrlResolver.cacheVersion;

    final updatedLocals = Map<int, String>.from(state.localLogoPathsByCard);
    final oldLogo = updatedLocals[workProfileId];
    updatedLocals[workProfileId] = durablePath;

    final updatedVersions = Map<int, int>.from(state.logoVersionsByCard);
    updatedVersions[workProfileId] = nextVersion;

    state = state.copyWith(
      localLogoPathsByCard: updatedLocals,
      logoVersionsByCard: updatedVersions,
      isUploadingLogo: true,
    );

    if (oldLogo != null && oldLogo != durablePath) {
      LocalMediaStore.deleteOwnedFile(oldLogo);
    }
    await LocalMediaStore.evictImageCaches(previousUrls, type: 'logo');

    if (userId != null && userId.isNotEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_logoLocalKey(userId, workProfileId), durablePath);
        await prefs.setInt(_logoVersionKey(userId, workProfileId), nextVersion);
      } catch (_) {}
    }
    return durablePath;
  }

  Future<void> completeLogoUpload({
    required int workProfileId,
    String? userId,
    String? remoteUrl,
  }) async {
    UploadUrlResolver.bustCache();
    final nextVersion = UploadUrlResolver.cacheVersion;
    await LocalMediaStore.evictImageCaches([remoteUrl], type: 'logo');

    final updatedVersions = Map<int, int>.from(state.logoVersionsByCard);
    updatedVersions[workProfileId] = nextVersion;

    state = state.copyWith(
      logoVersionsByCard: updatedVersions,
      isUploadingLogo: false,
    );

    if (userId != null && userId.isNotEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt(_logoVersionKey(userId, workProfileId), nextVersion);
      } catch (_) {}
    }
  }

  Future<void> clearLogo({
    required int workProfileId,
    String? userId,
    Iterable<String?> previousUrls = const [],
  }) async {
    UploadUrlResolver.bustCache();
    final nextVersion = UploadUrlResolver.cacheVersion;
    await LocalMediaStore.evictImageCaches(previousUrls, type: 'logo');

    final updatedLocals = Map<int, String>.from(state.localLogoPathsByCard);
    final oldLogo = updatedLocals.remove(workProfileId);
    final updatedVersions = Map<int, int>.from(state.logoVersionsByCard);
    updatedVersions[workProfileId] = nextVersion;

    state = state.copyWith(
      localLogoPathsByCard: updatedLocals,
      logoVersionsByCard: updatedVersions,
      isUploadingLogo: false,
    );

    await LocalMediaStore.deleteOwnedFile(oldLogo);
    if (userId != null && userId.isNotEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_logoLocalKey(userId, workProfileId));
        await prefs.setInt(_logoVersionKey(userId, workProfileId), nextVersion);
      } catch (_) {}
    }
  }

  void resetSession() {
    state = AvatarSyncState(
      profileImageVersion: UploadUrlResolver.cacheVersion,
    );
  }

  Future<void> _persistProfilePrefs({
    required String userId,
    required String? localPath,
    required String? remoteUrl,
    required int version,
    required bool pendingSync,
    required bool cleared,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_versionKey(userId), version);
      await prefs.setBool(_pendingKey(userId), pendingSync);
      await prefs.setBool(_clearedKey(userId), cleared);
      if (localPath != null && localPath.isNotEmpty) {
        await prefs.setString(_localPathKey(userId), localPath);
      } else {
        await prefs.remove(_localPathKey(userId));
      }
      if (remoteUrl != null) {
        await prefs.setString(_remoteUrlKey(userId), remoteUrl);
      }
    } catch (_) {}
  }

  /// Single unified resolution algorithm for any screen displaying the current user's avatar.
  ///
  /// - Global app avatars (`preferCurrentCard == false`) strictly resolve ONLY from
  ///   the Primary Card / user profile (`syncState.localProfilePath`,
  ///   `syncState.remoteProfileUrl`, `user?.profileImage`, `primaryCard?.profileImageName`),
  ///   never leaking alternative cards' photos.
  /// - Card-specific avatars (`preferCurrentCard == true`) on an alternative card
  ///   (`currentCard != null && !currentCard.isPrimary`) strictly resolve ONLY from
  ///   that alternative card's own photo & per-card local preview, never leaking
  ///   the Primary Card's photo onto an empty alternative card.
  static ResolvedAvatarData resolveUserAvatar({
    required AvatarSyncState syncState,
    UserModel? user,
    CardModel? primaryCard,
    CardModel? currentCard,
    List<CardModel> cards = const [],
    bool preferCurrentCard = false,
  }) {
    String? pickClean(String? raw) {
      final t = (raw ?? '').trim();
      if (t.isEmpty ||
          t.toLowerCase() == 'null' ||
          t.toLowerCase() == 'undefined') {
        return null;
      }
      return t;
    }

    if (preferCurrentCard && currentCard != null && !currentCard.isPrimary) {
      final wpId = currentCard.workProfileId;
      final cardLocal = syncState.localProfilePathsByCard[wpId];
      final cardVersion =
          syncState.profileVersionsByCard[wpId] ?? syncState.profileImageVersion;
      return ResolvedAvatarData(
        localFilePath: cardLocal,
        imageUrl: pickClean(currentCard.profileImageName),
        version: cardVersion,
      );
    }

    if (syncState.profileCleared) {
      return ResolvedAvatarData(
        localFilePath: null,
        imageUrl: null,
        version: syncState.profileImageVersion,
      );
    }

    CardModel? effectivePrimary = primaryCard;
    if (effectivePrimary == null && cards.isNotEmpty) {
      for (final card in cards) {
        if (card.isPrimary) {
          effectivePrimary = card;
          break;
        }
      }
    }

    final primaryWpId = preferCurrentCard
        ? (currentCard?.workProfileId ?? effectivePrimary?.workProfileId)
        : effectivePrimary?.workProfileId;
    final perCardLocal = primaryWpId != null
        ? syncState.localProfilePathsByCard[primaryWpId]
        : null;
    final localPath = syncState.localProfilePath ?? perCardLocal;

    final String? remote;
    if (preferCurrentCard) {
      remote = pickClean(currentCard?.profileImageName) ??
          pickClean(syncState.remoteProfileUrl) ??
          pickClean(effectivePrimary?.profileImageName) ??
          pickClean(user?.profileImage);
    } else {
      remote = pickClean(syncState.remoteProfileUrl) ??
          pickClean(user?.profileImage) ??
          pickClean(effectivePrimary?.profileImageName);
    }

    final version = (primaryWpId != null
            ? syncState.profileVersionsByCard[primaryWpId]
            : null) ??
        syncState.profileImageVersion;

    return ResolvedAvatarData(
      localFilePath: localPath,
      imageUrl: remote,
      version: version,
    );
  }
}

final avatarSyncProvider =
    NotifierProvider<AvatarSyncNotifier, AvatarSyncState>(
  AvatarSyncNotifier.new,
);
