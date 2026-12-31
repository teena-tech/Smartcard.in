import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:smartcard_flutter/core/database/hive_scan_database.dart';
import 'package:smartcard_flutter/core/database/sqlite_database.dart';
import 'package:smartcard_flutter/features/contacts_screen/data/models/scanned_contact_model.dart';
import 'package:smartcard_flutter/features/contacts_screen/presentation/viewmodel/contact_viewmodel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    dotenv.loadFromString(
      envString:
          'USE_LOCAL_BACKEND=false\nBASE_URL=https://thesmartcards.in\nAPI_BASE_URL=https://thesmartcards.in/api\n',
    );
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'user_id': 'user_self_999',
      'cached_user_profile': jsonEncode({
        'id': 'user_self_999',
        'phone': '+91 90000 11111',
      }),
      'cached_smart_card_count_v1': 5,
      'cached_scanned_count_v1': 4,
    });
    ContactViewModel.resetGlobalMemoryCacheForTesting();
    await HiveScanDatabase.clearAll();
    await SqliteDatabase.clearAllContacts();
  });

  tearDown(() async {
    await HiveScanDatabase.clearAll();
    await SqliteDatabase.clearAllContacts();
  });

  ScannedContactModel makeContact({
    required String id,
    required String name,
    required String phone,
    String company = '',
    String source = 'scanned',
    String? deviceContactId,
    bool isMatched = false,
    String? matchedUserId,
  }) {
    return ScannedContactModel(
      id: id,
      name: name,
      company: company,
      designation: '',
      phone: phone,
      email: '',
      website: '',
      address: '',
      socialLinks: const [],
      source: source,
      deviceContactId: deviceContactId,
      isMatched: isMatched,
      matchedUserId: matchedUserId,
      createdAt: DateTime(2026, 12, 18),
    );
  }

  group('Refresh Count Stability & Cache Pruning Tests', () {
    test('HiveScanDatabase snapshot replacement prunes stale and empty keys', () async {
      final s1 = makeContact(id: 'scan_1', name: 'Scan 1', phone: '9876500001');
      final s2 = makeContact(id: 'scan_2', name: 'Scan 2', phone: '9876500002');
      final m1 = makeContact(
        id: 'matched_1',
        name: 'Matched 1',
        phone: '9876500003',
        source: 'phone',
        isMatched: true,
        matchedUserId: '1',
      );

      await HiveScanDatabase.saveAllScannedRecords([s1, s2]);
      await HiveScanDatabase.saveAllSmartCardRecords([m1]);
      expect(HiveScanDatabase.getAllScannedRecords().length, 2);
      expect(HiveScanDatabase.getAllSmartCardRecords().length, 1);

      // Replacing with smaller snapshot drops removed key scan_2
      await HiveScanDatabase.saveAllScannedRecords([s1]);
      expect(HiveScanDatabase.getAllScannedRecords().map((e) => e.id).toList(), ['scan_1']);

      // Replacing with empty snapshot clears stale smart card records instead of leaving ghosts
      await HiveScanDatabase.saveAllSmartCardRecords(const []);
      expect(HiveScanDatabase.getAllSmartCardRecords(), isEmpty);
    });

    test('Counts exclude self matched record, deduplicate smart cards, and unlink stale scan deviceContactId', () async {
      final vm = ContactViewModel();

      final selfMatched = makeContact(
        id: 'matched_user_self_999',
        name: 'My Own Number',
        phone: '+91 90000 11111',
        source: 'phone',
        isMatched: true,
        matchedUserId: 'user_self_999',
      );

      final scanSmart1 = makeContact(
        id: '101',
        name: 'B Dhamotharan',
        company: 'Theni Blue Metal Limited',
        phone: '9789199999',
        deviceContactId: 'old_dev_id_101',
        isMatched: true,
        matchedUserId: 'u_101',
      );

      // Duplicate smart entry for same phone without matchedUserId should be deduplicated
      final dupPhoneSmart1 = makeContact(
        id: 'matched_9789199999',
        name: 'Dhamotharan Duplicate',
        phone: '+919789199999',
        source: 'phone',
        deviceContactId: 'dev_999',
        isMatched: true,
      );

      final scanPlain = makeContact(
        id: '102',
        name: 'Customer CARE',
        phone: '918129920734',
        deviceContactId: 'old_dev_id_102',
      );

      await SqliteDatabase.saveContacts([selfMatched, scanSmart1, dupPhoneSmart1, scanPlain]);
      await vm.saveScannedContact(scanPlain);

      expect(vm.scannedContactsCount, 2); // 101 + 102 (matched_ entries excluded)
      expect(vm.smartCardContactsCount, 1); // Only u_101 (self excluded, dup phone deduped)

      // Deleting device contact removes phone/matched_9789199999 but keeps scans & unlinks old_dev_id_*
      await vm.syncDeletedDeviceContacts({'active_dev_only'});

      expect(vm.scannedContactsCount, 2);
      final updatedScan1 = vm.allContacts.firstWhere((c) => c.id == '101');
      expect(updatedScan1.deviceContactId, isNull);
      expect(vm.allContacts.any((c) => c.id == 'matched_9789199999'), isFalse);

      // Deleting remaining contacts updates counts to 0 instead of keeping stale SharedPreferences counts
      await vm.deleteContact('101');
      await vm.deleteContact('102');
      expect(vm.scannedContactsCount, 0);
      expect(vm.smartCardContactsCount, 0);
    });
  });
}
