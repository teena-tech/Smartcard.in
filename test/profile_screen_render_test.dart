import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartcard_flutter/core/widgets/master_app_bar.dart';
import 'package:smartcard_flutter/features/manage_cards_screen/presentation/view/manage_card_screens.dart';
import 'package:smartcard_flutter/features/profile_screen/presentation/view/profile_screen.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/data/models/card_model.dart';
import 'package:smartcard_flutter/features/subscription_screen/data/models/subscription_model.dart';
import 'package:smartcard_flutter/features/profile_screen/data/models/user_model.dart';
import 'package:smartcard_flutter/core/di/app_di.dart';

class FakeAuthViewModel extends AuthViewModel {
  final UserModel _fakeUser;
  FakeAuthViewModel(this._fakeUser);

  @override
  AuthUiState build() => AuthUiState(
        currentUser: _fakeUser,
        status: AuthStatus.authenticated,
      );
}

class FakeProfileViewModel extends ProfileViewModel {
  final UserModel _fakeUser;
  FakeProfileViewModel(this._fakeUser);

  @override
  ProfileUiState build() => ProfileUiState(
        user: _fakeUser,
        status: ProfileStatus.loaded,
      );

  @override
  Future<void> loadProfile(String userId) async {}
}

class FakeSubscriptionViewModel extends SubscriptionViewModel {
  @override
  SubscriptionState build() => SubscriptionState(
        subscription: SubscriptionModel(
          membership: 'PREMIUM',
          subscriptionStart: '2026-01-01',
          subscriptionEnd: '2026-12-31',
          daysRemaining: 365,
          linkedCards: 1,
          isActive: true,
        ),
      );

  @override
  Future<void> fetchSubscription(String userId) async {}
}

class FakeCardViewModel extends CardViewModel {
  final CardModel _card;
  final CardProfileDetails _details;

  FakeCardViewModel(this._card, this._details);

  @override
  CardState build() => CardState(
        cards: [_card],
        selectedCardDetails: _details,
        activeUserId: '1069',
      );

  @override
  List<CardModel> get cards => [_card];

  @override
  CardModel? get currentCard => _card;

  @override
  CardProfileDetails? get selectedCardDetails => _details;

  @override
  bool get isLoading => false;

  @override
  String? get errorMessage => null;

  @override
  String get successMessage => '';

  @override
  bool get isSuspended => false;

  @override
  String get userId => '1069';

  @override
  Future<void> init({
    required String userId,
    required String fallbackName,
    required String fallbackPhone,
    String? fallbackEmail,
  }) async {}

  @override
  Future<void> fetchCards(
    String userId, {
    String? fallbackName,
    String? fallbackPhone,
    String? fallbackEmail,
  }) async {}
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('ProfileScreen uses integrated top bar without MasterAppBar', (tester) async {
    final testUser = UserModel(
      id: '1069',
      firstName: 'Teena',
      lastName: 'Davis',
      email: 'teena@example.com',
      phone: '9876543210',
      countryCode: '+91',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authViewModelProvider.overrideWith(() => FakeAuthViewModel(testUser)),
          profileViewModelProvider.overrideWith(() => FakeProfileViewModel(testUser)),
          subscriptionViewModelProvider.overrideWith(FakeSubscriptionViewModel.new),
        ],
        child: const MaterialApp(
          home: ProfileScreen(),
        ),
      ),
    );

    await tester.pump();

    // Verify integrated header rendered with "My Profile" and back button (no MasterAppBar)
    expect(find.byType(MasterAppBar), findsNothing);
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    expect(find.text('My Profile'), findsOneWidget);

    // Verify personal details section is visible and not blank
    expect(find.text('PERSONAL DETAILS'), findsOneWidget);
    expect(find.text('Teena Davis'), findsWidgets);
  });

  testWidgets('ManageCardsScreen uses integrated top bar without MasterAppBar', (tester) async {
    final testUser = UserModel(
      id: '1069',
      firstName: 'Teena',
      lastName: 'Davis',
      email: 'teena@example.com',
      phone: '9876543210',
      countryCode: '+91',
    );
    final testCard = CardModel(
      userId: 1069,
      cardId: 1,
      workProfileId: 1,
      accountUserId: 1069,
      cardNo: 1,
      name: 'Teena Davis',
      companyName: 'Smart Card',
      phone: '9876543210',
      email: 'teena@example.com',
      qrCode: '',
      isPrimary: true,
      tabLabel: 'Primary',
      captionName: 'Primary',
    );
    final testDetails = CardProfileDetails(
      firstName: 'Teena',
      lastName: 'Davis',
      companyName: 'Smart Card',
      email: 'teena@example.com',
      phone: '9876543210',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authViewModelProvider.overrideWith(() => FakeAuthViewModel(testUser)),
          profileViewModelProvider.overrideWith(() => FakeProfileViewModel(testUser)),
          cardViewModelProvider.overrideWith(() => FakeCardViewModel(testCard, testDetails)),
        ],
        child: MaterialApp(
          home: ManageCardsScreen(initialCard: testCard),
        ),
      ),
    );

    await tester.pump();

    expect(find.byType(MasterAppBar), findsNothing);
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    expect(find.text('Manage Card Details'), findsOneWidget);
  });
}
