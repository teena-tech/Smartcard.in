import 'package:smartcard_flutter/core/utils/phone_normalizer.dart';
import 'package:smartcard_flutter/features/contacts_screen/data/models/scanned_contact_model.dart';

/// Pure contact classification, phone extraction, and self-match helpers
/// extracted from ContactViewModel so they can be reused and unit-tested cleanly.
class ContactRecordClassifier {
  const ContactRecordClassifier._();

  static const Set<String> genuineScanSources = {
    'scan',
    'scanned',
    'card_scan',
    'business_card',
    'ocr',
    'qr',
    'nfc',
  };

  /// Returns true only for genuine scanned visiting/business/OCR/QR/NFC cards
  /// (excludes phonebook imports and SmartCard directory matches).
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
    if (genuineScanSources.contains(src) || c.id.startsWith('scan_')) {
      return true;
    }
    return c.imagePath != null && c.imagePath!.trim().isNotEmpty;
  }

  /// Yields all non-empty phone numbers on a contact (primary, alternative, additional).
  static Iterable<String> allContactPhones(ScannedContactModel c) sync* {
    if (c.phone.trim().isNotEmpty) yield c.phone;
    if (c.alternativePhone != null && c.alternativePhone!.trim().isNotEmpty) {
      yield c.alternativePhone!;
    }
    for (final ap in c.additionalPhones) {
      if (ap.trim().isNotEmpty) yield ap;
    }
  }

  /// Returns true if a server-matched user belongs to the currently logged-in user.
  static bool isOwnUserMatch({
    required String? ownUserId,
    required Set<String> ownNormalizedPhones,
    String? userId,
    String? matchedPhone,
    String? matchedTenDigit,
  }) {
    final uid = (userId ?? '').trim();
    if (ownUserId != null && ownUserId.isNotEmpty && uid == ownUserId) {
      return true;
    }
    final ten = PhoneNormalizer.last10(matchedTenDigit ?? '');
    if (ten.length >= 7 && ownNormalizedPhones.contains(ten)) return true;
    final p10 = PhoneNormalizer.last10(matchedPhone ?? '');
    if (p10.length >= 7 && ownNormalizedPhones.contains(p10)) return true;
    return false;
  }

  /// Returns true if a `matched_*` entry in the contacts list belongs to the current user.
  static bool isOwnMatchedEntry({
    required ScannedContactModel contact,
    required String? ownUserId,
    required Set<String> ownNormalizedPhones,
  }) {
    if (!contact.id.startsWith('matched_')) return false;
    final uid = (contact.matchedUserId ?? '').trim();
    if (ownUserId != null &&
        ownUserId.isNotEmpty &&
        (uid == ownUserId || contact.id == 'matched_$ownUserId')) {
      return true;
    }
    return allContactPhones(contact).any((p) {
      final p10 = PhoneNormalizer.last10(p);
      return p10.length >= 7 && ownNormalizedPhones.contains(p10);
    });
  }
}
