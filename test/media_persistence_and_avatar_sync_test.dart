import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:smartcard_flutter/core/database/local_data_source/profile_local_data_source.dart';
import 'package:smartcard_flutter/core/di/app_di.dart';
import 'package:smartcard_flutter/core/utils/local_media_store.dart';
import 'package:smartcard_flutter/core/utils/upload_url_resolver.dart';
import 'package:smartcard_flutter/core/widgets/circular_profile_avatar.dart';
import 'package:smartcard_flutter/core/widgets/smart_media_image.dart';
import 'package:smartcard_flutter/features/customize_theme_screen/data/repositories/theme_repository.dart';
import 'package:smartcard_flutter/features/login_screen/data/repositories/auth_repository.dart';
import 'package:smartcard_flutter/features/profile_screen/data/models/user_model.dart';
import 'package:smartcard_flutter/features/profile_screen/data/repositories/user_repository.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/data/models/card_model.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/data/models/video_item.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/data/repositories/card_repository.dart';

class _FakeCardRepo extends CardRepository {
  List<CardModel> cardsToReturn;
  _FakeCardRepo(this.cardsToReturn);

  @override
  Future<List<CardModel>> getCards(
    String userId, {
    String? fallbackName,
    String? fallbackPhone,
    String? fallbackEmail,
  }) async {
    return List<CardModel>.from(cardsToReturn);
  }
}

class _FakeThemeRepo extends ThemeRepository {
  @override
  Future<Map<String, dynamic>?> getTheme(
    String userId, {
    int? workProfileId,
    Map<String, dynamic>? scope,
  }) async {
    return null;
  }
}

class _MutableServerState {
  CardProfileDetails? details;
  Map<String, dynamic>? galleryResponse;
  Map<String, dynamic>? videoGalleryResponse;
  String? uploadedProfileFilename;
  bool shouldFailProfileUpload = false;
  List<String> galleryPhotosOnServer = [];
  bool returnEmptyGalleryAfterUpload = false;
}

class _FakeUserRepo extends UserRepository {
  final _MutableServerState server;
  _FakeUserRepo(this.server);

  @override
  Future<UserModel?> getUserProfile(String userId) async {
    return UserModel(
      id: userId,
      firstName: 'Remakanth',
      lastName: 'R',
      email: 'remakanth@antzmedia.com',
      phone: '9995955999',
      profileImage: server.uploadedProfileFilename ?? 'avatar_initial.jpg',
    );
  }

  @override
  Future<CardProfileDetails?> getCardProfileDetails(
    String userId, {
    int? workProfileId,
  }) async {
    return server.details?.clone();
  }

  @override
  Future<Map<String, dynamic>?> getUserGallery(
    String userId, {
    int? workProfileId,
  }) async {
    if (server.returnEmptyGalleryAfterUpload) {
      return {
        'success': true,
        'gallery': <String>[],
        'youtube_links': <String>[],
        'videos': <dynamic>[],
      };
    }
    return server.galleryResponse;
  }

  @override
  Future<Map<String, dynamic>?> getVideoGallery(
    String userId, {
    int? workProfileId,
  }) async {
    return server.videoGalleryResponse;
  }

  @override
  Future<Map<String, dynamic>?> updateYoutubeLinks(
    String userId,
    List<String> links, {
    List<Map<String, dynamic>>? videos,
    int? workProfileId,
  }) async {
    // Simulate backend storing nothing in /gallery endpoint on next restart
    return {'success': true};
  }

  @override
  Future<Map<String, dynamic>?> uploadGalleryImages(
    String userId,
    List<XFile> files, {
    int? workProfileId,
  }) async {
    final added = <String>[
      for (int i = 0; i < files.length; i++) 'uploaded_gallery_$i.jpg',
    ];
    server.galleryPhotosOnServer = [
      ...server.galleryPhotosOnServer,
      ...added,
    ];
    return {
      'success': true,
      'gallery': added,
    };
  }

  @override
  Future<Map<String, dynamic>?> deleteGalleryImage(
    String userId,
    String filename, {
    int? workProfileId,
  }) async {
    server.galleryPhotosOnServer.remove(filename);
    return {'success': true};
  }

  @override
  Future<Map<String, dynamic>?> uploadProfileImage(
    String userId,
    String filePath,
    Map<String, dynamic>? crop, {
    int? workProfileId,
  }) async {
    if (server.shouldFailProfileUpload) {
      throw 'Simulated upload error';
    }
    server.uploadedProfileFilename = 'profile_same_filename.jpg';
    return {
      'success': true,
      'profile_image': server.uploadedProfileFilename,
    };
  }
}

void main() {
  late Directory testDocsDir;
  final evictedDiskUrls = <String>[];

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    testDocsDir = Directory.systemTemp.createTempSync('smartcard_test_docs');
    LocalMediaStore.onEvictDiskCache = (url) async {
      evictedDiskUrls.add(url);
      return true;
    };
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => testDocsDir.path,
    );
    dotenv.loadFromString(
      envString:
          'USE_LOCAL_BACKEND=false\nAPI_URL=https://thesmartcards.in\nSHARED_UPLOADS_URL=https://thesmartcards.in/shared-uploads\n',
    );
  });

  tearDownAll(() async {
    LocalMediaStore.onEvictDiskCache = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      null,
    );
    if (await testDocsDir.exists()) {
      await testDocsDir.delete(recursive: true);
    }
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    evictedDiskUrls.clear();
  });

  group('UploadUrlResolver Leading-Slash & Cache Busting', () {
    test('resolves server-relative /shared-uploads and /uploads paths to HTTPS', () {
      expect(
        UploadUrlResolver.resolve(
          '/shared-uploads/users/profile/avatar.jpg',
          type: 'profile',
        ),
        equals('https://thesmartcards.in/shared-uploads/users/profile/avatar.jpg'),
      );
      expect(
        UploadUrlResolver.resolve('/uploads/company_logo.png', type: 'logo'),
        equals('https://thesmartcards.in/uploads/company_logo.png'),
      );
      expect(
        UploadUrlResolver.isLocalFilePath('/shared-uploads/users/gallery/1.jpg'),
        isFalse,
      );
      expect(
        UploadUrlResolver.isLocalFilePath('/data/user/0/com.app/cache/cropped.jpg'),
        isTrue,
      );
    });

    test('resolveVersioned appends monotonic ?v= cache buster and stripCacheBuster cleans it', () {
      final first = UploadUrlResolver.resolveVersioned('avatar.jpg', type: 'profile');
      UploadUrlResolver.bustCache();
      final second = UploadUrlResolver.resolveVersioned('avatar.jpg', type: 'profile');

      expect(first, contains('?v='));
      expect(second, contains('?v='));
      expect(second, isNot(equals(first)));
      expect(
        UploadUrlResolver.stripCacheBuster(second),
        equals('https://thesmartcards.in/shared-uploads/users/profile/avatar.jpg'),
      );
    });
  });

  group('Video & Gallery Persistence Across App Restarts', () {
    test('videos added locally survive app restart even when getUserGallery returns empty lists', () async {
      final card = CardModel(
        userId: 101,
        cardId: 101,
        workProfileId: 101,
        accountUserId: 77,
        cardNo: 1,
        name: 'Remakanth',
        companyName: 'Antz Media',
        phone: '9995955999',
        email: 'remakanth@antzmedia.com',
        qrCode: 'https://thesmartcards.in?sc=101',
        isPrimary: true,
        tabLabel: 'Antz Media',
        captionName: 'Antz Media',
      );
      final server = _MutableServerState()
        ..details = CardProfileDetails(firstName: 'Remakanth', companyName: 'Antz Media')
        ..galleryResponse = {
          'success': true,
          'gallery': <String>[],
          'youtube_links': <String>[],
          'videos': <dynamic>[],
        };

      // Session 1: Add video & exit app
      final session1 = ProviderContainer(
        overrides: [
          cardViewModelProvider.overrideWith(
            () => CardViewModel(_FakeCardRepo([card]), _FakeUserRepo(server), _FakeThemeRepo()),
          ),
        ],
      );
      final vm1 = session1.read(cardViewModelProvider.notifier);
      await vm1.fetchCards('77');
      final added = await vm1.addVideo(
        VideoItem.fromUrl('https://youtu.be/dQw4w9WgXcQ', title: 'Intro Reel'),
      );
      expect(added, isTrue);
      expect(vm1.selectedCardDetails!.videos.length, equals(1));
      session1.dispose();

      // Session 2 (fresh ProviderContainer simulating app restart):
      // Server still returns empty lists from /gallery
      final session2 = ProviderContainer(
        overrides: [
          cardViewModelProvider.overrideWith(
            () => CardViewModel(_FakeCardRepo([card]), _FakeUserRepo(server), _FakeThemeRepo()),
          ),
        ],
      );
      final vm2 = session2.read(cardViewModelProvider.notifier);
      await vm2.fetchCards('77');

      expect(vm2.selectedCardDetails!.videos.length, equals(1));
      expect(vm2.selectedCardDetails!.videos.first.url, equals('https://youtu.be/dQw4w9WgXcQ'));
      expect(vm2.selectedCardDetails!.videos.first.title, equals('Intro Reel'));

      // Explicitly removing the video clears both UI state and local persistence across restart
      await vm2.removeVideo(0);
      session2.dispose();

      final session3 = ProviderContainer(
        overrides: [
          cardViewModelProvider.overrideWith(
            () => CardViewModel(_FakeCardRepo([card]), _FakeUserRepo(server), _FakeThemeRepo()),
          ),
        ],
      );
      final vm3 = session3.read(cardViewModelProvider.notifier);
      await vm3.fetchCards('77');
      expect(vm3.selectedCardDetails!.videos, isEmpty);
      session3.dispose();
    });

    test('uploaded gallery images persist across app restart even when getUserGallery returns empty', () async {
      final tempDir = await Directory.systemTemp.createTemp('smartcard_gallery_test');
      final tempFile = File('${tempDir.path}/sample_photo.jpg')
        ..writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xE0]);

      final card = CardModel(
        userId: 202,
        cardId: 202,
        workProfileId: 202,
        accountUserId: 88,
        cardNo: 1,
        name: 'Remakanth',
        companyName: 'Antz Media',
        phone: '9995955999',
        email: 'remakanth@antzmedia.com',
        qrCode: 'https://thesmartcards.in?sc=202',
        isPrimary: true,
        tabLabel: 'Antz Media',
        captionName: 'Antz Media',
      );
      final server = _MutableServerState()
        ..details = CardProfileDetails(firstName: 'Remakanth', companyName: 'Antz Media')
        ..galleryPhotosOnServer = ['existing_photo.jpg']
        ..galleryResponse = {
          'success': true,
          'gallery': ['existing_photo.jpg'],
        };

      // Session 1: Upload new photo while preserving existing photos
      final session1 = ProviderContainer(
        overrides: [
          cardViewModelProvider.overrideWith(
            () => CardViewModel(_FakeCardRepo([card]), _FakeUserRepo(server), _FakeThemeRepo()),
          ),
        ],
      );
      final vm1 = session1.read(cardViewModelProvider.notifier);
      await vm1.fetchCards('88');
      server.returnEmptyGalleryAfterUpload = true;
      await vm1.handleUploadGalleryImages([XFile(tempFile.path)]);

      expect(
        vm1.selectedCardDetails!.existingPhotos,
        containsAll(['existing_photo.jpg', 'uploaded_gallery_0.jpg']),
      );
      session1.dispose();

      // Session 2: Restart app while server still returns empty /gallery
      final session2 = ProviderContainer(
        overrides: [
          cardViewModelProvider.overrideWith(
            () => CardViewModel(_FakeCardRepo([card]), _FakeUserRepo(server), _FakeThemeRepo()),
          ),
        ],
      );
      final vm2 = session2.read(cardViewModelProvider.notifier);
      await vm2.fetchCards('88');

      expect(
        vm2.selectedCardDetails!.existingPhotos,
        containsAll(['existing_photo.jpg', 'uploaded_gallery_0.jpg']),
      );

      session2.dispose();
      await tempDir.delete(recursive: true);
    });
  });

  group('Cross-Screen Profile Image Instant Sync & Cache Busting', () {
    testWidgets('SmartMediaImage & CircularProfileAvatar show local FileImage instantly and keep ?v= in cacheKey', (tester) async {
      final tempDir = Directory.systemTemp.createTempSync('smartcard_avatar_test');
      final pickedFile = File('${tempDir.path}/new_avatar.png')
        // Valid 1x1 transparent PNG bytes
        ..writeAsBytesSync([
          0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
          0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
          0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
          0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
          0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
          0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
        ]);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Consumer(
              builder: (context, ref, _) {
                final avatarSync = ref.watch(avatarSyncProvider);
                final resolved = AvatarSyncNotifier.resolveUserAvatar(
                  syncState: avatarSync,
                  user: UserModel(id: '9', profileImage: 'same_name.jpg'),
                );
                return Column(
                  children: [
                    CircularProfileAvatar(
                      radius: 24,
                      animateRing: false,
                      imageUrl: resolved.imageUrl,
                      imagePath: resolved.localFilePath,
                      imageVersion: resolved.version,
                    ),
                    SmartMediaImage(
                      imageUrl: resolved.imageUrl,
                      localFilePath: resolved.localFilePath,
                      mediaType: 'profile',
                      imageVersion: resolved.version,
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );

      // Initially renders CachedNetworkImage with ?v= preserved in both imageUrl & cacheKey
      final cachedBefore = tester.widgetList<CachedNetworkImage>(
        find.byType(CachedNetworkImage),
      );
      expect(cachedBefore.length, equals(2));
      for (final img in cachedBefore) {
        expect(img.imageUrl, contains('?v='));
        expect(img.cacheKey, equals(img.imageUrl));
      }

      // Simulate user picking/confirming a new profile photo -> begins upload
      final container = ProviderScope.containerOf(
        tester.element(find.byType(CircularProfileAvatar)),
      );
      await tester.runAsync(() async {
        await container.read(avatarSyncProvider.notifier).beginProfileUpload(
              pickedFile.path,
              userId: '9',
              previousUrls: ['same_name.jpg'],
            );
      });
      await tester.pump();

      expect(
        evictedDiskUrls,
        contains('https://thesmartcards.in/shared-uploads/users/profile/same_name.jpg'),
      );

      // Both screens immediately render Image.file (0ms local preview) without network delay!
      final images = tester.widgetList<Image>(find.byType(Image)).toList();
      final fileImages = images.where((w) => w.image is FileImage).toList();
      expect(fileImages.length, equals(2));

      tempDir.deleteSync(recursive: true);
    });

    test('ProfileViewModel upload syncs AuthViewModel, CardViewModel, DashboardViewModel, and local caches', () async {
      final tempDir = await Directory.systemTemp.createTemp('smartcard_sync_test');
      final pickedFile = File('${tempDir.path}/new_avatar.jpg')
        ..writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xE0]);

      final card = CardModel(
        userId: 303,
        cardId: 303,
        workProfileId: 303,
        accountUserId: 99,
        cardNo: 1,
        name: 'Remakanth',
        companyName: 'Antz Media',
        phone: '9995955999',
        email: 'remakanth@antzmedia.com',
        qrCode: 'https://thesmartcards.in?sc=303',
        isPrimary: true,
        tabLabel: 'Antz Media',
        captionName: 'Antz Media',
        profileImageName: 'avatar_initial.jpg',
      );
      final server = _MutableServerState()
        ..details = CardProfileDetails(
          firstName: 'Remakanth',
          companyName: 'Antz Media',
          profileImageName: 'avatar_initial.jpg',
        );

      final container = ProviderContainer(
        overrides: [
          profileViewModelProvider.overrideWith(() => ProfileViewModel(_FakeUserRepo(server))),
          cardViewModelProvider.overrideWith(
            () => CardViewModel(_FakeCardRepo([card]), _FakeUserRepo(server), _FakeThemeRepo()),
          ),
        ],
      );

      await container.read(cardViewModelProvider.notifier).fetchCards('99');
      container.read(authViewModelProvider.notifier).updateUser(
            UserModel(id: '99', firstName: 'Remakanth', profileImage: 'avatar_initial.jpg'),
          );

      final ok = await container
          .read(profileViewModelProvider.notifier)
          .uploadProfileImageSafe('99', pickedFile.path);
      expect(ok, isTrue);

      final syncState = container.read(avatarSyncProvider);
      expect(syncState.localProfilePath, isNotNull);
      expect(syncState.remoteProfileUrl, equals('profile_same_filename.jpg'));
      expect(syncState.hasPendingProfileSync, isFalse);

      expect(
        container.read(profileViewModelProvider).user?.profileImage,
        equals('profile_same_filename.jpg'),
      );
      expect(
        container.read(authViewModelProvider).currentUser?.profileImage,
        equals('profile_same_filename.jpg'),
      );
      expect(
        container.read(cardViewModelProvider).currentCard?.profileImageName,
        equals('profile_same_filename.jpg'),
      );
      expect(
        container.read(dashboardViewModelProvider).profileImageUrl,
        equals('profile_same_filename.jpg'),
      );

      final cachedAuth = await AuthRepository().getCachedUser();
      final cachedLocalProfile = await ProfileLocalDataSource().getUser('99');
      expect(cachedAuth?.profileImage, equals('profile_same_filename.jpg'));
      expect(cachedLocalProfile?.profileImage, equals('profile_same_filename.jpg'));

      container.dispose();
      await tempDir.delete(recursive: true);
    });

    test('Primary vs Alternative card profile images remain strictly isolated', () async {
      final tempDir = await Directory.systemTemp.createTemp('smartcard_alt_isolation_test');
      final altPicked = File('${tempDir.path}/alt_avatar.jpg')
        ..writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xE0]);

      final primaryCard = CardModel(
        userId: 301,
        cardId: 301,
        workProfileId: 301,
        accountUserId: 99,
        cardNo: 1,
        name: 'Primary User',
        companyName: 'Main Co',
        phone: '9995955999',
        email: 'primary@example.com',
        qrCode: 'https://thesmartcards.in?sc=301',
        isPrimary: true,
        tabLabel: 'Main Co',
        captionName: 'Main Co',
        profileImageName: 'primary_photo.jpg',
      );
      final emptyPrimaryCard = primaryCard.copyWith(profileImageName: '');
      final altCardWithPhoto = CardModel(
        userId: 404,
        cardId: 404,
        workProfileId: 404,
        accountUserId: 99,
        cardNo: 2,
        name: 'Alt User',
        companyName: 'Alt Co',
        phone: '9995955888',
        email: 'alt@example.com',
        qrCode: 'https://thesmartcards.in?sc=404',
        isPrimary: false,
        tabLabel: 'Alt Co',
        captionName: 'Alt Co',
        profileImageName: 'alt_photo.jpg',
      );
      final emptyAltCard = altCardWithPhoto.copyWith(profileImageName: '');

      // 1. Global app avatar (preferCurrentCard: false) must NEVER fall back to alternative card
      final globalWhenPrimaryEmpty = AvatarSyncNotifier.resolveUserAvatar(
        syncState: const AvatarSyncState(),
        user: UserModel(id: '99', firstName: 'Primary', profileImage: ''),
        primaryCard: emptyPrimaryCard,
        currentCard: altCardWithPhoto,
        cards: [emptyPrimaryCard, altCardWithPhoto],
        preferCurrentCard: false,
      );
      expect(globalWhenPrimaryEmpty.imageUrl, isNull);
      expect(globalWhenPrimaryEmpty.localFilePath, isNull);

      // 2. Empty alternative card (preferCurrentCard: true) must NEVER show Primary Card photo
      final altWhenEmpty = AvatarSyncNotifier.resolveUserAvatar(
        syncState: const AvatarSyncState(
          localProfilePath: '/tmp/primary_local.jpg',
          remoteProfileUrl: 'primary_photo.jpg',
        ),
        user: UserModel(id: '99', firstName: 'Primary', profileImage: 'primary_photo.jpg'),
        primaryCard: primaryCard,
        currentCard: emptyAltCard,
        cards: [primaryCard, emptyAltCard],
        preferCurrentCard: true,
      );
      expect(altWhenEmpty.imageUrl, isNull);
      expect(altWhenEmpty.localFilePath, isNull);

      // 3. Clearing Primary Card does NOT hide an alternative card's own photo
      final altWhenPrimaryCleared = AvatarSyncNotifier.resolveUserAvatar(
        syncState: const AvatarSyncState(
          profileCleared: true,
          localProfilePathsByCard: {404: '/tmp/alt_local.jpg'},
        ),
        primaryCard: emptyPrimaryCard,
        currentCard: altCardWithPhoto,
        cards: [emptyPrimaryCard, altCardWithPhoto],
        preferCurrentCard: true,
      );
      expect(altWhenPrimaryCleared.imageUrl, equals('alt_photo.jpg'));
      expect(altWhenPrimaryCleared.localFilePath, equals('/tmp/alt_local.jpg'));

      // 4. Uploading & clearing an alternative card leaves global primary state untouched
      final container = ProviderContainer();
      final notifier = container.read(avatarSyncProvider.notifier);
      await notifier.completeProfileUpload(
        userId: '99',
        workProfileId: 301,
        isPrimary: true,
        remoteUrl: 'primary_photo.jpg',
      );

      final altDurable = await notifier.beginProfileUpload(
        altPicked.path,
        userId: '99',
        workProfileId: 404,
        isPrimary: false,
      );
      await notifier.completeProfileUpload(
        userId: '99',
        workProfileId: 404,
        isPrimary: false,
        remoteUrl: 'alt_uploaded.jpg',
        localPath: altDurable,
      );

      var syncState = container.read(avatarSyncProvider);
      expect(syncState.remoteProfileUrl, equals('primary_photo.jpg'));
      expect(syncState.localProfilePathsByCard[404], equals(altDurable));

      await notifier.clearProfileImage(
        userId: '99',
        workProfileId: 404,
        isPrimary: false,
        previousUrls: ['alt_uploaded.jpg'],
      );

      syncState = container.read(avatarSyncProvider);
      expect(syncState.profileCleared, isFalse);
      expect(syncState.remoteProfileUrl, equals('primary_photo.jpg'));
      expect(syncState.localProfilePathsByCard.containsKey(404), isFalse);

      container.dispose();
      await tempDir.delete(recursive: true);
    });
  });
}
