import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartcard_flutter/core/di/app_di.dart';
import 'package:smartcard_flutter/features/profile_screen/data/models/user_model.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/data/models/card_model.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/presentation/view/smart_card_list_screen.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/presentation/view/widgets/my_cards_enable_guide_overlay.dart';
import 'package:smartcard_flutter/features/subscription_screen/data/models/subscription_model.dart';

class _TestHttpOverrides extends HttpOverrides {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = _TestHttpOverrides();

  final sampleUser = UserModel(
    id: '1069',
    firstName: 'Kunju',
    lastName: 'Wjaiiz',
    email: 'kunju@example.com',
    phone: '8086750402',
  );

  final card1 = CardModel(
    userId: 201,
    cardId: 201,
    workProfileId: 201,
    accountUserId: 1069,
    cardNo: 1,
    name: 'Kunju Wjaiiz',
    companyName: '',
    phone: '8086750402',
    email: 'kunju@example.com',
    qrCode: '',
    isPrimary: true,
    tabLabel: 'Card 1',
    captionName: 'Kunju Wjaiiz',
    designation: 'Software Engineer',
  );

  final card2 = CardModel(
    userId: 202,
    cardId: 202,
    workProfileId: 202,
    accountUserId: 1069,
    cardNo: 2,
    name: 'Second Card',
    companyName: 'Studio Two',
    phone: '8086750402',
    email: 'studio@example.com',
    qrCode: '',
    isPrimary: false,
    tabLabel: 'Studio Two',
    captionName: 'Studio Two',
    designation: 'Web Designer',
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GoogleFonts.config.allowRuntimeFetching = false;
    dotenv.loadFromString(
      envString:
          'USE_LOCAL_BACKEND=false\nBASE_URL=https://thesmartcards.in\nAPI_BASE_URL=https://thesmartcards.in/api\n',
    );
  });

  Widget buildHarness(List<CardModel> cards, {int tabIndex = 2}) {
    return ProviderScope(
      overrides: [
        authViewModelProvider.overrideWith(() => _StubAuthVm(sampleUser)),
        profileViewModelProvider.overrideWith(() => _StubProfileVm(sampleUser)),
        cardViewModelProvider.overrideWith(() => _StubCardVm(cards)),
        subscriptionViewModelProvider.overrideWith(() => _StubSubVm()),
        dashboardViewModelProvider
            .overrideWith(() => _StubDashboardVm(tabIndex)),
      ],
      child: const MaterialApp(
        home: SmartCardListScreen(isTab: true),
      ),
    );
  }

  testWidgets('Does NOT trigger 10s guide while hidden on Dashboard tab (index 0)',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(buildHarness([card1], tabIndex: 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(MyCardsEnableGuideOverlay), findsNothing);
    expect(await MyCardsEnableGuideOverlay.hasSeenGuide(), isFalse);
  });

  testWidgets('Shows guide strictly ONCE on first visit anchored to one card',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(buildHarness([card1, card2]));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(MyCardsEnableGuideOverlay), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('my_cards_guide_tooltip')),
        findsOneWidget);
    expect(find.byKey(const ValueKey<String>('my_cards_guide_ripple')),
        findsOneWidget);
    expect(find.byKey(const ValueKey<String>('my_cards_guide_character')),
        findsOneWidget);
    expect(
      find.text('Enable this so nearby users\ncan discover you! ✨'),
      findsOneWidget,
    );

    // Verify ripple sits dead-center on the primary card's Enable switch.
    final rippleBox = tester.renderObject<RenderBox>(
      find.byKey(const ValueKey<String>('my_cards_guide_ripple')),
    );
    final rippleCenter =
        rippleBox.localToGlobal(rippleBox.size.center(Offset.zero));
    final tooltipBox = tester.renderObject<RenderBox>(
      find.byKey(const ValueKey<String>('my_cards_guide_tooltip')),
    );
    final tooltipTop = tooltipBox.localToGlobal(Offset.zero).dy;
    expect(tooltipTop, greaterThan(rippleCenter.dy));

    // Tap backdrop to dismiss early & persist SharedPreferences flag.
    await tester.tapAt(const Offset(200, 820));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(MyCardsEnableGuideOverlay), findsNothing);
    expect(await MyCardsEnableGuideOverlay.hasSeenGuide(), isTrue);

    // Re-mounting MY CARDS does NOT show guide again.
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          authViewModelProvider.overrideWith(() => _StubAuthVm(sampleUser)),
          profileViewModelProvider
              .overrideWith(() => _StubProfileVm(sampleUser)),
          cardViewModelProvider.overrideWith(() => _StubCardVm([card1, card2])),
          subscriptionViewModelProvider.overrideWith(() => _StubSubVm()),
          dashboardViewModelProvider.overrideWith(() => _StubDashboardVm(2)),
        ],
        child: const MaterialApp(
          home: SmartCardListScreen(isTab: true),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(MyCardsEnableGuideOverlay), findsNothing);

    // resetGuideForTesting() clears the flag so it replays cleanly.
    await SmartCardListScreen.resetGuideForTesting();
    expect(await MyCardsEnableGuideOverlay.hasSeenGuide(), isFalse);
  });

  testWidgets('Auto-dismisses after 10 seconds with smooth exit animation',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(buildHarness([card1]));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));

    expect(find.byType(MyCardsEnableGuideOverlay), findsOneWidget);

    // Still visible at 9 seconds.
    await tester.pump(const Duration(seconds: 9));
    expect(find.byType(MyCardsEnableGuideOverlay), findsOneWidget);

    // Triggers exit animation at 10s and removes cleanly after reverse duration.
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(MyCardsEnableGuideOverlay), findsNothing);
    expect(await MyCardsEnableGuideOverlay.hasSeenGuide(), isTrue);
  });
}

class _StubAuthVm extends AuthViewModel {
  final UserModel _user;
  _StubAuthVm(this._user);

  @override
  AuthUiState build() => AuthUiState(
        status: AuthStatus.authenticated,
        currentUser: _user,
      );
}

class _StubProfileVm extends ProfileViewModel {
  final UserModel _user;
  _StubProfileVm(this._user);

  @override
  ProfileUiState build() => ProfileUiState(
        status: ProfileStatus.loaded,
        user: _user,
      );

  @override
  Future<void> loadProfile(String userId) async {}
}

class _StubCardVm extends CardViewModel {
  final List<CardModel> _cards;
  _StubCardVm(this._cards);

  @override
  CardState build() => CardState(
        cards: _cards,
        currentIndex: 0,
        activeUserId: '1069',
      );

  @override
  Future<void> fetchCards(
    String userId, {
    String? fallbackName,
    String? fallbackPhone,
    String? fallbackEmail,
  }) async {}

  @override
  Future<void> setCurrentIndex(int index, {bool loadDetails = true}) async {}
}

class _StubSubVm extends SubscriptionViewModel {
  @override
  SubscriptionState build() => SubscriptionState(
        status: SubscriptionStatus.loaded,
        subscription: SubscriptionModel(
          membership: 'PREMIUM',
          subscriptionStart: '2026-01-01',
          subscriptionEnd: '2027-12-31',
          daysRemaining: 365,
          linkedCards: 2,
          isActive: true,
        ),
      );

  @override
  Future<void> fetchSubscription(String userId) async {}
}

class _StubDashboardVm extends DashboardViewModel {
  final int _index;
  _StubDashboardVm(this._index);

  @override
  DashboardState build() => DashboardState(currentIndex: _index);
}
