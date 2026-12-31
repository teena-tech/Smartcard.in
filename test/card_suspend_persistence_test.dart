import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartcard_flutter/core/di/app_di.dart';
import 'package:smartcard_flutter/features/customize_theme_screen/data/repositories/theme_repository.dart';
import 'package:smartcard_flutter/features/profile_screen/data/repositories/user_repository.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/data/models/card_model.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/data/repositories/card_repository.dart';

class _FakeCardRepository extends CardRepository {
  List<CardModel> serverCards;

  _FakeCardRepository(this.serverCards);

  @override
  Future<List<CardModel>> getCards(
    String userId, {
    String fallbackName = '',
    String fallbackPhone = '',
    String? fallbackEmail,
  }) async {
    return List<CardModel>.from(serverCards);
  }
}

class _FakeUserRepository extends UserRepository {
  final _FakeCardRepository cardRepo;

  _FakeUserRepository(this.cardRepo);

  @override
  Future<CardProfileDetails?> getCardProfileDetails(
    String userId, {
    int? workProfileId,
  }) async {
    // Simulate backend /profile omitting work['is_suspended'] so hasExplicitSuspension is false.
    return CardProfileDetails.fromJson({
      'user': {
        'id': int.tryParse(userId) ?? 1069,
        'first_name': 'Kunju',
        'last_name': 'Tester',
        'is_suspended': 0,
      },
      'work': {
        'work_profile_id': workProfileId ?? 793,
        'company_name': 'Company $workProfileId',
      },
    });
  }

  @override
  Future<Map<String, dynamic>?> getUserGallery(
    String userId, {
    int? workProfileId,
  }) async {
    return {'success': true, 'gallery': [], 'youtube_links': [], 'videos': []};
  }

  @override
  Future<Map<String, dynamic>?> getVideoGallery(
    String userId, {
    int? workProfileId,
  }) async {
    return {'success': true, 'links': [], 'videos': []};
  }

  @override
  Future<Map<String, dynamic>?> updateCardProfileDetails(
    String userId,
    Map<String, dynamic> updateData, {
    int? workProfileId,
  }) async {
    return {'success': true};
  }

  @override
  Future<Map<String, dynamic>?> updateCardSuspension(
    String userId,
    int workProfileId, {
    required bool isSuspended,
  }) async {
    return {'success': true, 'is_card_suspended': isSuspended};
  }

  @override
  Future<Map<String, dynamic>?> createUserAdditionalCard(
    String userId,
    Map<String, dynamic> payload,
  ) async {
    final nextId = 800 + cardRepo.serverCards.length;
    final created = CardModel(
      userId: nextId,
      cardId: nextId,
      workProfileId: nextId,
      accountUserId: int.tryParse(userId) ?? 1069,
      cardNo: nextId,
      name: 'New Card $nextId',
      companyName: 'New Co',
      phone: '9999999999',
      email: 'test@example.com',
      qrCode: 'https://thesmartcards.in/profile/$nextId',
      isPrimary: false,
      tabLabel: 'Card $nextId',
      captionName: 'New Co',
      isSuspended: false,
    );
    cardRepo.serverCards = [...cardRepo.serverCards, created];
    return {
      'success': true,
      'data': {
        'additional_card': {
          'card_id': nextId,
          'work_profile_id': nextId,
        },
      },
    };
  }

  @override
  Future<Map<String, dynamic>?> deleteUserAdditionalCard(
    String userId,
    int cardUserId,
    Map<String, dynamic> payload,
  ) async {
    cardRepo.serverCards =
        cardRepo.serverCards.where((c) => c.cardId != cardUserId).toList();
    return {'success': true};
  }
}

class _FakeThemeRepository extends ThemeRepository {
  @override
  Future<Map<String, dynamic>?> getTheme(
    String userId, {
    Map<String, dynamic>? scope,
    int? workProfileId,
  }) async {
    return null;
  }
}

List<CardModel> _seedCards() => [
      CardModel(
        userId: 793,
        cardId: 793,
        workProfileId: 793,
        accountUserId: 1069,
        cardNo: 1,
        name: 'Primary',
        companyName: 'Alpha Co',
        phone: '9999999999',
        email: 'a@test.com',
        qrCode: '',
        isPrimary: true,
        tabLabel: 'Alpha Co',
        captionName: 'Alpha Co',
      ),
      CardModel(
        userId: 794,
        cardId: 794,
        workProfileId: 794,
        accountUserId: 1069,
        cardNo: 2,
        name: 'Secondary 1',
        companyName: 'Beta Co',
        phone: '9999999999',
        email: 'b@test.com',
        qrCode: '',
        isPrimary: false,
        tabLabel: 'Beta Co',
        captionName: 'Beta Co',
      ),
      CardModel(
        userId: 798,
        cardId: 798,
        workProfileId: 798,
        accountUserId: 1069,
        cardNo: 3,
        name: 'Secondary 2',
        companyName: 'Gamma Co',
        phone: '9999999999',
        email: 'c@test.com',
        qrCode: '',
        isPrimary: false,
        tabLabel: 'Gamma Co',
        captionName: 'Gamma Co',
      ),
    ];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CardProfileDetails suspension parsing', () {
    test('does not leak primary user suspension onto non-empty work payload without flag', () {
      final details = CardProfileDetails.fromJson({
        'user': {'id': 1069, 'is_suspended': 1},
        'work': {'work_profile_id': 794, 'company_name': 'Beta Co'},
      });

      expect(details.hasExplicitSuspension, isFalse);
      expect(details.isSuspended, isFalse);
    });

    test('reads explicit work suspension and primary empty-work suspension', () {
      final workSuspended = CardProfileDetails.fromJson({
        'user': {'id': 1069, 'is_suspended': 0},
        'work': {'work_profile_id': 794, 'is_suspended': 1},
      });
      expect(workSuspended.hasExplicitSuspension, isTrue);
      expect(workSuspended.isSuspended, isTrue);

      final primarySuspended = CardProfileDetails.fromJson({
        'user': {'id': 1069, 'is_suspended': 1},
        'work': <String, dynamic>{},
      });
      expect(primarySuspended.hasExplicitSuspension, isTrue);
      expect(primarySuspended.isSuspended, isTrue);
    });
  });

  group('CardViewModel suspension persistence across Create New Card & reloads', () {
    testWidgets('creating a new card keeps previously suspended cards suspended', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final fakeCardRepo = _FakeCardRepository(_seedCards());
      final fakeUserRepo = _FakeUserRepository(fakeCardRepo);
      final fakeThemeRepo = _FakeThemeRepository();

      late BuildContext capturedContext;
      late CardViewModel viewModel;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            cardViewModelProvider.overrideWith(
              () => CardViewModel(fakeCardRepo, fakeUserRepo, fakeThemeRepo),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) {
                  capturedContext = context;
                  viewModel = ref.read(cardViewModelProvider.notifier);
                  ref.watch(cardViewModelProvider);
                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
        ),
      );

      await viewModel.init(
        userId: '1069',
        fallbackName: 'Kunju',
        fallbackPhone: '9999999999',
      );
      await tester.pump();

      // Suspend card 0 (793) and card 2 (798), leaving card 1 (794) active.
      await viewModel.toggleSuspensionForCardIndex(0);
      await viewModel.toggleSuspensionForCardIndex(2);
      expect(viewModel.cards[0].isSuspended, isTrue);
      expect(viewModel.cards[1].isSuspended, isFalse);
      expect(viewModel.cards[2].isSuspended, isTrue);

      // Trigger Create New Card dialog and confirm "Yes".
      final createFuture = viewModel.handleAddMoreCard(capturedContext);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Yes'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await createFuture;

      expect(viewModel.cards.length, equals(4));
      expect(viewModel.cards[0].workProfileId, equals(793));
      expect(viewModel.cards[0].isSuspended, isTrue);
      expect(viewModel.cards[1].workProfileId, equals(794));
      expect(viewModel.cards[1].isSuspended, isFalse);
      expect(viewModel.cards[2].workProfileId, equals(798));
      expect(viewModel.cards[2].isSuspended, isTrue);
      expect(viewModel.cards[3].isSuspended, isFalse);
      expect(viewModel.currentIndex, equals(3));

      // Verify fresh ViewModel restart keeps suspended cards and respects explicit Unsuspend.
      final restartedContainer = ProviderContainer(
        overrides: [
          cardViewModelProvider.overrideWith(
            () => CardViewModel(fakeCardRepo, fakeUserRepo, fakeThemeRepo),
          ),
        ],
      );
      addTearDown(restartedContainer.dispose);

      final restartedVm = restartedContainer.read(cardViewModelProvider.notifier);
      await restartedVm.init(
        userId: '1069',
        fallbackName: 'Kunju',
        fallbackPhone: '9999999999',
      );
      expect(restartedVm.cards[0].isSuspended, isTrue);
      expect(restartedVm.cards[1].isSuspended, isFalse);
      expect(restartedVm.cards[2].isSuspended, isTrue);
      expect(restartedVm.cards[3].isSuspended, isFalse);

      // Explicit unsuspend of card 0 persists even after subsequent fetchCards/delete.
      await restartedVm.toggleSuspensionForCardIndex(0);
      expect(restartedVm.cards[0].isSuspended, isFalse);

      await restartedVm.deleteCardAtIndex(1);
      expect(restartedVm.cards.length, equals(3));
      expect(restartedVm.cards[0].workProfileId, equals(793));
      expect(restartedVm.cards[0].isSuspended, isFalse);
      expect(restartedVm.cards[1].workProfileId, equals(798));
      expect(restartedVm.cards[1].isSuspended, isTrue);
    });
  });
}
