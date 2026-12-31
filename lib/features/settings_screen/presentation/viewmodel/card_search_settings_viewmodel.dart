import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartcard_flutter/core/di/app_di.dart';
import 'package:smartcard_flutter/core/services/directory_category_service.dart';
import 'package:smartcard_flutter/features/contacts_screen/data/models/scanned_contact_model.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/data/models/card_model.dart';

/// Per-card directory search visibility & category preference configured per card.
@immutable
class CardSearchPreference {
  final int cardKey;
  final bool isSearchEnabled;
  final String? category;
  final int? categoryId;
  final String? parentCategoryName;

  const CardSearchPreference({
    required this.cardKey,
    this.isSearchEnabled = false,
    this.category,
    this.categoryId,
    this.parentCategoryName,
  });

  CardSearchPreference copyWith({
    int? cardKey,
    bool? isSearchEnabled,
    String? category,
    int? categoryId,
    String? parentCategoryName,
    bool clearCategory = false,
  }) {
    return CardSearchPreference(
      cardKey: cardKey ?? this.cardKey,
      isSearchEnabled: isSearchEnabled ?? this.isSearchEnabled,
      category: clearCategory ? null : (category ?? this.category),
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      parentCategoryName: clearCategory
          ? null
          : (parentCategoryName ?? this.parentCategoryName),
    );
  }

  Map<String, dynamic> toJson() => {
        'cardKey': cardKey,
        'isSearchEnabled': isSearchEnabled,
        if (category != null && category!.trim().isNotEmpty)
          'category': category!.trim(),
        if (categoryId != null) 'categoryId': categoryId,
        if (parentCategoryName != null && parentCategoryName!.trim().isNotEmpty)
          'parentCategoryName': parentCategoryName!.trim(),
      };

  factory CardSearchPreference.fromJson(Map<String, dynamic> json) {
    final key = int.tryParse(json['cardKey']?.toString() ?? '') ?? 0;
    final rawCat = json['category']?.toString().trim();
    final rawParent = json['parentCategoryName']?.toString().trim();
    return CardSearchPreference(
      cardKey: key,
      isSearchEnabled: json['isSearchEnabled'] == true,
      category: (rawCat == null || rawCat.isEmpty || rawCat.toLowerCase() == 'null')
          ? null
          : rawCat,
      categoryId: int.tryParse(json['categoryId']?.toString() ?? ''),
      parentCategoryName:
          (rawParent == null || rawParent.isEmpty || rawParent.toLowerCase() == 'null')
              ? null
              : rawParent,
    );
  }
}

@immutable
class CardSearchSettingsState {
  final String userId;
  final Map<int, CardSearchPreference> preferences;
  final bool isLoaded;
  final bool isSaving;

  const CardSearchSettingsState({
    this.userId = '',
    this.preferences = const {},
    this.isLoaded = false,
    this.isSaving = false,
  });

  /// Canonical storage key for a [CardModel].
  static int keyForCard(CardModel card) {
    if (card.workProfileId > 0) return card.workProfileId;
    if (card.cardId > 0) return card.cardId;
    if (card.userId > 0) return card.userId;
    return card.cardNo > 0 ? card.cardNo : 1;
  }

  /// Builds the deduplicated list of selectable business categories for a card.
  static List<String> buildBusinessCategories(
    List<String> directoryCategories,
    List<CardModel> cards,
  ) {
    final result = <String>[];
    final seen = <String>{};

    void addCat(String? raw) {
      final clean = (raw ?? '').trim();
      if (clean.isEmpty) return;
      if (clean.toLowerCase() == kSmartCardMemberCategory.toLowerCase()) {
        return;
      }
      if (ScannedContactModel.isGenericCategoryLabel(clean)) return;
      final lower = clean.toLowerCase();
      if (seen.add(lower)) {
        result.add(clean);
      }
    }

    for (final c in directoryCategories) {
      addCat(c);
    }
    for (final c in kDefaultDirectoryCategories) {
      addCat(c);
    }
    for (final card in cards) {
      addCat(card.designation);
    }
    return result;
  }

  CardSearchPreference preferenceForKey(int cardKey) =>
      preferences[cardKey] ?? CardSearchPreference(cardKey: cardKey);

  CardSearchPreference preferenceForCard(CardModel card) =>
      preferenceForKey(keyForCard(card));

  bool isCardEnabled(CardModel card) =>
      preferenceForCard(card).isSearchEnabled;

  String? categoryForCard(CardModel card) => preferenceForCard(card).category;

  int enabledCountFor(List<CardModel> cards) {
    int count = 0;
    for (final card in cards) {
      if (isCardEnabled(card)) count++;
    }
    return count;
  }

  CardSearchSettingsState copyWith({
    String? userId,
    Map<int, CardSearchPreference>? preferences,
    bool? isLoaded,
    bool? isSaving,
  }) {
    return CardSearchSettingsState(
      userId: userId ?? this.userId,
      preferences: preferences ?? this.preferences,
      isLoaded: isLoaded ?? this.isLoaded,
      isSaving: isSaving ?? this.isSaving,
    );
  }
}

class CardSearchSettingsViewModel extends Notifier<CardSearchSettingsState> {
  static const String _prefsPrefix = 'directory_card_search_settings_v1_';

  String _loadedUserId = '';
  String _syncedBackendUserId = '';
  bool _attached = false;
  int _mutationEpoch = 0;

  bool get _isTestEnv =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  @override
  CardSearchSettingsState build() {
    _attached = true;
    ref.onDispose(() {
      _attached = false;
    });

    final profileId = (ref.watch(profileViewModelProvider).user?.id ?? '').trim();
    final authState = ref.watch(authViewModelProvider);
    final authId = (authState.currentUser?.id ?? '').trim();
    final userId = profileId.isNotEmpty ? profileId : authId;
    final bool isAuthenticated = authState.status == AuthStatus.authenticated;

    final current = stateOrNull ?? const CardSearchSettingsState();
    if (userId.isEmpty) {
      _loadedUserId = '';
      _syncedBackendUserId = '';
      if (current.preferences.isNotEmpty || current.userId.isNotEmpty) {
        return const CardSearchSettingsState();
      }
      return current;
    }
    if (_loadedUserId != userId) {
      _loadedUserId = userId;
      Future.microtask(
        () => _loadFromPrefs(userId, allowBackendSync: isAuthenticated),
      );
    } else if (isAuthenticated &&
        _syncedBackendUserId != userId &&
        !_isTestEnv) {
      _syncedBackendUserId = userId;
      Future.microtask(() => _syncFromBackend(userId));
    }

    return current.copyWith(userId: userId);
  }

  Future<void> _loadFromPrefs(
    String userId, {
    bool allowBackendSync = false,
  }) async {
    if (!_attached || userId.trim().isEmpty) return;
    final startEpoch = _mutationEpoch;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_prefsPrefix$userId');
      if (!_attached) return;
      if (raw == null || raw.trim().isEmpty) {
        state = state.copyWith(userId: userId, isLoaded: true);
      } else {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final parsed = <int, CardSearchPreference>{};
          for (final entry in decoded.entries) {
            if (entry.value is Map) {
              final item = CardSearchPreference.fromJson(
                Map<String, dynamic>.from(entry.value as Map),
              );
              final key = item.cardKey > 0
                  ? item.cardKey
                  : (int.tryParse(entry.key.toString()) ?? 0);
              if (key > 0) {
                parsed[key] = item.copyWith(cardKey: key);
              }
            }
          }
          if (_mutationEpoch == startEpoch) {
            state = state.copyWith(
              userId: userId,
              preferences: parsed,
              isLoaded: true,
            );
          }
        } else {
          state = state.copyWith(userId: userId, isLoaded: true);
        }
      }
    } catch (_) {
      if (_attached) {
        state = state.copyWith(userId: userId, isLoaded: true);
      }
    }

    if (_attached && allowBackendSync && !_isTestEnv) {
      _syncedBackendUserId = userId;
      await _syncFromBackend(userId);
    }
  }

  Future<void> _syncFromBackend(String userId) async {
    if (!_attached || _isTestEnv || userId.trim().isEmpty) return;
    final startEpoch = _mutationEpoch;
    try {
      final items =
          await DirectoryCategoryService.instance.fetchCardSearchSettings(userId);
      if (!_attached || _mutationEpoch != startEpoch || _loadedUserId != userId) {
        return;
      }

      final merged = Map<int, CardSearchPreference>.from(state.preferences);
      final toBackfill = <CardSearchPreference>[];

      for (final row in items) {
        final key = int.tryParse(
              (row['work_profile_id'] ?? row['card_id'])?.toString() ?? '',
            ) ??
            0;
        if (key <= 0) continue;

        final hasServerRecord = row['updated_at'] != null;
        final localPref = merged[key];

        if (!hasServerRecord &&
            localPref != null &&
            (localPref.isSearchEnabled ||
                (localPref.category ?? '').trim().isNotEmpty)) {
          toBackfill.add(localPref);
          continue;
        }

        final rawCat = row['category']?.toString().trim();
        final rawParent = row['parent_category_name']?.toString().trim();
        merged[key] = CardSearchPreference(
          cardKey: key,
          isSearchEnabled: row['is_search_enabled'] == true ||
              row['is_search_enabled'] == 1 ||
              row['is_search_enabled']?.toString() == '1',
          category: (rawCat == null ||
                  rawCat.isEmpty ||
                  rawCat.toLowerCase() == 'null')
              ? null
              : rawCat,
          categoryId:
              int.tryParse(row['primary_category_id']?.toString() ?? ''),
          parentCategoryName: (rawParent == null ||
                  rawParent.isEmpty ||
                  rawParent.toLowerCase() == 'null')
              ? null
              : rawParent,
        );
      }

      state = state.copyWith(
        userId: userId,
        preferences: merged,
        isLoaded: true,
      );
      await _persistToPrefs(userId, merged);

      for (final pref in toBackfill) {
        if (!_attached) break;
        await _pushCardSettingToBackend(
          userId: userId,
          cardKey: pref.cardKey,
          isSearchEnabled: pref.isSearchEnabled,
          categoryId: pref.categoryId,
          category: pref.category,
          parentCategoryName: pref.parentCategoryName,
        );
      }
    } catch (_) {}
  }

  Future<void> _pushCardSettingToBackend({
    required String userId,
    required int cardKey,
    bool? isSearchEnabled,
    int? categoryId,
    String? category,
    String? parentCategoryName,
    bool clearCategory = false,
  }) async {
    if (_isTestEnv || userId.trim().isEmpty || cardKey <= 0) return;
    try {
      await DirectoryCategoryService.instance.saveCardSearchSettings(
        userId: userId,
        cardId: cardKey,
        isSearchEnabled: isSearchEnabled,
        categoryId: categoryId,
        category: category,
        parentCategoryName: parentCategoryName,
        clearCategory: clearCategory,
      );
    } catch (_) {}
  }

  Future<void> _persistToPrefs(
    String userId,
    Map<int, CardSearchPreference> preferences,
  ) async {
    final targetUid = userId.trim().isNotEmpty ? userId.trim() : 'default';
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode({
        for (final entry in preferences.entries)
          entry.key.toString(): entry.value.toJson(),
      });
      await prefs.setString('$_prefsPrefix$targetUid', encoded);
    } catch (_) {}
  }

  Future<void> toggleCardSearch(int cardKey, bool enabled) async {
    if (cardKey <= 0 || !_attached) return;
    _mutationEpoch++;
    final next = Map<int, CardSearchPreference>.from(state.preferences);
    final existing = state.preferenceForKey(cardKey);
    next[cardKey] = existing.copyWith(isSearchEnabled: enabled);
    state = state.copyWith(preferences: next, isLoaded: true);
    await _persistToPrefs(state.userId, next);
    await _pushCardSettingToBackend(
      userId: state.userId,
      cardKey: cardKey,
      isSearchEnabled: enabled,
    );
  }

  /// Assigns the selected category to [cardKey] and automatically ticks search ON
  /// when a non-empty category is chosen.
  Future<void> setCardCategory(
    int cardKey,
    String? category, {
    int? categoryId,
    String? parentCategoryName,
    bool enableWhenSelected = true,
  }) async {
    if (cardKey <= 0 || !_attached) return;
    _mutationEpoch++;
    final next = Map<int, CardSearchPreference>.from(state.preferences);
    final existing = state.preferenceForKey(cardKey);
    final clean = (category ?? '').trim();
    final updatedPref = clean.isEmpty
        ? existing.copyWith(clearCategory: true)
        : existing.copyWith(
            category: clean,
            categoryId: categoryId,
            parentCategoryName: parentCategoryName,
            isSearchEnabled: enableWhenSelected ? true : existing.isSearchEnabled,
          );
    next[cardKey] = updatedPref;
    state = state.copyWith(preferences: next, isLoaded: true);
    await _persistToPrefs(state.userId, next);
    await _pushCardSettingToBackend(
      userId: state.userId,
      cardKey: cardKey,
      isSearchEnabled: updatedPref.isSearchEnabled,
      categoryId: updatedPref.categoryId,
      category: updatedPref.category,
      parentCategoryName: updatedPref.parentCategoryName,
      clearCategory: clean.isEmpty,
    );
  }

  Future<void> setMultipleCardsSearch({
    required List<int> cardKeys,
    required bool enabled,
  }) async {
    if (!_attached || cardKeys.isEmpty) return;
    _mutationEpoch++;
    final next = Map<int, CardSearchPreference>.from(state.preferences);
    for (final key in cardKeys) {
      if (key <= 0) continue;
      final existing = state.preferenceForKey(key);
      next[key] = existing.copyWith(isSearchEnabled: enabled);
    }
    state = state.copyWith(preferences: next, isLoaded: true);
    await _persistToPrefs(state.userId, next);
    for (final key in cardKeys) {
      if (key <= 0) continue;
      await _pushCardSettingToBackend(
        userId: state.userId,
        cardKey: key,
        isSearchEnabled: enabled,
      );
    }
  }

  Future<void> saveSettingsExplicitly() async {
    if (!_attached) return;
    state = state.copyWith(isSaving: true);
    try {
      await _persistToPrefs(state.userId, state.preferences);
      for (final pref in state.preferences.values) {
        if (pref.cardKey <= 0) continue;
        await _pushCardSettingToBackend(
          userId: state.userId,
          cardKey: pref.cardKey,
          isSearchEnabled: pref.isSearchEnabled,
          categoryId: pref.categoryId,
          category: pref.category,
          parentCategoryName: pref.parentCategoryName,
          clearCategory: (pref.category ?? '').trim().isEmpty,
        );
      }
    } finally {
      if (_attached) {
        state = state.copyWith(isSaving: false, isLoaded: true);
      }
    }
  }
}

final cardSearchSettingsProvider =
    NotifierProvider<CardSearchSettingsViewModel, CardSearchSettingsState>(
  CardSearchSettingsViewModel.new,
);
