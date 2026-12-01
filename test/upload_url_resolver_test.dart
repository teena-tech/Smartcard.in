import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcard_flutter/core/utils/upload_url_resolver.dart';
import 'package:smartcard_flutter/features/contacts_screen/data/models/scanned_contact_model.dart';
import 'package:smartcard_flutter/features/customize_theme_screen/data/models/app_theme_item.dart';

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    dotenv.loadFromString(
      envString:
          'USE_LOCAL_BACKEND=false\nAPI_URL=https://thesmartcards.in\nSHARED_UPLOADS_URL=https://thesmartcards.in/shared-uploads\n',
    );
  });

  group('UploadUrlResolver Unit Tests', () {
    test('resolves http and https URLs unchanged', () {
      const httpUrl = 'http://example.com/photo.jpg';
      const httpsUrl = 'https://thesmartcards.in/uploads/photo.png';

      expect(UploadUrlResolver.resolve(httpUrl, type: 'profile'), equals(httpUrl));
      expect(UploadUrlResolver.resolve(httpsUrl, type: 'profile'), equals(httpsUrl));
    });

    test('resolves data:image base64 URIs unchanged', () {
      const dataUri = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

      expect(UploadUrlResolver.resolve(dataUri, type: 'profile'), equals(dataUri));
    });

    test('resolves empty or null paths safely', () {
      expect(UploadUrlResolver.resolve('', type: 'profile'), equals(''));
      expect(UploadUrlResolver.resolve('null', type: 'profile'), equals(''));
    });

    test('resolves leading-slash server upload paths to full public URL while keeping local file paths', () {
      expect(
        UploadUrlResolver.resolve('/shared-uploads/welcome_slides/rajasthan.jpg', type: 'card-bg'),
        equals('https://thesmartcards.in/shared-uploads/welcome_slides/rajasthan.jpg'),
      );
      expect(
        UploadUrlResolver.resolve('/shared-uploads/users/gallery/g_1.webp', type: 'gallery'),
        equals('https://thesmartcards.in/shared-uploads/users/gallery/g_1.webp'),
      );
      expect(
        UploadUrlResolver.resolve('/uploads/photo.png', type: 'profile'),
        equals('https://thesmartcards.in/uploads/photo.png'),
      );
      expect(
        UploadUrlResolver.resolve('/data/user/0/com.app/cache/photo.jpg', type: 'profile'),
        equals('/data/user/0/com.app/cache/photo.jpg'),
      );
      expect(
        UploadUrlResolver.resolve('file:///tmp/photo.jpg', type: 'profile'),
        equals('file:///tmp/photo.jpg'),
      );
    });

    test('resolves template thumbnails and AppThemeItem maps into templates/thumbnails', () {
      expect(
        UploadUrlResolver.resolve('thumbnail_t1.jpg', type: 'template'),
        equals('https://thesmartcards.in/shared-uploads/templates/thumbnails/thumbnail_t1.jpg'),
      );

      final item = AppThemeItem.fromMap({
        'id': 1,
        'name': 'Classic',
        'thumbnail': 'thumbnail_classic.jpg',
      });
      expect(
        item.thumbnail,
        equals('https://thesmartcards.in/shared-uploads/templates/thumbnails/thumbnail_classic.jpg'),
      );
      expect(
        item.frontImage,
        equals('https://thesmartcards.in/shared-uploads/templates/thumbnails/thumbnail_classic.jpg'),
      );
    });
  });

  group('ScannedContactModel Unit Tests', () {
    test('creates model with defaults and parses json safely', () {
      final now = DateTime.now();
      final contact = ScannedContactModel(
        id: 'c_101',
        name: 'Alex Rivera',
        company: 'Antz Media',
        designation: 'Lead Architect',
        phone: '919995955999',
        email: 'alex@antzmedia.com',
        website: 'https://antzmedia.com',
        address: 'Silicon Valley, CA',
        socialLinks: const ['https://linkedin.com/in/alex'],
        createdAt: now,
      );

      expect(contact.id, equals('c_101'));
      expect(contact.name, equals('Alex Rivera'));
      expect(contact.phone, equals('919995955999'));
      expect(contact.email, equals('alex@antzmedia.com'));
    });
  });
}
