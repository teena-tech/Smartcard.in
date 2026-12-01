import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/data/models/card_model.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/data/models/video_item.dart';
import 'package:smartcard_flutter/features/profile_screen/data/models/user_model.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/data/repositories/card_repository.dart';
import 'package:smartcard_flutter/features/profile_screen/data/repositories/user_repository.dart';
import 'package:smartcard_flutter/features/customize_theme_screen/data/repositories/theme_repository.dart';
import 'package:smartcard_flutter/features/login_screen/data/repositories/auth_repository.dart';
import 'package:smartcard_flutter/core/utils/upload_url_resolver.dart';
import 'package:smartcard_flutter/core/di/app_loading_notifier.dart';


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
  bool get canDeleteSelectedCard => cards.length > 1 && !isPrimaryCardSelected;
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
  late final CardRepository _cardRepository;
  final UserRepository _userRepository = UserRepository();
  final ThemeRepository _themeRepository = ThemeRepository();

  CardViewModel([CardRepository? cardRepository]) {
    if (cardRepository != null) _cardRepository = cardRepository;
  }

  @override
  CardState build() {
    _cardRepository = CardRepository();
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
    // Only notify while loading if we have no cards yet (avoid empty flash during refresh)
    if (_cards.isEmpty) _notify();

    try {
      _cards = await _cardRepository.getCards(
        userId,
        fallbackName: _fallbackName,
        fallbackPhone: _fallbackPhone,
        fallbackEmail: _fallbackEmail,
      );
      if (_cards.isNotEmpty) {
        final futures = _cards.map((card) async {
          CardProfileDetails? details;
          try {
            details = await _userRepository.getCardProfileDetails(
              userId,
              workProfileId: card.workProfileId,
            );
            if (details != null) {
              final galleryData = await _userRepository.getUserGallery(
                userId,
                workProfileId: card.workProfileId,
              );
              if (galleryData != null) {
                final rawData = galleryData['data'] is Map ? galleryData['data'] as Map : galleryData;
                final videosList = rawData['videos'];
                final youtubeList = rawData['youtube_links'] ?? rawData['youtube'] ?? [];
                details.existingPhotos = extractGalleryPhotos(galleryData);
                if (videosList is List && videosList.isNotEmpty) {
                  details.videos = videosList.map((e) {
                    if (e is Map<String, dynamic>) return VideoItem.fromJson(e);
                    if (e is Map) return VideoItem.fromJson(Map<String, dynamic>.from(e));
                    return VideoItem.fromUrl(e.toString());
                  }).toList();
                } else if (youtubeList is List) {
                  final urls = youtubeList.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
                  final existingMap = {for (var v in details.videos) v.url: v};
                  details.videos = urls.map((u) => existingMap[u] ?? VideoItem.fromUrl(u)).toList();
                }
              }
            }
          } catch (_) {}

          Map<String, dynamic>? theme;
          try {
            theme = await _themeRepository.getTheme(
              userId,
              workProfileId: card.workProfileId,
            );
          } catch (_) {}

          var updatedCard = card;
          if (details != null) {
            final name = '${details.firstName} ${details.lastName}'.trim();
            final companyName = details.companyName.trim();
            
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
              designation: details.designation,
              companyLogo: details.companyLogoName.isNotEmpty ? details.companyLogoName : null,
              profileImageName: details.profileImageName.isNotEmpty ? details.profileImageName : updatedCard.profileImageName,
              tabLabel: tabLabel,
              captionName: captionName,
            );
          }
          if (theme != null) {
            final bgImage = theme['bg_image']?.toString();
            final bgColor = theme['bg_color']?.toString();
            final textColor = theme['text_color']?.toString();
            final bgImageColor = theme['bg_image_color']?.toString();
            final opacity = theme['opacity']?.toString();
            final templateId = theme['template_id']?.toString();
            final templateKey = theme['template_key']?.toString();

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
          return updatedCard;
        }).toList();

        _cards = await Future.wait(futures);

        // Load active card details
        final safeIdx = _currentIndex.clamp(0, _cards.length - 1);
        _currentIndex = safeIdx;
        await _loadDetailedProfile(_cards[safeIdx]);
      }
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      _notify();
    }
  }

  Future<void> _loadDetailedProfile(CardModel card) async {
    try {
      final targetUserId = card.accountUserId > 0 ? card.accountUserId.toString() : userId;
      final details = await _userRepository.getCardProfileDetails(
        targetUserId,
        workProfileId: card.workProfileId,
      );
      if (details != null) {
        // Load cached videos for immediate offline & fast availability
        final cached = await _loadCachedVideos(targetUserId, card.workProfileId);
        if (cached != null && cached.isNotEmpty) {
          details.videos = cached;
        }

        try {
          final galleryData = await _userRepository.getUserGallery(
            targetUserId,
            workProfileId: card.workProfileId,
          );
          if (galleryData != null) {
            final rawData = galleryData['data'] is Map ? galleryData['data'] as Map : galleryData;
            final videosList = rawData['videos'];
            final youtubeList = rawData['youtube_links'] ?? rawData['youtube'] ?? [];
            details.existingPhotos = extractGalleryPhotos(galleryData);
            if (videosList is List && videosList.isNotEmpty) {
              details.videos = videosList
                  .map((e) {
                    if (e is Map<String, dynamic>) return VideoItem.fromJson(e);
                    if (e is Map) return VideoItem.fromJson(Map<String, dynamic>.from(e));
                    return VideoItem.fromUrl(e.toString());
                  })
                  .where((v) => v.url.trim().isNotEmpty && v.url.trim().toLowerCase() != 'null')
                  .toList();
            } else if (youtubeList is List) {
              final urls = youtubeList
                  .map((e) {
                    if (e is Map) {
                      return (e['url'] ?? e['link'] ?? e['embed_url'] ?? '').toString().trim();
                    }
                    return e.toString().trim();
                  })
                  .where((e) => e.isNotEmpty && e.toLowerCase() != 'null' && e != '[object Object]')
                  .toList();
              final existingMap = {for (var v in details.videos) v.url: v};
              details.videos = urls.map((u) => existingMap[u] ?? VideoItem.fromUrl(u)).toList();
            }
            // Update cache with freshest videos
            await _cacheVideosLocally(targetUserId, card.workProfileId, details.videos);
          }
        } catch (_) {}
        _selectedCardDetails = details;
      } else {
        _createFallbackCardDetails(card);
      }
    } catch (_) {
      _createFallbackCardDetails(card);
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
      _createFallbackCardDetails(_cards[index]);
      _isLoading = false;
      _errorMessage = null;
      _notify();
      await _loadDetailedProfile(_cards[index]);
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
  bool get canDeleteSelectedCard => _cards.length > 1 && !isPrimaryCardSelected;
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
        content: const Text('Do you want to create a new smart card profile?'),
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
        qrCode: 'https://thesmartcards.in?sc=$newCardNo',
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
          await _userRepository.createUserAdditionalCard(activeUserIdStr, newCardPayload);
          _successMessage = 'New card created successfully!';
          await fetchCards(activeUserIdStr);
          if (_cards.isNotEmpty) {
            _currentIndex = _cards.length - 1;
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

  Future<void> handleDeleteCard() async {
    if (currentCard == null) return;
    _isBusy = true;
    _errorMessage = null;
    _notify();
    try {
      await _userRepository.deleteUserAdditionalCard(userId, currentCard!.cardId, {});
      _successMessage = 'Card deleted successfully!';
      _currentIndex = 0;
      await fetchCards(userId);
      if (_cards.isNotEmpty) {
        _currentIndex = 0;
        await _loadDetailedProfile(_cards[0]);
      }
    } catch (e) {
      _errorMessage = 'Failed to delete card: $e';
    } finally {
      _isBusy = false;
      _notify();
    }
  }

  Future<void> handleToggleSuspension() async {
    if (currentCard == null) return;
    _isBusy = true;
    _errorMessage = null;
    _notify();
    try {
      final newSuspendedState = !isSuspended;
      await _userRepository.updateCardProfileDetails(
        userId,
        {'is_suspended': newSuspendedState ? 1 : 0},
        workProfileId: currentCard!.workProfileId,
      );
      
      // Update local state without fetching all cards to be fast
      final updatedCard = currentCard!.copyWith(isSuspended: newSuspendedState);
      _cards[_currentIndex] = updatedCard;
      if (_selectedCardDetails != null) {
        _selectedCardDetails!.isSuspended = newSuspendedState;
      }
      
      _successMessage = newSuspendedState ? 'Card suspended successfully!' : 'Card reactivated successfully!';
    } catch (e) {
      _errorMessage = 'Failed to toggle suspension: $e';
    } finally {
      _isBusy = false;
      _notify();
    }
  }

  Future<void> toggleSuspensionForCardIndex(int index) async {
    if (index < 0 || index >= _cards.length) return;
    final targetCard = _cards[index];
    _isBusy = true;
    _errorMessage = null;
    _notify();
    try {
      final newSuspendedState = !targetCard.isSuspended;
      await _userRepository.updateCardProfileDetails(
        userId,
        {'is_suspended': newSuspendedState ? 1 : 0},
        workProfileId: targetCard.workProfileId,
      );

      final updatedCard = targetCard.copyWith(isSuspended: newSuspendedState);
      _cards[index] = updatedCard;
      if (_currentIndex == index && _selectedCardDetails != null) {
        _selectedCardDetails!.isSuspended = newSuspendedState;
      }

      _successMessage = newSuspendedState ? 'Card suspended successfully!' : 'Card reactivated successfully!';
    } catch (e) {
      _errorMessage = 'Failed to toggle suspension: $e';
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
    UploadUrlResolver.bustCache();
    _notify();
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

  Future<void> handleUploadGalleryImages(List<XFile> newFiles) async {
    _isBusy = true;
    _errorMessage = null;
    _notify();
    AppLoadingService.instance.startTask();
    try {
      final targetWorkProfileId = currentCard?.workProfileId;
      final uploadRes = await _userRepository.uploadGalleryImages(
        userId,
        newFiles,
        workProfileId: targetWorkProfileId,
      );
      if (uploadRes == null || uploadRes['success'] == false) {
        final msg = uploadRes?['message']?.toString().trim() ?? '';
        _errorMessage = msg.isNotEmpty ? msg : 'Failed to upload gallery images';
        return;
      }
      UploadUrlResolver.bustCache();
      final uploadedPhotos = extractGalleryPhotos(uploadRes);
      if (uploadedPhotos.isNotEmpty && _selectedCardDetails != null) {
        _selectedCardDetails!.existingPhotos = uploadedPhotos;
        _notify();
      }
      // Re-fetch cards from server; preserve uploaded photos if the server
      // hasn't yet reflected them (eventual consistency).
      final savedPhotos = List<String>.from(uploadedPhotos);
      final refreshUserId = _activeUserId.isNotEmpty ? _activeUserId : userId;
      await fetchCards(refreshUserId);
      if (targetWorkProfileId != null && _cards.isNotEmpty) {
        final matchedIdx = _cards.indexWhere((c) => c.workProfileId == targetWorkProfileId);
        if (matchedIdx >= 0 && matchedIdx != _currentIndex) {
          _currentIndex = matchedIdx;
          await _loadDetailedProfile(_cards[matchedIdx]);
        }
      }
      // If the server returned empty gallery (not yet synced), restore the
      // photos we just uploaded so the UI shows them immediately.
      if (savedPhotos.isNotEmpty && _selectedCardDetails != null) {
        final serverPhotos = _selectedCardDetails!.existingPhotos;
        if (serverPhotos.isEmpty) {
          _selectedCardDetails!.existingPhotos = savedPhotos;
        } else {
          // Merge: add any uploaded photos the server didn't return yet.
          final existing = serverPhotos.toSet();
          for (final p in savedPhotos) {
            if (!existing.contains(p)) {
              serverPhotos.add(p);
            }
          }
        }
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

  Future<void> handleUploadProfileImage(String path, dynamic crop) async {
    _isBusy = true;
    _errorMessage = null;
    _notify();
    AppLoadingService.instance.startTask();
    try {
      await _userRepository.uploadProfileImage(
        userId,
        path,
        crop as Map<String, dynamic>?,
        workProfileId: currentCard?.workProfileId,
      );
      UploadUrlResolver.bustCache();
      _successMessage = 'Profile image updated successfully!';
      await fetchCards(userId);
    } catch (e) {
      _errorMessage = 'Failed to upload profile image: $e';
    } finally {
      _isBusy = false;
      _notify();
      AppLoadingService.instance.endTask();
    }
  }

  Future<void> handleUploadCompanyLogo(String path, dynamic crop) async {
    _isBusy = true;
    _errorMessage = null;
    _notify();
    AppLoadingService.instance.startTask();
    try {
      await _userRepository.uploadCompanyLogo(
        userId,
        path,
        crop as Map<String, dynamic>?,
        workProfileId: currentCard?.workProfileId,
      );
      UploadUrlResolver.bustCache();
      _successMessage = 'Company logo updated successfully!';
      await fetchCards(userId);
    } catch (e) {
      _errorMessage = 'Failed to upload company logo: $e';
    } finally {
      _isBusy = false;
      _notify();
      AppLoadingService.instance.endTask();
    }
  }

  Future<void> handleRemoveProfileImage([String? passedUserId]) async {
    final targetUserId = (passedUserId != null && passedUserId.isNotEmpty) ? passedUserId : userId;
    if (targetUserId.isEmpty) return;

    _isBusy = true;
    _errorMessage = null;
    _notify();
    AppLoadingService.instance.startTask();
    try {
      await _userRepository.deleteProfileImage(
        targetUserId,
        workProfileId: currentCard?.workProfileId,
      );
      UploadUrlResolver.bustCache();
      if (_selectedCardDetails != null) {
        _selectedCardDetails!.profileImageName = '';
      }
      if (_cards.isNotEmpty && _currentIndex >= 0 && _currentIndex < _cards.length) {
        _cards[_currentIndex] = _cards[_currentIndex].copyWith(profileImageName: '');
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

    _isBusy = true;
    _errorMessage = null;
    _notify();
    AppLoadingService.instance.startTask();
    try {
      await _userRepository.deleteCompanyLogo(
        targetUserId,
        workProfileId: currentCard?.workProfileId,
      );
      UploadUrlResolver.bustCache();
      if (_selectedCardDetails != null) {
        _selectedCardDetails!.companyLogoName = '';
      }
      if (_cards.isNotEmpty && _currentIndex >= 0 && _currentIndex < _cards.length) {
        _cards[_currentIndex] = _cards[_currentIndex].copyWith(companyLogo: '');
      }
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
      await _userRepository.deleteGalleryImage(
        userId,
        photo,
        workProfileId: currentCard!.workProfileId,
      );
      if (_selectedCardDetails != null) {
        _selectedCardDetails!.existingPhotos.remove(photo);
      }
      _successMessage = 'Image removed successfully!';
      await fetchCards(userId);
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

  // --- Video Collection Management & Local Persistence ---

  String _videoCacheKey(String uid, int? workProfileId) {
    return 'card_videos_${uid}_${workProfileId ?? 0}';
  }

  Future<void> _cacheVideosLocally(
    String uid,
    int? workProfileId,
    List<VideoItem> videos,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(videos.map((v) => v.toJson()).toList());
      await prefs.setString(_videoCacheKey(uid, workProfileId), encoded);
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

    // Cache locally immediately
    await _cacheVideosLocally(targetUserId, wpId, updated);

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
      _errorMessage = 'Video saved locally';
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

    await _cacheVideosLocally(targetUserId, wpId, updated);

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
      _errorMessage = 'Updated locally';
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

    await _cacheVideosLocally(targetUserId, wpId, updated);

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
      _errorMessage = 'Removed locally';
      _notify();
      return true;
    }
  }
}



final cardViewModelProvider =
    NotifierProvider<CardViewModel, CardState>(CardViewModel.new);
