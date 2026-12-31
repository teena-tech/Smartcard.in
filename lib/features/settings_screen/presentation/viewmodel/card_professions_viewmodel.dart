import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartcard_flutter/core/di/app_di.dart';
import 'package:smartcard_flutter/core/services/profession_service.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/data/models/card_model.dart';

const int kMinProfessionsSelection = 2;
const int kMaxProfessionsSelection = 3;

@immutable
class CardProfessionsState {
  final String userId;
  final List<ProfessionItem> catalog;
  final Map<int, List<ProfessionItem>> professionsByCard;
  final bool isLoadingCatalog;
  final String? catalogError;
  final bool isLoadingCard;
  final bool isSaving;
  final String? errorMessage;

  const CardProfessionsState({
    this.userId = '',
    this.catalog = const [],
    this.professionsByCard = const {},
    this.isLoadingCatalog = false,
    this.catalogError,
    this.isLoadingCard = false,
    this.isSaving = false,
    this.errorMessage,
  });

  List<ProfessionItem> professionsForKey(int cardKey) =>
      professionsByCard[cardKey] ?? const [];

  List<ProfessionItem> professionsForCard(CardModel card) =>
      professionsForKey(CardSearchSettingsState.keyForCard(card));

  bool hasValidSelectionForKey(int cardKey) {
    final len = professionsForKey(cardKey).length;
    return len >= kMinProfessionsSelection && len <= kMaxProfessionsSelection;
  }

  CardProfessionsState copyWith({
    String? userId,
    List<ProfessionItem>? catalog,
    Map<int, List<ProfessionItem>>? professionsByCard,
    bool? isLoadingCatalog,
    String? catalogError,
    bool clearCatalogError = false,
    bool? isLoadingCard,
    bool? isSaving,
    String? errorMessage,
    bool clearErrorMessage = false,
  }) {
    return CardProfessionsState(
      userId: userId ?? this.userId,
      catalog: catalog ?? this.catalog,
      professionsByCard: professionsByCard ?? this.professionsByCard,
      isLoadingCatalog: isLoadingCatalog ?? this.isLoadingCatalog,
      catalogError:
          clearCatalogError ? null : (catalogError ?? this.catalogError),
      isLoadingCard: isLoadingCard ?? this.isLoadingCard,
      isSaving: isSaving ?? this.isSaving,
      errorMessage:
          clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class CardProfessionsViewModel extends Notifier<CardProfessionsState> {
  static const String _prefsPrefix = 'card_professions_v1_';

  final ProfessionService? _serviceOverride;
  ProfessionService get _service =>
      _serviceOverride ?? ProfessionService.instance;

  String _loadedPrefsUserId = '';
  String _syncedBackendAuthKey = '';
  bool _hasFetchedCatalogOnce = false;
  int _mutationEpoch = 0;

  CardProfessionsViewModel([ProfessionService? serviceOverride])
      : _serviceOverride = serviceOverride;

  bool get _isTestEnv =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  bool get _shouldHitBackend => _serviceOverride != null || !_isTestEnv;

  @override
  CardProfessionsState build() {
    final profileId =
        (ref.watch(profileViewModelProvider).user?.id ?? '').trim();
    final authState = ref.watch(authViewModelProvider);
    final authId = (authState.currentUser?.id ?? '').trim();
    final userId = profileId.isNotEmpty ? profileId : authId;
    final bool isAuthenticated = authState.status == AuthStatus.authenticated;
    final cards = ref.watch(cardViewModelProvider).cards;

    final current = stateOrNull ??
        CardProfessionsState(
          catalog: _isTestEnv && _serviceOverride == null
              ? kDefaultProfessionsCatalog
              : const [],
        );

    if (userId.isEmpty) {
      _loadedPrefsUserId = '';
      _syncedBackendAuthKey = '';
      _hasFetchedCatalogOnce = false;
      if (current.professionsByCard.isNotEmpty || current.userId.isNotEmpty) {
        return const CardProfessionsState();
      }
      return current;
    }

    if (_loadedPrefsUserId != userId) {
      _loadedPrefsUserId = userId;
      Future.microtask(() => _loadFromPrefs(userId, cards));
    }

    if (isAuthenticated && _shouldHitBackend) {
      final cardKeysSig = cards
          .where((c) => !c.isOrganization)
          .map(CardSearchSettingsState.keyForCard)
          .where((k) => k > 0)
          .join(',');
      final syncKey = '$userId|$cardKeysSig';
      if (_syncedBackendAuthKey != syncKey) {
        _syncedBackendAuthKey = syncKey;
        Future.microtask(() => _syncFromBackend(userId, cards));
      }
    }

    if (!_hasFetchedCatalogOnce && current.catalog.isEmpty) {
      _hasFetchedCatalogOnce = true;
      Future.microtask(() => loadCatalog());
    }

    return current.copyWith(userId: userId);
  }

  Future<void> _loadFromPrefs(String userId, List<CardModel> cards) async {
    if (userId.trim().isEmpty) return;
    final startEpoch = _mutationEpoch;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_prefsPrefix$userId');
      final parsed = <int, List<ProfessionItem>>{};

      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          for (final entry in decoded.entries) {
            final key = int.tryParse(entry.key.toString()) ?? 0;
            if (key <= 0 || entry.value is! List) continue;
            final list = (entry.value as List)
                .whereType<Map>()
                .map((m) =>
                    ProfessionItem.fromJson(Map<String, dynamic>.from(m)))
                .where((p) => p.name.isNotEmpty)
                .take(kMaxProfessionsSelection)
                .toList();
            if (list.isNotEmpty) {
              parsed[key] = list;
            }
          }
        }
      }

      // Seed any professions embedded on CardModel if no local record exists yet.
      final catalogSource = state.catalog.isNotEmpty
          ? state.catalog
          : kDefaultProfessionsCatalog;
      for (final card in cards) {
        if (card.isOrganization || card.professions.isEmpty) continue;
        final key = CardSearchSettingsState.keyForCard(card);
        if (key <= 0 || parsed.containsKey(key)) continue;
        final mapped = <ProfessionItem>[];
        for (int i = 0;
            i < card.professions.length && i < kMaxProfessionsSelection;
            i++) {
          final name = card.professions[i].trim();
          if (name.isEmpty) continue;
          final matched = catalogSource.firstWhere(
            (p) => p.name.toLowerCase() == name.toLowerCase(),
            orElse: () => ProfessionItem(
              id: -(i + 1),
              name: name,
              slug: name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-'),
              position: i + 1,
            ),
          );
          mapped.add(matched.copyWith(position: i + 1));
        }
        if (mapped.isNotEmpty) {
          parsed[key] = mapped;
        }
      }

      if (_mutationEpoch == startEpoch && _loadedPrefsUserId == userId) {
        state = state.copyWith(userId: userId, professionsByCard: parsed);
      }
    } catch (_) {}
  }

  Future<void> _syncFromBackend(String userId, List<CardModel> cards) async {
    if (!_shouldHitBackend || userId.trim().isEmpty) return;
    await loadCatalog();

    final nonOrgCards = cards.where((c) => !c.isOrganization).toList();
    if (nonOrgCards.isEmpty) return;

    for (final card in nonOrgCards) {
      final key = CardSearchSettingsState.keyForCard(card);
      if (key <= 0) continue;
      await loadCardProfessions(key, userIdOverride: userId);
    }
  }

  Future<void> loadCatalog({
    String? query,
    bool forceRefresh = false,
  }) async {
    if (_isTestEnv && _serviceOverride == null) {
      final cleanQ = (query ?? '').trim().toLowerCase();
      final filtered = cleanQ.isEmpty
          ? kDefaultProfessionsCatalog
          : kDefaultProfessionsCatalog
              .where((p) =>
                  p.name.toLowerCase().contains(cleanQ) ||
                  p.category.toLowerCase().contains(cleanQ) ||
                  (p.subtitle ?? '').toLowerCase().contains(cleanQ))
              .toList();
      state = state.copyWith(
        catalog: filtered,
        isLoadingCatalog: false,
        clearCatalogError: true,
      );
      return;
    }

    state = state.copyWith(isLoadingCatalog: true, clearCatalogError: true);
    try {
      final res = await _service.fetchProfessions(
        query: query,
        forceRefresh: forceRefresh,
      );
      state = state.copyWith(
        catalog: res.professions,
        isLoadingCatalog: false,
        clearCatalogError: true,
      );
    } catch (e) {
      final cleanMsg = e.toString().replaceFirst('Exception: ', '').trim();
      final lowerMsg = cleanMsg.toLowerCase();
      final isMissingEndpoint = lowerMsg.contains('404') ||
          lowerMsg.contains('cannot get') ||
          lowerMsg.contains('not found');
      if (isMissingEndpoint && _serviceOverride == null) {
        final cleanQ = (query ?? '').trim().toLowerCase();
        final filtered = cleanQ.isEmpty
            ? kDefaultProfessionsCatalog
            : kDefaultProfessionsCatalog
                .where((p) =>
                    p.name.toLowerCase().contains(cleanQ) ||
                    p.category.toLowerCase().contains(cleanQ) ||
                    (p.subtitle ?? '').toLowerCase().contains(cleanQ))
                .toList();
        state = state.copyWith(
          catalog: filtered,
          isLoadingCatalog: false,
          clearCatalogError: true,
        );
        return;
      }
      state = state.copyWith(
        isLoadingCatalog: false,
        catalogError:
            cleanMsg.isNotEmpty ? cleanMsg : 'Failed to load professions.',
      );
    }
  }

  Future<List<ProfessionItem>> loadCardProfessions(
    int cardKey, {
    String? userIdOverride,
  }) async {
    final uid = (userIdOverride ?? state.userId).trim();
    if (cardKey <= 0 || uid.isEmpty || !_shouldHitBackend) {
      return state.professionsForKey(cardKey);
    }

    final startEpoch = _mutationEpoch;
    state = state.copyWith(isLoadingCard: true, clearErrorMessage: true);
    try {
      final remote = await _service.fetchCardProfessions(
        userId: uid,
        cardId: cardKey,
      );
      if (_mutationEpoch == startEpoch) {
        final next = Map<int, List<ProfessionItem>>.from(
          state.professionsByCard,
        );
        if (remote.isNotEmpty) {
          next[cardKey] = remote.take(kMaxProfessionsSelection).toList();
          state = state.copyWith(
            professionsByCard: next,
            isLoadingCard: false,
          );
          await _persistToPrefs(uid, next);
        } else {
          state = state.copyWith(isLoadingCard: false);
        }
      }
      return state.professionsForKey(cardKey);
    } catch (_) {
      state = state.copyWith(isLoadingCard: false);
      return state.professionsForKey(cardKey);
    }
  }

  Future<void> _persistToPrefs(
    String userId,
    Map<int, List<ProfessionItem>> data,
  ) async {
    final targetUid = userId.trim().isNotEmpty ? userId.trim() : 'default';
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode({
        for (final entry in data.entries)
          entry.key.toString(): entry.value.map((e) => e.toJson()).toList(),
      });
      await prefs.setString('$_prefsPrefix$targetUid', encoded);
    } catch (_) {}
  }

  Future<
      ({
        bool success,
        String? error,
        List<ProfessionItem> saved,
      })> saveProfessionsForCard(
    int cardKey,
    List<ProfessionItem> selected,
  ) async {
    final deduped = <ProfessionItem>[];
    final seenIds = <int>{};
    for (final item in selected) {
      if (item.id > 0 && seenIds.add(item.id)) {
        deduped.add(item.copyWith(position: deduped.length + 1));
      }
    }

    if (deduped.length < kMinProfessionsSelection) {
      const msg =
          'Please select at least $kMinProfessionsSelection professions';
      state = state.copyWith(errorMessage: msg);
      return (success: false, error: msg, saved: deduped);
    }
    if (deduped.length > kMaxProfessionsSelection) {
      const msg =
          'You can select a maximum of $kMaxProfessionsSelection professions';
      state = state.copyWith(errorMessage: msg);
      return (success: false, error: msg, saved: deduped);
    }

    _mutationEpoch++;
    final uid = state.userId.trim();
    state = state.copyWith(isSaving: true, clearErrorMessage: true);

    try {
      List<ProfessionItem> finalList = deduped;
      if (_shouldHitBackend && uid.isNotEmpty && cardKey > 0) {
        try {
          final remoteSaved = await _service.saveCardProfessions(
            userId: uid,
            cardId: cardKey,
            professionIds: deduped.map((e) => e.id).toList(),
          );
          if (remoteSaved.isNotEmpty) {
            finalList = remoteSaved;
          }
        } catch (backendErr) {
          final lowerErr = backendErr.toString().toLowerCase();
          final isMissingEndpoint = lowerErr.contains('404') ||
              lowerErr.contains('cannot put') ||
              lowerErr.contains('cannot post') ||
              lowerErr.contains('not found');
          if (!isMissingEndpoint || _serviceOverride != null) {
            rethrow;
          }
          // Live backend doesn't have /professions deployed yet: persist locally.
        }
      }

      final next = Map<int, List<ProfessionItem>>.from(
        state.professionsByCard,
      );
      next[cardKey] = finalList;
      state = state.copyWith(
        professionsByCard: next,
        isSaving: false,
        clearErrorMessage: true,
      );
      await _persistToPrefs(uid, next);
      return (success: true, error: null, saved: finalList);
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '').trim();
      state = state.copyWith(
        isSaving: false,
        errorMessage: msg.isNotEmpty ? msg : 'Failed to save professions.',
      );
      return (success: false, error: state.errorMessage, saved: deduped);
    }
  }

  /// Adds an inline profession pill/suggestion directly on Manage Card Details.
  /// Enforces the 3-item maximum and persists to backend automatically once 2+ are chosen.
  Future<
      ({
        bool added,
        bool hitMaxLimit,
        bool savedToBackend,
        String? error,
      })> addInlineProfession(int cardKey, ProfessionItem item) async {
    final current = List<ProfessionItem>.from(state.professionsForKey(cardKey));
    if (current.any((p) => p.id == item.id || p.name.toLowerCase() == item.name.toLowerCase())) {
      return (
        added: false,
        hitMaxLimit: false,
        savedToBackend: false,
        error: null,
      );
    }
    if (current.length >= kMaxProfessionsSelection) {
      return (
        added: false,
        hitMaxLimit: true,
        savedToBackend: false,
        error:
            'You can select a maximum of $kMaxProfessionsSelection professions',
      );
    }

    current.add(item.copyWith(position: current.length + 1));

    if (current.length >= kMinProfessionsSelection) {
      final res = await saveProfessionsForCard(cardKey, current);
      if (!res.success) {
        return (
          added: false,
          hitMaxLimit: false,
          savedToBackend: false,
          error: res.error,
        );
      }
      return (
        added: true,
        hitMaxLimit: false,
        savedToBackend: true,
        error: null,
      );
    }

    // 1st item draft stored locally until the required 2nd profession is added
    _mutationEpoch++;
    final next = Map<int, List<ProfessionItem>>.from(state.professionsByCard);
    next[cardKey] = current;
    state = state.copyWith(professionsByCard: next, clearErrorMessage: true);
    await _persistToPrefs(state.userId, next);
    return (
      added: true,
      hitMaxLimit: false,
      savedToBackend: false,
      error: null,
    );
  }

  /// Removes a profession tag inline on Manage Card Details.
  Future<({bool removed, bool savedToBackend, bool belowMinimum})>
      removeInlineProfession(int cardKey, ProfessionItem item) async {
    final current = List<ProfessionItem>.from(state.professionsForKey(cardKey));
    final initialLen = current.length;
    current.removeWhere(
      (p) => p.id == item.id || p.name.toLowerCase() == item.name.toLowerCase(),
    );
    if (current.length == initialLen) {
      return (removed: false, savedToBackend: false, belowMinimum: false);
    }

    if (current.length >= kMinProfessionsSelection) {
      final res = await saveProfessionsForCard(cardKey, current);
      return (
        removed: true,
        savedToBackend: res.success,
        belowMinimum: false,
      );
    }

    _mutationEpoch++;
    final next = Map<int, List<ProfessionItem>>.from(state.professionsByCard);
    next[cardKey] = current;
    state = state.copyWith(professionsByCard: next, clearErrorMessage: true);
    await _persistToPrefs(state.userId, next);
    return (
      removed: true,
      savedToBackend: false,
      belowMinimum: true,
    );
  }
}

final cardProfessionsProvider =
    NotifierProvider<CardProfessionsViewModel, CardProfessionsState>(
  CardProfessionsViewModel.new,
);
