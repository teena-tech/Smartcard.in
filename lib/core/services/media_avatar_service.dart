import 'dart:typed_data';
import 'package:smartcard_flutter/core/services/contact_photo_resolver.dart';
import 'package:smartcard_flutter/core/services/contact_photo_service.dart';
import 'package:smartcard_flutter/core/services/vcard_photo_service.dart';

/// Unified facade consolidating contact photo resolution, memory caching, and vCard photo bytes.
class MediaAvatarService {
  const MediaAvatarService._();

  static String? resolvePhotoUrl(String? rawSource) =>
      VCardPhotoService.normalizePhotoSource(rawSource);

  static Future<Uint8List?> fetchPhotoBytes(String? rawSource) =>
      VCardPhotoService.fetchPhotoBytes(rawSource);

  static String? resolveBestContactPhoto({
    String? profileImage,
    String? matchedProfileImage,
    String? companyLogo,
    String? fallbackImage,
  }) {
    final best = ContactPhotoResolver.firstValidSource([
      profileImage,
      matchedProfileImage,
      companyLogo,
      fallbackImage,
    ]);
    return best != null ? (VCardPhotoService.normalizePhotoSource(best) ?? best) : null;
  }

  static Uint8List? getCachedDevicePhoto({String? contactId, String? phone}) =>
      ContactPhotoService.getCachedPhoto(contactId: contactId, phone: phone);

  static void clearAllCaches() {
    ContactPhotoService.clearCache();
    VCardPhotoService.clearCache();
  }
}
