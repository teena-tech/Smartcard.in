import 'package:smartcard_flutter/core/services/api_config.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartcard_flutter/core/database/local_data_source/profile_local_data_source.dart';
import 'package:smartcard_flutter/core/di/app_loading_notifier.dart';
import 'package:smartcard_flutter/core/di/avatar_sync_notifier.dart';
import 'package:smartcard_flutter/core/services/dio_client.dart';
import 'package:smartcard_flutter/core/services/location_helper.dart';
import 'package:smartcard_flutter/core/utils/local_media_store.dart';
import 'package:smartcard_flutter/core/utils/upload_url_resolver.dart';
import 'package:smartcard_flutter/features/customize_theme_screen/data/repositories/theme_repository.dart';
import 'package:smartcard_flutter/features/home_screen/presentation/viewmodel/dashboard_viewmodel.dart';
import 'package:smartcard_flutter/features/login_screen/data/repositories/auth_repository.dart';
import 'package:smartcard_flutter/features/login_screen/presentation/viewmodel/auth_viewmodel.dart';
import 'package:smartcard_flutter/features/profile_screen/data/models/user_model.dart';
import 'package:smartcard_flutter/features/profile_screen/data/repositories/user_repository.dart';
import 'package:smartcard_flutter/features/profile_screen/presentation/viewmodel/profile_viewmodel.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/data/models/card_model.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/data/models/video_item.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/data/repositories/card_repository.dart';


@immutable
class CardState {
  final List<CardModel> cards;
  final int currentIndex;
  final bool isLoading;
  final bool isBusy;
  final String? errorMessage;
  final String successMessage;
  final CardProfileDetails? selectedCardDetails;
  final String fallbackName;
  final String fallbackPhone;
  final String? fallbackEmail;
  final String activeUserId;

  const CardState({
    this.cards = const [],
    this.currentIndex = 0,
    this.isLoading = false,
    this.isBusy = false,
    this.errorMessage,
    this.successMessage = '',
    this.selectedCardDetails,
    this.fallbackName = '',
    this.fallbackPhone = '',
    this.fallbackEmail,
    this.activeUserId = '',
  });

  CardModel? get currentCard {
    if (cards.isEmpty) return null;
    if (currentIndex >= cards.length || currentIndex < 0) return cards.first;
    return cards[currentIndex];
  }

  CardModel? get primaryCard {
    if (cards.isEmpty) return null;
    return cards.firstWhere((c) => c.isPrimary, orElse: () => cards.first);
  }

  bool get isSaving => isBusy;
  bool get canSetSelectedAsPrimary => currentCard != null && !currentCard!.isPrimary;
  bool canDeleteCard(CardModel? card) =>
      card != null && !card.isOrganization && cards.length > 1 && !card.isPrimary;
  bool get canDeleteSelectedCard => canDeleteCard(currentCard);
  bool get isPrimaryCardSelected => currentCard?.isPrimary ?? false;
  bool get isSuspended => currentCard?.isSuspended ?? false;
  String get userId {
    if (currentCard != null && currentCard!.accountUserId > 0) {
      return currentCard!.accountUserId.toString();
    }
    return activeUserId;
  }
  void clearMessages() {}
  void setCurrentIndex(int index) {}
  void fetchCards(String id, {String? fallbackName, String fallbackPhone = '', String? fallbackEmail}) {}
  void toggleSuspensionForCardIndex(int index) {}
}

class CardViewModel extends Notifier<CardState> {
  final CardRepository _cardRepository;
  final UserRepository _userRepository;
  final ThemeRepository _themeRepository;

  CardViewModel([
    CardRepository? cardRepository,
    UserRepository? userRepository,
    ThemeRepository? themeRepository,
  ])  : _cardRepository = cardRepository ?? CardRepository(),
        _userRepository = userRepository ?? UserRepository(),
        _themeRepository = themeRepository ?? ThemeRepository();

  @override
  CardState build() {
    return _buildState();
  }

  CardState _buildState() {
    return CardState(
      cards: _cards,
      currentIndex: _currentIndex,
      isLoading: _isLoading,
      isBusy: _isBusy,
      errorMessage: _errorMessage,
      successMessage: _successMessage,
      selectedCardDetails: _selectedCardDetails,
      fallbackName: _fallbackName,
      fallbackPhone: _fallbackPhone,
      fallbackEmail: _fallbackEmail,
      activeUserId: _activeUserId,
    );
  }

  void _notify() {
    state = _buildState();
  }


  List<CardModel> _cards = [];
  int _currentIndex = 0;
  bool _isLoading = false;
  bool _isBusy = false;
  String? _errorMessage;
  String _successMessage = '';
  CardProfileDetails? _selectedCardDetails;

  String _fallbackName = '';
  String _fallbackPhone = '';
  String? _fallbackEmail;
  String _activeUserId = '';
  String _overrideUserId = '';
  final Map<int, bool> _suspendedOverrides = {};

  List<CardModel> get cards => _cards;
  int get currentIndex => _currentIndex;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String get successMessage => _successMessage;
  bool get isBusy => _isBusy;
  CardModel? get currentCard {
    if (_cards.isEmpty) return null;
    if (_currentIndex >= _cards.length || _currentIndex < 0) return _cards.first;
    return _cards[_currentIndex];
  }

  CardModel? get primaryCard {
    if (_cards.isEmpty) return null;
    return _cards.firstWhere((c) => c.isPrimary, orElse: () => _cards.first);
  }

  CardProfileDetails? get selectedCardDetails => _selectedCardDetails;

  Future<void> fetchCards(
    String userId, {
    String? fallbackName,
    String? fallbackPhone,
    String? fallbackEmail,
  }) async {
    if (userId.isNotEmpty) {
      _activeUserId = userId;
    }
    if (fallbackName != null && fallbackName.isNotEmpty) {
      _fallbackName = fallbackName;
    }
    if (fallbackPhone != null && fallbackPhone.isNotEmpty) {
      _fallbackPhone = fallbackPhone;
    }
    if (fallbackEmail != null && fallbackEmail.isNotEmpty) {
      _fallbackEmail = fallbackEmail;
    }

    _isLoading = true;
    _errorMessage = null;
    final suspendedOverrides = await _loadSuspendedOverrides(userId);
    if (_cards.isEmpty && userId.isNotEmpty) {
      final cachedCards = await _loadCachedCards(userId);
      if (cachedCards != null && cachedCards.isNotEmpty) {
        _cards = cachedCards
            .map((c) => c.copyWith(
                isSuspended: suspendedOverrides[c.workProfileId] ??
                    suspendedOverrides[c.cardId] ??
                    false))
            .toList();
        _isLoading = false;
        _notify();
      }
    }
    try {
      await ref.read(avatarSyncProvider.notifier).hydrateForUser(userId);
    } catch (_) {}
    // Only notify while loading if we have no cards yet (avoid empty flash during refresh)
    if (_cards.isEmpty) _notify();

    try {
      final fetchedCards = await _cardRepository.getCards(
        userId,
        fallbackName: _fallbackName,
        fallbackPhone: _fallbackPhone,
        fallbackEmail: _fallbackEmail,
      );
      if (fetchedCards.isNotEmpty) {
        _cards = fetchedCards
            .map((c) => c.copyWith(
                isSuspended: suspendedOverrides[c.workProfileId] ??
                    suspendedOverrides[c.cardId] ??
                    false))
            .toList();
      }
      if (_cards.isNotEmpty) {
        final futures = _cards.map((card) async {
          final cardUid = card.accountUserId > 0 ? card.accountUserId.toString() : userId;
          CardProfileDetails? details;
          Map<String, dynamic>? theme;

          await Future.wait([
            () async {
              try {
                details = await _userRepository.getCardProfileDetails(
                  cardUid,
                  workProfileId: card.workProfileId,
                );
                if (details != null) {
                  await _resolveCardGalleryAndVideos(
                    cardUid,
                    details!,
                    card.workProfileId,
                    queryVideoEndpoint: false,
                  );
                }
              } catch (_) {}
            }(),
            () async {
              try {
                theme = await _themeRepository.getTheme(
                  userId,
                  workProfileId: card.workProfileId,
                );
              } catch (_) {}
            }(),
          ]);

          var updatedCard = card;
          if (details != null) {
            final name = '${details!.firstName} ${details!.lastName}'.trim();
            final companyName = details!.companyName.trim();
            
            // Recalculate tab label and caption name
            final cardNo = card.cardNo;
            final tabLabel = companyName.isNotEmpty 
                ? companyName 
                : (name.isNotEmpty 
                    ? name 
                    : (card.name.isNotEmpty ? card.name : 'Card $cardNo'));
            final captionName = companyName.isNotEmpty ? companyName : (name.isNotEmpty ? name : tabLabel);

            updatedCard = updatedCard.copyWith(
              name: name.isNotEmpty ? name : updatedCard.name,
              companyName: companyName,
              designation: details!.designation,
              companyLogo: details!.companyLogoName.isNotEmpty
                  ? details!.companyLogoName
                  : updatedCard.companyLogo,
              profileImageName: details!.profileImageName.isNotEmpty ? details!.profileImageName : updatedCard.profileImageName,
              tabLabel: tabLabel,
              captionName: captionName,
            );
          }
          if (theme != null) {
            final bgImage = theme!['bg_image']?.toString();
            final bgColor = theme!['bg_color']?.toString();
            final textColor = theme!['text_color']?.toString();
            final bgImageColor = theme!['bg_image_color']?.toString();
            final opacity = theme!['opacity']?.toString();
            final templateId = theme!['template_id']?.toString();
            final templateKey = theme!['template_key']?.toString();

            updatedCard = updatedCard.copyWith(
              backgroundImage: bgImage,
              backgroundColor: bgColor,
              textColor: textColor,
              bgImageColor: bgImageColor,
              opacity: opacity,
              templateId: templateId,
              templateKey: templateKey,
            );
          }
          final localLocSource = ProfileLocalDataSource();
          final bool isLocCleared =
              await localLocSource.isBusinessLocationCleared(
            cardUid,
            workProfileId: card.workProfileId,
          );
          final BusinessLocationData? resolvedLoc = isLocCleared
              ? null
              : (details?.businessLocation ??
                  card.businessLocation ??
                  await localLocSource.getBusinessLocation(
                    cardUid,
                    workProfileId: card.workProfileId,
                  ));
          // Strictly honor manual local suspension state so cards never auto-suspend or auto-unsuspend.
          final bool? manualOverride =
              suspendedOverrides[card.workProfileId] ??
              suspendedOverrides[card.cardId];
          final bool resolvedSuspended = manualOverride ?? false;
          updatedCard = updatedCard.copyWith(
            isSuspended: resolvedSuspended,
            businessLocation: resolvedLoc,
            clearBusinessLocation: isLocCleared,
          );
          return updatedCard;
        }).toList();

        _cards = await Future.wait(futures);
        await _cacheCardsLocally(userId, _cards);

        // Load active card details
        final safeIdx = _currentIndex.clamp(0, _cards.length - 1);
        _currentIndex = safeIdx;
        await _loadDetailedProfile(_cards[safeIdx]);
        if (_selectedCardDetails != null) {
          _selectedCardDetails!.isSuspended = _cards[safeIdx].isSuspended;
        }

        // Keep AvatarSyncNotifier aware of primary card image when not explicitly cleared
        final primaryImg = primaryCard?.profileImageName?.trim() ?? '';
        if (primaryImg.isNotEmpty) {
          try {
            await ref
                .read(avatarSyncProvider.notifier)
                .syncFromServer(primaryImg, userId: userId);
          } catch (_) {}
        }
      }
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      _notify();
    }
  }

  Future<void> _loadDetailedProfile(CardModel card) async {
    final targetUserId = card.accountUserId > 0 ? card.accountUserId.toString() : userId;
    try {
      final details = await _userRepository.getCardProfileDetails(
        targetUserId,
        workProfileId: card.workProfileId,
      );
      if (details != null) {
        final localSource = ProfileLocalDataSource();
        final bool isLocCleared = await localSource.isBusinessLocationCleared(
          targetUserId,
          workProfileId: card.workProfileId,
        );
        if (isLocCleared) {
          details.businessLocation = null;
        } else if (details.businessLocation != null) {
          unawaited(
            localSource.saveBusinessLocation(
              targetUserId,
              details.businessLocation!,
              workProfileId: card.workProfileId,
            ),
          );
        } else {
          details.businessLocation = await localSource.getBusinessLocation(
            targetUserId,
            workProfileId: card.workProfileId,
          );
        }
        await _resolveCardGalleryAndVideos(
          targetUserId,
          details,
          card.workProfileId,
          queryVideoEndpoint: true,
        );
        details.isSuspended = card.isSuspended;
        _selectedCardDetails = details;
      } else {
        await _createFallbackCardDetailsWithCache(card, targetUserId);
      }
    } catch (_) {
      await _createFallbackCardDetailsWithCache(card, targetUserId);
    }
  }

  Future<void> _resolveCardGalleryAndVideos(
    String targetUserId,
    CardProfileDetails details,
    int workProfileId, {
    bool queryVideoEndpoint = true,
  }) async {
    final cachedGallery = await _loadCachedGallery(targetUserId, workProfileId);
    final galleryCleared = await _isGalleryExplicitlyCleared(targetUserId, workProfileId);
    final cachedVideos = await _loadCachedVideos(targetUserId, workProfileId);
    final videosCleared = await _isVideosExplicitlyCleared(targetUserId, workProfileId);

    if (!galleryCleared && cachedGallery != null && cachedGallery.isNotEmpty) {
      details.existingPhotos = _mergeUniquePhotos(details.existingPhotos, cachedGallery);
    }
    if (!videosCleared && details.videos.isEmpty && cachedVideos != null && cachedVideos.isNotEmpty) {
      details.videos = cachedVideos;
    }

    try {
      final galleryData = await _userRepository.getUserGallery(
        targetUserId,
        workProfileId: workProfileId,
      );
      if (galleryData != null) {
        final remotePhotos = extractGalleryPhotos(galleryData);
        if (remotePhotos.isNotEmpty) {
          // Keep any still-present local fallback files only if server doesn't have entries yet,
          // otherwise trust server remote filenames.
          details.existingPhotos = remotePhotos;
          await _cacheGalleryLocally(targetUserId, workProfileId, details.existingPhotos, cleared: false);
        } else if (galleryCleared) {
          details.existingPhotos = [];
        }

        final existingMap = {for (final v in details.videos) v.url: v};
        var remoteVideos = _extractVideoItems(galleryData, existingMap: existingMap);

        if (remoteVideos.isEmpty && queryVideoEndpoint) {
          final videoEndpointData = await _userRepository.getVideoGallery(
            targetUserId,
            workProfileId: workProfileId,
          );
          if (videoEndpointData != null) {
            remoteVideos = _extractVideoItems(videoEndpointData, existingMap: existingMap);
          }
        }

        if (remoteVideos.isNotEmpty) {
          details.videos = remoteVideos;
          await _cacheVideosLocally(targetUserId, workProfileId, details.videos, cleared: false);
        } else if (videosCleared) {
          details.videos = [];
          await _cacheVideosLocally(targetUserId, workProfileId, const [], cleared: true);
        }
      }
    } catch (_) {}
  }

  static List<VideoItem> _extractVideoItems(
    dynamic payload, {
    Map<String, VideoItem> existingMap = const {},
  }) {
    if (payload == null) return [];
    final rawData = (payload is Map && payload['data'] is Map) ? payload['data'] as Map : payload;
    if (rawData is! Map) return [];

    final videosList = rawData['videos'];
    if (videosList is List && videosList.isNotEmpty) {
      return videosList
          .map((e) {
            if (e is Map<String, dynamic>) return VideoItem.fromJson(e);
            if (e is Map) return VideoItem.fromJson(Map<String, dynamic>.from(e));
            return VideoItem.fromUrl(e.toString());
          })
          .where((v) => v.url.trim().isNotEmpty && v.url.trim().toLowerCase() != 'null')
          .toList();
    }

    final youtubeList = rawData['youtube_links'] ?? rawData['youtube'] ?? rawData['links'];
    if (youtubeList is List && youtubeList.isNotEmpty) {
      final urls = youtubeList
          .map((e) {
            if (e is Map) {
              return (e['url'] ?? e['link'] ?? e['embed_url'] ?? '').toString().trim();
            }
            return e.toString().trim();
          })
          .where((e) => e.isNotEmpty && e.toLowerCase() != 'null' && e != '[object Object]')
          .toList();
      if (urls.isNotEmpty) {
        return urls.map((u) => existingMap[u] ?? VideoItem.fromUrl(u)).toList();
      }
    }
    return [];
  }

  Future<void> _createFallbackCardDetailsWithCache(CardModel card, String targetUserId) async {
    _createFallbackCardDetails(card);
    final cachedGallery = await _loadCachedGallery(targetUserId, card.workProfileId);
    final galleryCleared = await _isGalleryExplicitlyCleared(targetUserId, card.workProfileId);
    final cachedVideos = await _loadCachedVideos(targetUserId, card.workProfileId);
    final videosCleared = await _isVideosExplicitlyCleared(targetUserId, card.workProfileId);

    if (_selectedCardDetails != null) {
      if (!galleryCleared && cachedGallery != null && cachedGallery.isNotEmpty) {
        _selectedCardDetails!.existingPhotos = cachedGallery;
      }
      if (!videosCleared && cachedVideos != null && cachedVideos.isNotEmpty) {
        _selectedCardDetails!.videos = cachedVideos;
      }
      _selectedCardDetails!.businessLocation ??=
          await ProfileLocalDataSource().getBusinessLocation(
        targetUserId,
        workProfileId: card.workProfileId,
      );
    }
  }

  void _createFallbackCardDetails(CardModel card) {
    _selectedCardDetails = CardProfileDetails(
      firstName: card.name,
      companyName: card.companyName,
      email: card.email ?? '',
      phone: card.phone,
      profileImageName: card.profileImageName ?? '',
      companyLogoName: card.companyLogo ?? '',
    );
  }

  Future<void> setCurrentIndex(int index, {bool loadDetails = true}) async {
    if (index >= 0 && index < _cards.length) {
      _currentIndex = index;
      if (!loadDetails) {
        _notify();
        return;
      }
      final targetCard = _cards[index];
      final targetUid = targetCard.accountUserId > 0
          ? targetCard.accountUserId.toString()
          : userId;
      await _createFallbackCardDetailsWithCache(targetCard, targetUid);
      _isLoading = false;
      _errorMessage = null;
      _notify();
      await _loadDetailedProfile(targetCard);
      _notify();
    }
  }

  Future<void> setCurrentCardById(String? cardId) async {
    if (cardId == null) return;
    final index = _cards.indexWhere((c) => c.userId.toString() == cardId || c.cardId.toString() == cardId);
    if (index >= 0) {
      await setCurrentIndex(index);
    }
  }

  Future<void> init({
    required String userId,
    required String fallbackName,
    required String fallbackPhone,
    String? fallbackEmail,
  }) async {
    if (userId.isNotEmpty) {
      _activeUserId = userId;
    }
    _fallbackName = fallbackName;
    _fallbackPhone = fallbackPhone;
    _fallbackEmail = fallbackEmail;
    await fetchCards(
      userId,
      fallbackName: fallbackName,
      fallbackPhone: fallbackPhone,
      fallbackEmail: fallbackEmail,
    );
  }

  void nextCard() {
    if (_cards.isEmpty) return;
    _currentIndex = (_currentIndex + 1) % _cards.length;
    _notify();
  }

  void prevCard() {
    if (_cards.isEmpty) return;
    _currentIndex = (_currentIndex - 1 + _cards.length) % _cards.length;
    _notify();
  }

  // --- STUBS for Manage Cards Screen (Ported from legacy UI) ---
  bool get isSaving => _isBusy;
  bool get canSetSelectedAsPrimary => currentCard != null && !currentCard!.isPrimary;
  bool canDeleteCard(CardModel? card) =>
      card != null && !card.isOrganization && _cards.length > 1 && !card.isPrimary;
  bool get canDeleteSelectedCard => canDeleteCard(currentCard);
  bool get isPrimaryCardSelected => currentCard?.isPrimary ?? false;
  bool get isSuspended => currentCard?.isSuspended ?? false;
  String get userId {
    if (currentCard != null && currentCard!.accountUserId > 0) {
      return currentCard!.accountUserId.toString();
    }
    for (final c in _cards) {
      if (c.accountUserId > 0) return c.accountUserId.toString();
    }
    return _activeUserId;
  }

  void clearMessages() {
    _errorMessage = null;
    _successMessage = '';
    _notify();
  }
  void openSection(String sectionId) {}
  void closeSection({bool keepChanges = false}) {}
  Future<void> handleAddMoreCard(BuildContext context, {UserModel? masterProfile}) async {
    final bool? confirmCreate = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Create New Card'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 130,
              height: 105,
              child: Lottie.asset(
                'assets/lottie/share_card.json',
                fit: BoxFit.contain,
                repeat: true,
              ),
            ),
            const SizedBox(height: 8),
            const Text('Do you want to create a new smart card profile?'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('No', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Yes'),
          ),
        ],
      ),
    );

    if (confirmCreate != true) return;

    _isBusy = true;
    _errorMessage = null;
    _notify();

    try {
      final activeUserIdStr = userId.isNotEmpty ? userId : (masterProfile?.id ?? '');
      final activeUserId = int.tryParse(activeUserIdStr) ?? 0;

      final defaultFirstName = (masterProfile?.firstName != null && masterProfile!.firstName!.trim().isNotEmpty)
          ? masterProfile.firstName!.trim()
          : (_selectedCardDetails?.firstName ?? 'New');
      final defaultLastName = (masterProfile?.lastName != null && masterProfile!.lastName!.trim().isNotEmpty)
          ? masterProfile.lastName!.trim()
          : (_selectedCardDetails?.lastName ?? 'User');
      final defaultProfileImg = (masterProfile?.profileImage != null && masterProfile!.profileImage!.trim().isNotEmpty)
          ? masterProfile.profileImage!.trim()
          : (_selectedCardDetails?.profileImageName ?? '');
      final defaultCompany = _selectedCardDetails?.companyName ?? '';
      final defaultDesignation = _selectedCardDetails?.designation ?? '';
      final defaultLogo = _selectedCardDetails?.companyLogoName ?? '';
      final defaultWebsites = _selectedCardDetails?.website != null 
          ? List<Map<String, String>>.from(_selectedCardDetails!.website.map((w) => Map<String, String>.from(w)))
          : <Map<String, String>>[];

      // 1. Instantly create local CardModel pre-filled with existing profile name and image
      final newCardNo = _cards.length + 1;
      final newCard = CardModel(
        userId: activeUserId,
        cardId: DateTime.now().millisecondsSinceEpoch % 1000000,
        workProfileId: DateTime.now().millisecondsSinceEpoch % 1000000,
        accountUserId: activeUserId,
        cardNo: newCardNo,
        name: '$defaultFirstName $defaultLastName'.trim().isNotEmpty 
            ? '$defaultFirstName $defaultLastName'.trim() 
            : 'Card $newCardNo',
        companyName: defaultCompany,
        phone: masterProfile?.phone ?? _selectedCardDetails?.phone ?? '',
        email: masterProfile?.email ?? _selectedCardDetails?.email ?? '',
        designation: defaultDesignation,
        companyLogo: defaultLogo.isNotEmpty ? defaultLogo : null,
        qrCode: '${ApiConfig.publicWebBaseUrl}/?sc=$newCardNo',
        tabLabel: 'Card $newCardNo',
        captionName: 'Card $newCardNo',
        isPrimary: false,
        isTemporary: false,
        backgroundImage: null,
        profileImageName: defaultProfileImg,
      );

      _cards.add(newCard);
      _currentIndex = _cards.length - 1;
      _notify();

      // 2. Persist to backend API in background
      if (activeUserIdStr.isNotEmpty) {
        final newCardPayload = {
          'first_name': defaultFirstName,
          'last_name': defaultLastName,
          'phone': masterProfile?.phone ?? _selectedCardDetails?.phone ?? '',
          'email': masterProfile?.email ?? _selectedCardDetails?.email ?? '',
          'designation': defaultDesignation,
          'company_name': defaultCompany,
          'company_address': _selectedCardDetails?.companyAddress ?? '',
          'company_pincode': _selectedCardDetails?.companyPincode ?? '',
          'company_city_id': _selectedCardDetails?.companyCityId ?? '',
          'company_state_id': _selectedCardDetails?.companyStateId ?? '',
          'company_city': _selectedCardDetails?.companyCity ?? '',
          'company_state': _selectedCardDetails?.companyState ?? '',
          'company_district': _selectedCardDetails?.companyDistrict ?? '',
          'company_email': _selectedCardDetails?.companyEmails ?? [],
          'company_phone': masterProfile?.phone != null && masterProfile!.phone!.isNotEmpty ? [masterProfile.phone!] : [],
          'whatsapp_number': _selectedCardDetails?.whatsappNumbers ?? [],
          'facebook_link': _selectedCardDetails?.fbLink ?? '',
          'instagram_link': _selectedCardDetails?.instaLink ?? '',
          'linkedin_link': _selectedCardDetails?.linkedin ?? '',
          'twitter_link': _selectedCardDetails?.xLink ?? '',
          'website': defaultWebsites,
          'description': _selectedCardDetails?.aboutCompany ?? '',
          'youtube_links': _selectedCardDetails?.youtubeLinks ?? [],
          'profile_image': defaultProfileImg,
          'company_logo': defaultLogo,
        };

        try {
          final createdRes = await _userRepository.createUserAdditionalCard(
            activeUserIdStr,
            newCardPayload,
          );
          _successMessage = 'New card created successfully!';
          await fetchCards(activeUserIdStr);
          if (_cards.isNotEmpty) {
            final createdWpId = _extractCreatedWorkProfileId(createdRes);
            final createdIdx = createdWpId != null
                ? _cards.indexWhere(
                    (c) => c.workProfileId == createdWpId || c.cardId == createdWpId,
                  )
                : -1;
            _currentIndex = createdIdx >= 0 ? createdIdx : _cards.length - 1;
            await _loadDetailedProfile(_cards[_currentIndex]);
            if (_selectedCardDetails != null) {
              _selectedCardDetails!.isSuspended = _cards[_currentIndex].isSuspended;
            }
          }
        } catch (apiErr) {
          debugPrint('Backend sync note: $apiErr');
        }
      }

      if (context.mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('New card created successfully!'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      _errorMessage = 'Failed to create card: $e';
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to create card: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      _isBusy = false;
      _notify();
    }
  }

  Future<bool> handleDuplicateCard(CardModel card) async {
    // existing method unchanged
    _isBusy = true;
    _errorMessage = null;
    _notify();
    
    try {
      final details = await _userRepository.getCardProfileDetails(
        userId,
        workProfileId: card.workProfileId,
      );
      if (details == null) throw Exception('Failed to load card details for duplication');
      
      final duplicatePayload = {
        'first_name': '${details.firstName} (Copy)',
        'last_name': details.lastName,
        'phone': details.phone,
        'email': details.email,
        'designation': details.designation,
        'company_name': details.companyName,
        'company_address': details.companyAddress,
        'company_email': details.companyEmails,
        'company_phone': details.contactNumbers,
        'whatsapp_number': details.whatsappNumbers,
        'facebook_link': details.fbLink,
        'instagram_link': details.instaLink,
        'linkedin_link': details.linkedin,
        'twitter_link': details.xLink,
        'website': details.website,
        'description': details.aboutCompany,
        'youtube_links': details.youtubeLinks,
      };

      await _userRepository.createUserAdditionalCard(userId, duplicatePayload);
      _successMessage = 'Card duplicated successfully!';
      await fetchCards(userId);
      return true;
    } catch (e) {
      _errorMessage = 'Failed to duplicate card: $e';
      return false;
    } finally {
      _isBusy = false;
      _notify();
    }
  }

  // Clone current card wrapper
  Future<bool> cloneCurrentCard(BuildContext context) async {
    if (currentCard == null) return false;
    return await handleDuplicateCard(currentCard!);
  }


  Future<void> handleSetPrimaryCard() async {
    if (currentCard == null) return;
    final targetWorkProfileId = currentCard!.workProfileId;
    final targetUserId = userId;
    if (targetUserId.isEmpty || targetWorkProfileId <= 0) return;

    _isBusy = true;
    _errorMessage = null;
    _notify();
    AppLoadingService.instance.startTask();
    try {
      await _userRepository.setUserPrimaryCard(targetUserId, targetWorkProfileId, {});
      
      // Update local cards list primary flags immediately
      _cards = _cards.map((c) {
        return c.copyWith(isPrimary: c.workProfileId == targetWorkProfileId);
      }).toList();

      _successMessage = 'Primary card updated successfully!';
      
      await fetchCards(targetUserId);

      final newIndex = _cards.indexWhere((c) => c.workProfileId == targetWorkProfileId);
      if (newIndex >= 0) {
        _currentIndex = newIndex;
        await _loadDetailedProfile(_cards[_currentIndex]);
      }
    } catch (e) {
      _errorMessage = 'Failed to set primary card: $e';
    } finally {
      _isBusy = false;
      _notify();
      AppLoadingService.instance.endTask();
    }
  }

  Future<bool> deleteCardAtIndex(int index) async {
    if (index < 0 || index >= _cards.length) return false;
    final targetCard = _cards[index];
    if (!canDeleteCard(targetCard)) return false;

    _isBusy = true;
    _errorMessage = null;
    _notify();
    try {
      final ownerId = targetCard.accountUserId > 0
          ? targetCard.accountUserId.toString()
          : userId;
      final storageUid = _activeUserId.isNotEmpty ? _activeUserId : ownerId;
      await _userRepository.deleteUserAdditionalCard(
        ownerId,
        targetCard.cardId,
        {},
      );
      if (targetCard.workProfileId > 0) {
        await _removeSuspendedOverride(storageUid, targetCard.workProfileId);
      }
      _successMessage = 'Card deleted successfully!';
      _currentIndex = 0;
      await fetchCards(storageUid);
      if (_cards.isNotEmpty) {
        _currentIndex = 0;
        await _loadDetailedProfile(_cards[0]);
        if (_selectedCardDetails != null) {
          _selectedCardDetails!.isSuspended = _cards[0].isSuspended;
        }
      }
      return true;
    } catch (e) {
      _errorMessage = 'Failed to delete card: $e';
      return false;
    } finally {
      _isBusy = false;
      _notify();
    }
  }

  Future<bool> handleDeleteCard() async {
    if (currentCard == null) return false;
    return deleteCardAtIndex(_currentIndex);
  }

  Future<void> _toggleSuspensionAtIndex(int index) async {
    if (index < 0 || index >= _cards.length) return;
    final targetCard = _cards[index];
    _isBusy = true;
    _errorMessage = null;
    _notify();
    try {
      final newSuspendedState = !targetCard.isSuspended;
      final ownerId = targetCard.accountUserId > 0
          ? targetCard.accountUserId.toString()
          : userId;
      final storageUid = _activeUserId.isNotEmpty ? _activeUserId : ownerId;
      if (targetCard.workProfileId > 0) {
        await _userRepository.updateCardSuspension(
          ownerId,
          targetCard.workProfileId,
          isSuspended: newSuspendedState,
        );
      } else {
        await _userRepository.updateCardProfileDetails(
          ownerId,
          {'is_suspended': newSuspendedState ? 1 : 0},
          workProfileId: targetCard.workProfileId,
        );
      }

      final overrideKey = targetCard.workProfileId > 0
          ? targetCard.workProfileId
          : targetCard.cardId;
      if (overrideKey > 0) {
        await _saveSuspendedOverride(
          storageUid,
          overrideKey,
          newSuspendedState,
        );
      }

      final updatedCard = targetCard.copyWith(isSuspended: newSuspendedState);
      _cards[index] = updatedCard;
      if (_currentIndex == index && _selectedCardDetails != null) {
        _selectedCardDetails!.isSuspended = newSuspendedState;
      }
      if (storageUid.isNotEmpty && _cards.isNotEmpty) {
        await _cacheCardsLocally(storageUid, _cards);
      }

      _successMessage = newSuspendedState
          ? 'Card suspended successfully!'
          : 'Card reactivated successfully!';
    } catch (e) {
      _errorMessage = 'Failed to toggle suspension: $e';
    } finally {
      _isBusy = false;
      _notify();
    }
  }

  Future<void> handleToggleSuspension() async {
    if (currentCard == null) return;
    await _toggleSuspensionAtIndex(_currentIndex);
  }

  Future<void> toggleSuspensionForCardIndex(int index) async {
    await _toggleSuspensionAtIndex(index);
  }

  /// Marks the card at [index] as the sole primary card and moves it to index 0
  /// so both Smart Card List (MY CARDS) and Home Screen show it first.
  Future<bool> setPrimaryCard(int index) async {
    if (index < 0 || index >= _cards.length) return false;
    final target = _cards[index];
    if (target.isPrimary && index == 0) return true;

    _isBusy = true;
    _errorMessage = null;
    _notify();
    try {
      final targetId = target.workProfileId > 0 ? target.workProfileId : target.cardId;
      final ownerId = target.accountUserId > 0 ? target.accountUserId.toString() : userId;
      await _userRepository.setUserPrimaryCard(
        ownerId,
        targetId,
        {
          'work_profile_id': target.workProfileId,
          'card_id': target.cardId,
        },
      );

      final updatedPrimary = target.copyWith(isPrimary: true);
      final others = <CardModel>[];
      for (int i = 0; i < _cards.length; i++) {
        if (i != index) {
          others.add(_cards[i].copyWith(isPrimary: false));
        }
      }
      _cards = [updatedPrimary, ...others];
      _currentIndex = 0;

      final storageUid = _activeUserId.isNotEmpty ? _activeUserId : ownerId;
      if (storageUid.isNotEmpty) {
        await _cacheCardsLocally(storageUid, _cards);
      }

      _successMessage = 'Primary Smart Card updated!';
      return true;
    } catch (e) {
      _errorMessage = 'Failed to set primary card: $e';
      return false;
    } finally {
      _isBusy = false;
      _notify();
    }
  }

  void clearProfileImage() {
    if (_cards.isNotEmpty && _currentIndex >= 0 && _currentIndex < _cards.length) {
      _cards[_currentIndex] = _cards[_currentIndex].copyWith(profileImageName: '');
    }
    if (_selectedCardDetails != null) {
      _selectedCardDetails!.profileImageName = '';
    }
    if (userId.isNotEmpty && _cards.isNotEmpty) {
      unawaited(_cacheCardsLocally(userId, _cards));
    }
    UploadUrlResolver.bustCache();
    _notify();
  }

  /// Syncs a newly uploaded/updated profile image URL from another ViewModel
  /// (e.g., ProfileViewModel) into all matching cards & selectedCardDetails immediately.
  void applySyncedProfileImage(String newImage, {int? targetWorkProfileId}) {
    final clean = newImage.trim();
    if (_cards.isNotEmpty) {
      if (targetWorkProfileId != null) {
        final idx = _cards.indexWhere((c) => c.workProfileId == targetWorkProfileId);
        if (idx >= 0) {
          _cards[idx] = _cards[idx].copyWith(profileImageName: clean);
        }
      } else {
        _cards = _cards.map((c) => c.copyWith(profileImageName: clean)).toList();
      }
    }
    if (_selectedCardDetails != null &&
        (targetWorkProfileId == null ||
            currentCard?.workProfileId == targetWorkProfileId)) {
      _selectedCardDetails!.profileImageName = clean;
    }
    if (userId.isNotEmpty && _cards.isNotEmpty) {
      unawaited(_cacheCardsLocally(userId, _cards));
    }
    _notify();
  }

  /// Syncs a newly saved Google Map business location into the active card details.
  void applySyncedBusinessLocation(
    BusinessLocationData location, {
    int? targetWorkProfileId,
  }) {
    if (_selectedCardDetails != null &&
        (targetWorkProfileId == null ||
            currentCard?.workProfileId == targetWorkProfileId ||
            currentCard?.isPrimary == true)) {
      _selectedCardDetails!.businessLocation = location;
      _notify();
    }
  }

  /// Saves pinned Google Map location for the currently active card via
  /// PUT /api/v1/users/:userId/profile with exact `{ "businessLocation": ... }`.
  Future<bool> updateBusinessLocation(BusinessLocationData location) async {
    final activeCard = currentCard;
    final targetUserId = (activeCard != null && activeCard.accountUserId > 0)
        ? activeCard.accountUserId.toString()
        : userId;
    if (targetUserId.trim().isEmpty) {
      unawaited(DioClient.triggerSessionExpiredRedirect());
      return false;
    }

    final int? wpId =
        (activeCard != null && activeCard.workProfileId > 0)
            ? activeCard.workProfileId
            : null;

    _isBusy = true;
    _errorMessage = null;
    _notify();

    try {
      await _userRepository.updateUserProfile(
        targetUserId,
        location.toPayload(),
        workProfileId: wpId,
      );

      final localSource = ProfileLocalDataSource();
      await localSource.saveBusinessLocation(
        targetUserId,
        location,
        workProfileId: wpId,
      );
      if (activeCard == null || activeCard.isPrimary || _cards.length <= 1) {
        await localSource.saveBusinessLocation(targetUserId, location);
        if (wpId != null && wpId > 0) {
          try {
            await _userRepository.updateUserProfile(
              targetUserId,
              location.toPayload(),
            );
          } catch (_) {}
        }
        try {
          final profileVm = ref.read(profileViewModelProvider.notifier);
          profileVm.applySyncedBusinessLocation(location);
          final existingUser = profileVm.user;
          if (existingUser != null) {
            final synced = existingUser.copyWith(businessLocation: location);
            ref.read(authViewModelProvider.notifier).updateUser(synced);
            unawaited(localSource.saveUser(synced));
          }
        } catch (_) {}
      }

      if (_cards.isNotEmpty &&
          _currentIndex >= 0 &&
          _currentIndex < _cards.length) {
        _cards[_currentIndex] =
            _cards[_currentIndex].copyWith(businessLocation: location);
        await _cacheCardsLocally(targetUserId, _cards);
      }

      if (_selectedCardDetails != null) {
        _selectedCardDetails!.businessLocation = location;
      }
      _successMessage = 'Business location saved successfully!';
      return true;
    } catch (e) {
      _errorMessage = 'Failed to save business location: $e';
      return false;
    } finally {
      _isBusy = false;
      _notify();
    }
  }

  /// Clears pinned Map Location for the currently active card directly.
  Future<bool> clearBusinessLocation() async {
    final activeCard = currentCard;
    final targetUserId = (activeCard != null && activeCard.accountUserId > 0)
        ? activeCard.accountUserId.toString()
        : userId;
    if (targetUserId.trim().isEmpty) {
      unawaited(DioClient.triggerSessionExpiredRedirect());
      return false;
    }

    final int? wpId =
        (activeCard != null && activeCard.workProfileId > 0)
            ? activeCard.workProfileId
            : null;

    _isBusy = true;
    _errorMessage = null;
    _notify();

    try {
      await _userRepository.updateUserProfile(
        targetUserId,
        <String, dynamic>{
          'businessLocation': null,
          'business_location': null,
        },
        workProfileId: wpId,
      );

      final localSource = ProfileLocalDataSource();
      await localSource.clearBusinessLocation(targetUserId, workProfileId: wpId);
      if (activeCard == null || activeCard.isPrimary || _cards.length <= 1) {
        await localSource.clearBusinessLocation(targetUserId);
        if (wpId != null && wpId > 0) {
          try {
            await _userRepository.updateUserProfile(
              targetUserId,
              <String, dynamic>{
                'businessLocation': null,
                'business_location': null,
              },
            );
          } catch (_) {}
        }
      }

      if (_cards.isNotEmpty &&
          _currentIndex >= 0 &&
          _currentIndex < _cards.length) {
        _cards[_currentIndex] =
            _cards[_currentIndex].copyWith(clearBusinessLocation: true);
        await _cacheCardsLocally(targetUserId, _cards);
      }

      if (_selectedCardDetails != null) {
        _selectedCardDetails!.businessLocation = null;
      }
      _successMessage = 'Map location cleared!';
      return true;
    } catch (e) {
      _errorMessage = 'Failed to clear map location: $e';
      return false;
    } finally {
      _isBusy = false;
      _notify();
    }
  }

  Future<Map<String, dynamic>?> fetchPincodeDetails(String pincode) async {
    try {
      final authRepo = AuthRepository();
      return await authRepo.fetchPincodeDetails(pincode);
    } catch (e) {
      debugPrint('Error fetching pincode: $e');
      return null;
    }
  }

  /// Extracts gallery photo strings or filenames from heterogeneous API responses.
  static List<String> extractGalleryPhotos(dynamic galleryData) {
    if (galleryData == null) return [];

    dynamic raw = galleryData;
    if (raw is Map && raw.containsKey('data')) {
      final inner = raw['data'];
      if (inner is Map || inner is List || inner is String) {
        raw = inner;
      }
    }
    if (raw is Map && raw['gallery'] is Map) {
      final nested = raw['gallery'] as Map;
      raw = nested['photos'] ?? nested['images'] ?? nested['urls'] ?? [];
    } else if (raw is Map) {
      raw = raw['photos'] ??
          raw['gallery'] ??
          raw['images'] ??
          raw['uploaded'] ??
          raw['files'] ??
          [];
    }

    String extractSingle(dynamic item) {
      if (item == null) return '';
      if (item is Map) {
        return (item['url'] ??
                item['filename'] ??
                item['photo'] ??
                item['image'] ??
                item['path'] ??
                item['name'] ??
                '')
            .toString()
            .trim();
      }
      return item.toString().trim();
    }

    bool isValidEntry(String val) =>
        val.isNotEmpty &&
        val.toLowerCase() != 'null' &&
        val.toLowerCase() != 'undefined' &&
        val != '[object Object]';

    if (raw is List) {
      return raw.map(extractSingle).where(isValidEntry).toList();
    }
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          return decoded.map(extractSingle).where(isValidEntry).toList();
        }
      } catch (_) {}
      final single = extractSingle(raw);
      return isValidEntry(single) ? [single] : [];
    }
    return [];
  }

  static List<String> _mergeUniquePhotos(
    List<String> existing,
    List<String> additions,
  ) {
    final merged = <String>[];
    final seen = <String>{};
    for (final item in [...existing, ...additions]) {
      final clean = item.trim();
      if (clean.isEmpty) continue;
      final canonical = UploadUrlResolver.stripCacheBuster(clean);
      if (seen.add(canonical)) {
        merged.add(clean);
      }
    }
    return merged;
  }

  Future<void> handleUploadGalleryImages(List<XFile> newFiles) async {
    _isBusy = true;
    _errorMessage = null;
    _notify();
    AppLoadingService.instance.startTask();
    try {
      final targetWorkProfileId = currentCard?.workProfileId;
      final targetUid = (currentCard != null && currentCard!.accountUserId > 0)
          ? currentCard!.accountUserId.toString()
          : userId;
      final previousPhotos =
          List<String>.from(_selectedCardDetails?.existingPhotos ?? []);

      // Copy temporary/cache picked files into durable app documents dir
      final durableFiles = <XFile>[];
      final durablePaths = <String>[];
      for (final f in newFiles) {
        final durablePath = await LocalMediaStore.persistPickedMedia(
          f.path,
          category: 'gallery',
        );
        durablePaths.add(durablePath);
        durableFiles.add(
          XFile(
            durablePath,
            name: f.name,
            mimeType: f.mimeType,
          ),
        );
      }

      // Show optimistic local previews immediately
      if (_selectedCardDetails != null && durablePaths.isNotEmpty) {
        _selectedCardDetails!.existingPhotos =
            _mergeUniquePhotos(previousPhotos, durablePaths);
        _notify();
      }

      final uploadRes = await _userRepository.uploadGalleryImages(
        targetUid,
        durableFiles,
        workProfileId: targetWorkProfileId,
      );
      if (uploadRes == null || uploadRes['success'] == false) {
        final msg = uploadRes?['message']?.toString().trim() ?? '';
        _errorMessage = msg.isNotEmpty ? msg : 'Failed to upload gallery images';
        if (_selectedCardDetails != null) {
          _selectedCardDetails!.existingPhotos = previousPhotos;
        }
        return;
      }

      UploadUrlResolver.bustCache();
      final uploadedPhotos = extractGalleryPhotos(uploadRes);
      final newRemoteOrFallback =
          uploadedPhotos.isNotEmpty ? uploadedPhotos : durablePaths;
      final mergedAfterUpload =
          _mergeUniquePhotos(previousPhotos, newRemoteOrFallback);

      if (_selectedCardDetails != null) {
        _selectedCardDetails!.existingPhotos = mergedAfterUpload;
        _notify();
      }
      await _cacheGalleryLocally(
        targetUid,
        targetWorkProfileId,
        mergedAfterUpload,
        cleared: false,
      );
      await LocalMediaStore.evictImageCaches(
        mergedAfterUpload,
        type: 'gallery',
      );

      // Clean up temporary durable copies once server returned canonical filenames
      if (uploadedPhotos.isNotEmpty) {
        for (final localCopy in durablePaths) {
          unawaited(LocalMediaStore.deleteOwnedFile(localCopy));
        }
      }

      // Re-fetch cards from server; preserve merged photos if server hasn't reflected them yet.
      final refreshUserId = _activeUserId.isNotEmpty ? _activeUserId : targetUid;
      await fetchCards(refreshUserId);
      if (targetWorkProfileId != null && _cards.isNotEmpty) {
        final matchedIdx = _cards.indexWhere((c) => c.workProfileId == targetWorkProfileId);
        if (matchedIdx >= 0 && matchedIdx != _currentIndex) {
          _currentIndex = matchedIdx;
          await _loadDetailedProfile(_cards[matchedIdx]);
        }
      }

      if (_selectedCardDetails != null) {
        final serverRemoteOnly = _selectedCardDetails!.existingPhotos
            .where((p) => !UploadUrlResolver.isLocalFilePath(p))
            .toList();
        if (serverRemoteOnly.isEmpty) {
          _selectedCardDetails!.existingPhotos = mergedAfterUpload;
        } else {
          final merged = _mergeUniquePhotos(serverRemoteOnly, uploadedPhotos);
          _selectedCardDetails!.existingPhotos = merged;
        }
        await _cacheGalleryLocally(
          targetUid,
          targetWorkProfileId,
          _selectedCardDetails!.existingPhotos,
          cleared: false,
        );
      }
      _successMessage = 'Gallery images updated successfully!';
    } catch (e) {
      _errorMessage = 'Failed to upload gallery images: $e';
    } finally {
      _isBusy = false;
      _notify();
      AppLoadingService.instance.endTask();
    }
  }

  Future<bool> handleFormSubmit() async {
    if (_selectedCardDetails == null || currentCard == null) return false;
    
    _isBusy = true;
    _errorMessage = null;
    _notify();
    
    try {
      final updateData = {
        'first_name': _selectedCardDetails!.firstName,
        'last_name': _selectedCardDetails!.lastName,
        'phone': _selectedCardDetails!.phone,
        'email': _selectedCardDetails!.email,
        'gender': _selectedCardDetails!.gender,
        'address': _selectedCardDetails!.address,
        'pincode': _selectedCardDetails!.pincode,
        'city_id': _selectedCardDetails!.cityId,
        'state_id': _selectedCardDetails!.stateId,
        'city': _selectedCardDetails!.city,
        'state': _selectedCardDetails!.state,
        'district': _selectedCardDetails!.district,
        'designation': _selectedCardDetails!.designation,
        'company_name': _selectedCardDetails!.companyName,
        'company_address': _selectedCardDetails!.companyAddress,
        'company_pincode': _selectedCardDetails!.companyPincode,
        'company_city_id': _selectedCardDetails!.companyCityId,
        'company_state_id': _selectedCardDetails!.companyStateId,
        'company_city': _selectedCardDetails!.companyCity,
        'company_state': _selectedCardDetails!.companyState,
        'company_district': _selectedCardDetails!.companyDistrict,
        'company_email': _selectedCardDetails!.companyEmails,
        'company_phone': _selectedCardDetails!.contactNumbers,
        'whatsapp_number': _selectedCardDetails!.whatsappNumbers,
        'facebook_link': _selectedCardDetails!.fbLink,
        'instagram_link': _selectedCardDetails!.instaLink,
        'linkedin_link': _selectedCardDetails!.linkedin,
        'twitter_link': _selectedCardDetails!.xLink,
        'website': _selectedCardDetails!.website,
        'description': _selectedCardDetails!.aboutCompany,
        'youtube_links': _selectedCardDetails!.youtubeLinks,
      };
      
      if (currentCard!.isTemporary) {
        await _userRepository.createUserAdditionalCard(userId, updateData);
        _successMessage = 'Card created successfully!';
      } else {
        final profileUpdateData = Map<String, dynamic>.from(updateData)..remove('youtube_links');
        await _userRepository.updateCardProfileDetails(
          userId,
          profileUpdateData,
          workProfileId: currentCard!.workProfileId,
        );
        final cleanLinks = _selectedCardDetails!.youtubeLinks
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty && e.toLowerCase() != 'null' && e != '[object Object]')
            .toList();
        final cleanVideos = _selectedCardDetails!.videos
            .where((v) => v.url.trim().isNotEmpty && v.url.trim().toLowerCase() != 'null')
            .map((v) => v.toJson())
            .toList();
        await _userRepository.updateYoutubeLinks(
          userId,
          cleanLinks,
          videos: cleanVideos,
          workProfileId: currentCard!.workProfileId,
        );
        await _cacheVideosLocally(
          userId,
          currentCard!.workProfileId,
          _selectedCardDetails!.videos,
          cleared: _selectedCardDetails!.videos.isEmpty,
        );
        _successMessage = 'Card updated successfully!';
      }
      
      // Refresh cards list to get latest details
      await fetchCards(userId);
      if (currentCard != null) {
        await _loadDetailedProfile(currentCard!);
      }
      return true;
    } catch (e) {
      _errorMessage = 'Failed to save card: $e';
      return false;
    } finally {
      _isBusy = false;
      _notify();
    }
  }

  static String? _extractUploadedMediaPath(
    Map<String, dynamic>? response,
    List<String> candidateKeys,
  ) {
    if (response == null) return null;
    final mapsToCheck = <Map>[
      response,
      if (response['data'] is Map) response['data'] as Map,
      if (response['work'] is Map) response['work'] as Map,
      if (response['user'] is Map) response['user'] as Map,
      if (response['data'] is Map && (response['data'] as Map)['work'] is Map)
        (response['data'] as Map)['work'] as Map,
    ];
    for (final m in mapsToCheck) {
      for (final key in candidateKeys) {
        final raw = m[key]?.toString().trim() ?? '';
        if (raw.isNotEmpty &&
            raw.toLowerCase() != 'null' &&
            raw.toLowerCase() != 'undefined') {
          return raw;
        }
      }
    }
    return null;
  }

  Future<bool> handleUploadProfileImage(String path, dynamic crop) async {
    final targetUserId = userId;
    final wpId = currentCard?.workProfileId;
    final isPrimaryCard = currentCard?.isPrimary == true || _cards.length <= 1;
    final oldUrl = currentCard?.profileImageName ?? _selectedCardDetails?.profileImageName;

    String durablePath = path;
    try {
      durablePath = await ref.read(avatarSyncProvider.notifier).beginProfileUpload(
            path,
            userId: targetUserId,
            workProfileId: wpId,
            isPrimary: isPrimaryCard,
            previousUrls: [oldUrl],
          );
    } catch (_) {
      durablePath = await LocalMediaStore.persistPickedMedia(
        path,
        category: 'profile',
      );
      UploadUrlResolver.bustCache();
    }

    _isBusy = true;
    _errorMessage = null;
    _notify();
    AppLoadingService.instance.startTask();
    try {
      final response = await _userRepository.uploadProfileImage(
        targetUserId,
        durablePath,
        crop as Map<String, dynamic>?,
        workProfileId: wpId,
      );
      if (response == null || response['success'] == false) {
        try {
          await ref.read(avatarSyncProvider.notifier).failProfileUpload(
                userId: targetUserId,
                workProfileId: wpId,
                isPrimary: isPrimaryCard,
                revertLocal: true,
              );
        } catch (_) {}
        _errorMessage = 'Failed to upload profile image';
        return false;
      }

      final extracted = _extractUploadedMediaPath(
        response,
        const ['profile_image', 'image', 'filename', 'url'],
      );

      await fetchCards(targetUserId);

      final updatedCardImg =
          currentCard?.profileImageName ?? _selectedCardDetails?.profileImageName ?? '';
      final effectiveRemoteUrl = (extracted != null && extracted.isNotEmpty)
          ? extracted
          : (updatedCardImg.isNotEmpty ? updatedCardImg : durablePath);

      try {
        await ref.read(avatarSyncProvider.notifier).completeProfileUpload(
              userId: targetUserId,
              workProfileId: wpId,
              isPrimary: isPrimaryCard,
              remoteUrl: effectiveRemoteUrl,
              localPath: durablePath,
            );
      } catch (_) {
        UploadUrlResolver.bustCache();
      }
      await LocalMediaStore.evictImageCaches(
        [oldUrl, effectiveRemoteUrl],
        type: 'profile',
      );

      applySyncedProfileImage(
        effectiveRemoteUrl,
        targetWorkProfileId: wpId,
      );

      // Keep ProfileViewModel, AuthViewModel, DashboardViewModel & cached user in sync
      // ONLY when updating the Primary Card (alternative card photos stay isolated to that card).
      if (isPrimaryCard) {
        try {
          ref
              .read(profileViewModelProvider.notifier)
              .applySyncedProfileImage(effectiveRemoteUrl);
        } catch (_) {}
        try {
          final authNotifier = ref.read(authViewModelProvider.notifier);
          final cur = authNotifier.currentUser;
          if (cur != null) {
            final updatedUser = cur.copyWith(profileImage: effectiveRemoteUrl);
            authNotifier.updateUser(updatedUser);
            unawaited(ProfileLocalDataSource().saveUser(updatedUser));
          }
        } catch (_) {}
        try {
          ref
              .read(dashboardViewModelProvider.notifier)
              .setProfileImageUrl(effectiveRemoteUrl);
        } catch (_) {}
      }

      _successMessage = 'Profile image updated successfully!';
      return true;
    } catch (e) {
      try {
        await ref
            .read(avatarSyncProvider.notifier)
            .failProfileUpload(userId: targetUserId, revertLocal: true);
      } catch (_) {}
      _errorMessage = 'Failed to upload profile image: $e';
      return false;
    } finally {
      _isBusy = false;
      _notify();
      AppLoadingService.instance.endTask();
    }
  }

  Future<bool> handleUploadCompanyLogo(String path, dynamic crop) async {
    final targetUserId = userId;
    final wpId = currentCard?.workProfileId ?? 0;
    final oldLogo = currentCard?.companyLogo ?? _selectedCardDetails?.companyLogoName;

    String durablePath = path;
    try {
      durablePath = await ref.read(avatarSyncProvider.notifier).beginLogoUpload(
            path,
            workProfileId: wpId,
            userId: targetUserId,
            previousUrls: [oldLogo],
          );
    } catch (_) {
      durablePath = await LocalMediaStore.persistPickedMedia(
        path,
        category: 'logo',
      );
      UploadUrlResolver.bustCache();
    }

    _isBusy = true;
    _errorMessage = null;
    _notify();
    AppLoadingService.instance.startTask();
    try {
      final response = await _userRepository.uploadCompanyLogo(
        targetUserId,
        durablePath,
        crop as Map<String, dynamic>?,
        workProfileId: wpId > 0 ? wpId : null,
      );
      if (response == null || response['success'] == false) {
        try {
          await ref.read(avatarSyncProvider.notifier).clearLogo(
                workProfileId: wpId,
                userId: targetUserId,
              );
        } catch (_) {}
        _errorMessage = 'Failed to upload company logo';
        return false;
      }

      final extractedLogo = _extractUploadedMediaPath(
        response,
        const ['company_logo', 'logo', 'image', 'filename', 'url'],
      );
      if (extractedLogo != null && extractedLogo.isNotEmpty) {
        if (_selectedCardDetails != null) {
          _selectedCardDetails!.companyLogoName = extractedLogo;
        }
        if (_cards.isNotEmpty && _currentIndex >= 0 && _currentIndex < _cards.length) {
          _cards[_currentIndex] = _cards[_currentIndex].copyWith(companyLogo: extractedLogo);
          await _cacheCardsLocally(targetUserId, _cards);
        }
      }

      await fetchCards(targetUserId);

      final finalLogo = currentCard?.companyLogo ??
          _selectedCardDetails?.companyLogoName ??
          extractedLogo;
      try {
        await ref.read(avatarSyncProvider.notifier).completeLogoUpload(
              workProfileId: wpId,
              userId: targetUserId,
              remoteUrl: finalLogo,
            );
      } catch (_) {
        UploadUrlResolver.bustCache();
      }
      await LocalMediaStore.evictImageCaches(
        [oldLogo, finalLogo],
        type: 'logo',
      );
      _successMessage = 'Company logo updated successfully!';
      return true;
    } catch (e) {
      _errorMessage = 'Failed to upload company logo: $e';
      return false;
    } finally {
      _isBusy = false;
      _notify();
      AppLoadingService.instance.endTask();
    }
  }

  Future<void> handleRemoveProfileImage([String? passedUserId]) async {
    final targetUserId = (passedUserId != null && passedUserId.isNotEmpty) ? passedUserId : userId;
    if (targetUserId.isEmpty) return;
    final oldUrl = currentCard?.profileImageName ?? _selectedCardDetails?.profileImageName;

    _isBusy = true;
    _errorMessage = null;
    _notify();
    AppLoadingService.instance.startTask();
    try {
      final wpId = currentCard?.workProfileId;
      final isPrimaryCard = currentCard?.isPrimary == true || _cards.length <= 1;
      await _userRepository.deleteProfileImage(
        targetUserId,
        workProfileId: wpId,
      );
      try {
        await ref.read(avatarSyncProvider.notifier).clearProfileImage(
              userId: targetUserId,
              workProfileId: wpId,
              isPrimary: isPrimaryCard,
              previousUrls: [oldUrl],
            );
      } catch (_) {
        UploadUrlResolver.bustCache();
      }
      await LocalMediaStore.evictImageCaches([oldUrl], type: 'profile');

      if (_selectedCardDetails != null) {
        _selectedCardDetails!.profileImageName = '';
      }
      if (_cards.isNotEmpty && _currentIndex >= 0 && _currentIndex < _cards.length) {
        _cards[_currentIndex] = _cards[_currentIndex].copyWith(profileImageName: '');
      }
      if (targetUserId.isNotEmpty && _cards.isNotEmpty) {
        await _cacheCardsLocally(targetUserId, _cards);
      }
      if (isPrimaryCard) {
        try {
          ref.read(profileViewModelProvider.notifier).applySyncedProfileImage('');
        } catch (_) {}
        try {
          final authNotifier = ref.read(authViewModelProvider.notifier);
          if (authNotifier.currentUser != null) {
            final clearedUser = authNotifier.currentUser!.copyWith(profileImage: '');
            authNotifier.updateUser(clearedUser);
            unawaited(ProfileLocalDataSource().saveUser(clearedUser));
          }
        } catch (_) {}
        try {
          ref.read(dashboardViewModelProvider.notifier).setProfileImageUrl('', clear: true);
        } catch (_) {}
      }

      _successMessage = 'Profile photo removed successfully!';
      try {
        await fetchCards(targetUserId);
      } catch (_) {}
    } catch (e) {
      _errorMessage = 'Failed to remove profile photo: $e';
    } finally {
      _isBusy = false;
      _notify();
      AppLoadingService.instance.endTask();
    }
  }

  Future<void> handleRemoveCompanyLogo([String? passedUserId]) async {
    final targetUserId = (passedUserId != null && passedUserId.isNotEmpty) ? passedUserId : userId;
    if (targetUserId.isEmpty) return;
    final wpId = currentCard?.workProfileId ?? 0;
    final oldLogo = currentCard?.companyLogo ?? _selectedCardDetails?.companyLogoName;

    _isBusy = true;
    _errorMessage = null;
    _notify();
    AppLoadingService.instance.startTask();
    try {
      await _userRepository.deleteCompanyLogo(
        targetUserId,
        workProfileId: wpId > 0 ? wpId : null,
      );
      try {
        await ref.read(avatarSyncProvider.notifier).clearLogo(
              workProfileId: wpId,
              userId: targetUserId,
              previousUrls: [oldLogo],
            );
      } catch (_) {
        UploadUrlResolver.bustCache();
      }
      await LocalMediaStore.evictImageCaches([oldLogo], type: 'logo');
      if (_selectedCardDetails != null) {
        _selectedCardDetails!.companyLogoName = '';
      }
      if (_cards.isNotEmpty && _currentIndex >= 0 && _currentIndex < _cards.length) {
        _cards[_currentIndex] = _cards[_currentIndex].copyWith(companyLogo: '');
      }
      await _cacheCardsLocally(targetUserId, _cards);
      _successMessage = 'Company logo removed successfully!';
      try {
        await fetchCards(targetUserId);
      } catch (_) {}
    } catch (e) {
      _errorMessage = 'Failed to remove company logo: $e';
    } finally {
      _isBusy = false;
      _notify();
      AppLoadingService.instance.endTask();
    }
  }

  void clearCompanyLogo() {
    if (_selectedCardDetails != null) {
      _selectedCardDetails!.companyLogoName = '';
    }
    UploadUrlResolver.bustCache();
    _notify();
  }

  Future<void> handleRemoveGalleryImage(String photo) async {
    if (currentCard == null) return;
    _isBusy = true;
    _errorMessage = null;
    _notify();
    try {
      final wpId = currentCard!.workProfileId;
      final targetUid = currentCard!.accountUserId > 0
          ? currentCard!.accountUserId.toString()
          : userId;

      if (UploadUrlResolver.isLocalFilePath(photo)) {
        await LocalMediaStore.deleteOwnedFile(photo);
      } else {
        await _userRepository.deleteGalleryImage(
          targetUid,
          photo,
          workProfileId: wpId,
        );
      }
      await LocalMediaStore.evictImageCaches([photo], type: 'gallery');
      UploadUrlResolver.bustCache();

      if (_selectedCardDetails != null) {
        _selectedCardDetails!.existingPhotos.remove(photo);
        await _cacheGalleryLocally(
          targetUid,
          wpId,
          _selectedCardDetails!.existingPhotos,
          cleared: _selectedCardDetails!.existingPhotos.isEmpty,
        );
      }
      _successMessage = 'Image removed successfully!';
      await fetchCards(targetUid);
      if (currentCard != null) {
        await _loadDetailedProfile(currentCard!);
      }
    } catch (e) {
      _errorMessage = 'Failed to remove image: $e';
    } finally {
      _isBusy = false;
      _notify();
    }
  }

  void updateActiveCardTheme({
    String? backgroundImage,
    String? backgroundColor,
    String? textColor,
    String? bgImageColor,
    String? opacity,
    String? templateId,
    String? templateKey,
  }) {
    if (_cards.isEmpty) return;
    final updatedCard = _cards[_currentIndex].copyWith(
      backgroundImage: backgroundImage,
      backgroundColor: backgroundColor,
      textColor: textColor,
      bgImageColor: bgImageColor,
      opacity: opacity,
      templateId: templateId,
      templateKey: templateKey,
    );
    _cards[_currentIndex] = updatedCard;
    _notify();
  }

  // --- Cards, Gallery & Video Collection Local Persistence ---

  int? _extractCreatedWorkProfileId(Map<String, dynamic>? response) {
    if (response == null) return null;
    final data = response['data'] is Map ? response['data'] as Map : response;
    final cardMap = data['additional_card'] is Map
        ? data['additional_card'] as Map
        : (data['card'] is Map ? data['card'] as Map : null);
    if (cardMap == null) return null;
    final rawId =
        cardMap['work_profile_id'] ?? cardMap['card_id'] ?? cardMap['id'];
    if (rawId is int) return rawId;
    if (rawId is num) return rawId.toInt();
    return rawId != null ? int.tryParse(rawId.toString()) : null;
  }

  String _suspendedCacheKey(String uid) => 'card_suspended_map_$uid';

  Future<Map<int, bool>> _loadSuspendedOverrides(String uid) async {
    if (uid.isEmpty) return const {};
    if (_overrideUserId != uid) {
      _overrideUserId = uid;
      _suspendedOverrides.clear();
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_suspendedCacheKey(uid));
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          decoded.forEach((key, val) {
            final wpId = int.tryParse(key.toString());
            if (wpId != null && val is bool) {
              _suspendedOverrides.putIfAbsent(wpId, () => val);
            }
          });
        }
      }
    } catch (_) {}
    return Map<int, bool>.from(_suspendedOverrides);
  }

  Future<void> _saveSuspendedOverride(
    String uid,
    int workProfileId,
    bool isSuspended,
  ) async {
    if (workProfileId <= 0) return;
    if (uid.isNotEmpty && _overrideUserId != uid) {
      _overrideUserId = uid;
      _suspendedOverrides.clear();
    }
    _suspendedOverrides[workProfileId] = isSuspended;
    if (uid.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final existing = <String, bool>{};
      final raw = prefs.getString(_suspendedCacheKey(uid));
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          decoded.forEach((k, v) {
            if (v is bool) existing[k.toString()] = v;
          });
        }
      }
      _suspendedOverrides.forEach((k, v) {
        existing[k.toString()] = v;
      });
      await prefs.setString(_suspendedCacheKey(uid), jsonEncode(existing));
    } catch (_) {}
  }

  Future<void> _removeSuspendedOverride(String uid, int workProfileId) async {
    _suspendedOverrides.remove(workProfileId);
    if (uid.isEmpty || workProfileId <= 0) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_suspendedCacheKey(uid));
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final updated = <String, bool>{};
        decoded.forEach((k, v) {
          if (k.toString() != workProfileId.toString() && v is bool) {
            updated[k.toString()] = v;
          }
        });
        await prefs.setString(_suspendedCacheKey(uid), jsonEncode(updated));
      }
    } catch (_) {}
  }

  String _cardsCacheKey(String uid) => 'card_list_$uid';

  Future<void> _cacheCardsLocally(String uid, List<CardModel> cards) async {
    if (uid.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(cards.map((c) => c.toJson()).toList());
      await prefs.setString(_cardsCacheKey(uid), encoded);
    } catch (_) {}
  }

  Future<List<CardModel>?> _loadCachedCards(String uid) async {
    if (uid.isEmpty) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedStr = prefs.getString(_cardsCacheKey(uid));
      if (cachedStr != null && cachedStr.isNotEmpty) {
        final decoded = jsonDecode(cachedStr);
        if (decoded is List) {
          final parsed = <CardModel>[];
          final fallbackId = int.tryParse(uid) ?? 0;
          for (var i = 0; i < decoded.length; i++) {
            final item = decoded[i];
            if (item is Map) {
              parsed.add(
                CardModel.fromJson(
                  Map<String, dynamic>.from(item),
                  i,
                  fallbackId,
                  _fallbackName,
                  _fallbackPhone,
                  _fallbackEmail,
                ),
              );
            }
          }
          return parsed;
        }
      }
    } catch (_) {}
    return null;
  }

  String _galleryCacheKey(String uid, int? workProfileId) =>
      'card_gallery_${uid}_${workProfileId ?? 0}';

  String _galleryClearedKey(String uid, int? workProfileId) =>
      'card_gallery_cleared_${uid}_${workProfileId ?? 0}';

  Future<void> _cacheGalleryLocally(
    String uid,
    int? workProfileId,
    List<String> photos, {
    bool cleared = false,
  }) async {
    if (uid.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_galleryCacheKey(uid, workProfileId), jsonEncode(photos));
      await prefs.setBool(_galleryClearedKey(uid, workProfileId), cleared);
    } catch (_) {}
  }

  Future<List<String>?> _loadCachedGallery(
    String uid,
    int? workProfileId,
  ) async {
    if (uid.isEmpty) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedStr = prefs.getString(_galleryCacheKey(uid, workProfileId));
      if (cachedStr != null && cachedStr.isNotEmpty) {
        final decoded = jsonDecode(cachedStr);
        if (decoded is List) {
          return decoded
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toList();
        }
      }
    } catch (_) {}
    return null;
  }

  Future<bool> _isGalleryExplicitlyCleared(
    String uid,
    int? workProfileId,
  ) async {
    if (uid.isEmpty) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_galleryClearedKey(uid, workProfileId)) ?? false;
    } catch (_) {
      return false;
    }
  }

  String _videoCacheKey(String uid, int? workProfileId) {
    return 'card_videos_${uid}_${workProfileId ?? 0}';
  }

  String _videoClearedKey(String uid, int? workProfileId) {
    return 'card_videos_cleared_${uid}_${workProfileId ?? 0}';
  }

  Future<void> _cacheVideosLocally(
    String uid,
    int? workProfileId,
    List<VideoItem> videos, {
    bool? cleared,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(videos.map((v) => v.toJson()).toList());
      await prefs.setString(_videoCacheKey(uid, workProfileId), encoded);
      await prefs.setBool(
        _videoClearedKey(uid, workProfileId),
        cleared ?? videos.isEmpty,
      );
    } catch (_) {}
  }

  Future<List<VideoItem>?> _loadCachedVideos(
    String uid,
    int? workProfileId,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedStr = prefs.getString(_videoCacheKey(uid, workProfileId));
      if (cachedStr != null && cachedStr.isNotEmpty) {
        final decoded = jsonDecode(cachedStr);
        if (decoded is List) {
          return decoded
              .map((e) => VideoItem.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList();
        }
      }
    } catch (_) {}
    return null;
  }

  Future<bool> _isVideosExplicitlyCleared(
    String uid,
    int? workProfileId,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_videoClearedKey(uid, workProfileId)) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Adds a new video to the currently selected card
  Future<bool> addVideo(VideoItem video) async {
    if (_selectedCardDetails == null) return false;
    final cleanUrl = video.url.trim();
    if (cleanUrl.isEmpty) return false;

    // Duplicate check
    final exists = _selectedCardDetails!.videos.any(
      (v) => v.url.toLowerCase() == cleanUrl.toLowerCase(),
    );
    if (exists) {
      _errorMessage = 'This video link has already been added to your collection.';
      _notify();
      return false;
    }

    final updated = List<VideoItem>.from(_selectedCardDetails!.videos);
    updated.add(video);
    _selectedCardDetails!.videos = updated;
    _notify();

    final targetUserId = currentCard != null && currentCard!.accountUserId > 0
        ? currentCard!.accountUserId.toString()
        : userId;
    final wpId = currentCard?.workProfileId;

    // Cache locally immediately (explicitly NOT cleared)
    await _cacheVideosLocally(targetUserId, wpId, updated, cleared: false);

    // Sync to backend
    try {
      await _userRepository.updateYoutubeLinks(
        targetUserId,
        updated.map((v) => v.url).toList(),
        videos: updated.map((v) => v.toJson()).toList(),
        workProfileId: wpId,
      );
      _successMessage = 'Video added successfully!';
      _errorMessage = null;
      _notify();
      return true;
    } catch (e) {
      // Kept locally if backend network fails
      _errorMessage = 'Video saved locally (will sync when online)';
      _notify();
      return true;
    }
  }

  /// Updates an existing video in the collection (e.g. edited title or URL)
  Future<bool> updateVideo(int index, VideoItem updatedVideo) async {
    if (_selectedCardDetails == null) return false;
    if (index < 0 || index >= _selectedCardDetails!.videos.length) return false;

    final updated = List<VideoItem>.from(_selectedCardDetails!.videos);
    updated[index] = updatedVideo;
    _selectedCardDetails!.videos = updated;
    _notify();

    final targetUserId = currentCard != null && currentCard!.accountUserId > 0
        ? currentCard!.accountUserId.toString()
        : userId;
    final wpId = currentCard?.workProfileId;

    await _cacheVideosLocally(targetUserId, wpId, updated, cleared: false);

    try {
      await _userRepository.updateYoutubeLinks(
        targetUserId,
        updated.map((v) => v.url).toList(),
        videos: updated.map((v) => v.toJson()).toList(),
        workProfileId: wpId,
      );
      _successMessage = 'Video updated successfully!';
      _errorMessage = null;
      _notify();
      return true;
    } catch (e) {
      _errorMessage = 'Updated locally (will sync when online)';
      _notify();
      return true;
    }
  }

  /// Removes a video by index
  Future<bool> removeVideo(int index) async {
    if (_selectedCardDetails == null) return false;
    if (index < 0 || index >= _selectedCardDetails!.videos.length) return false;

    final updated = List<VideoItem>.from(_selectedCardDetails!.videos);
    updated.removeAt(index);
    _selectedCardDetails!.videos = updated;
    _notify();

    final targetUserId = currentCard != null && currentCard!.accountUserId > 0
        ? currentCard!.accountUserId.toString()
        : userId;
    final wpId = currentCard?.workProfileId;

    await _cacheVideosLocally(
      targetUserId,
      wpId,
      updated,
      cleared: updated.isEmpty,
    );

    try {
      await _userRepository.updateYoutubeLinks(
        targetUserId,
        updated.map((v) => v.url).toList(),
        videos: updated.map((v) => v.toJson()).toList(),
        workProfileId: wpId,
      );
      _successMessage = 'Video removed successfully!';
      _errorMessage = null;
      _notify();
      return true;
    } catch (e) {
      _errorMessage = 'Removed locally (will sync when online)';
      _notify();
      return true;
    }
  }
}



final cardViewModelProvider =
    NotifierProvider<CardViewModel, CardState>(CardViewModel.new);
