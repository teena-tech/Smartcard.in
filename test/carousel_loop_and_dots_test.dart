import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/core/di/app_di.dart';
import 'package:smartcard_flutter/core/widgets/carousel_dot_indicator.dart';
import 'package:smartcard_flutter/features/home_screen/presentation/view/widgets/auto_loop_carousel.dart';
import 'package:smartcard_flutter/features/my_cards_screen/presentation/view/mycards.dart';
import 'package:smartcard_flutter/features/profile_screen/data/models/user_model.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/data/models/card_model.dart';

class _FakeCardViewModel extends CardViewModel {
  final List<CardModel> _fakeCards;
  _FakeCardViewModel(this._fakeCards);

  @override
  CardState build() => CardState(cards: _fakeCards);

  @override
  Future<void> setCurrentIndex(int index, {bool loadDetails = true}) async {
    if (index >= 0 && index < _fakeCards.length) {
      state = CardState(cards: _fakeCards, currentIndex: index);
    }
  }
}

class _FakeProfileViewModel extends ProfileViewModel {
  final UserModel _fakeUser;
  _FakeProfileViewModel(this._fakeUser);

  @override
  ProfileUiState build() => ProfileUiState(
        user: _fakeUser,
        status: ProfileStatus.loaded,
      );

  @override
  Future<void> loadProfile(String userId) async {}
}

class _FakeMessageViewModel extends MessageViewModel {
  @override
  MessageState build() => const MessageState();

  @override
  Future<void> loadMessages({bool silent = false}) async {}
}

class _FakeThemeViewModel extends ThemeViewModel {
  @override
  ThemeState build() => const ThemeState();
}

CardModel _makeCard(int index) => CardModel(
      userId: 100 + index,
      cardId: 200 + index,
      workProfileId: 300 + index,
      accountUserId: 1069,
      cardNo: index + 1,
      name: 'User $index',
      companyName: 'Company $index',
      phone: '987654321$index',
      email: 'user$index@example.com',
      qrCode: 'https://thesmartcards.in/?sc=card_$index',
      isPrimary: index == 0,
      tabLabel: 'Card $index',
      captionName: 'Caption $index',
    );

Color? _dotColor(WidgetTester tester, int index) {
  final container = tester.widget<AnimatedContainer>(
    find.byKey(ValueKey('carousel_dot_$index')),
  );
  return (container.decoration as BoxDecoration?)?.color;
}

Future<void> _settleFiniteFrames(WidgetTester tester) async {
  // Use fixed durations because AutoLoopCarousel and MyCardsScreen have repeating tickers.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
  await tester.pump(const Duration(milliseconds: 250));
}

void main() {
  group('CarouselDotIndicator', () {
    testWidgets('renders red dot for active card and silver dots for inactive cards', (tester) async {
      int? tapped;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CarouselDotIndicator(
              count: 3,
              currentIndex: 1,
              onDotTap: (i) => tapped = i,
            ),
          ),
        ),
      );

      expect(_dotColor(tester, 0), CarouselDotIndicator.defaultSilver);
      expect(_dotColor(tester, 1), AppColors.primaryRed);
      expect(_dotColor(tester, 2), CarouselDotIndicator.defaultSilver);

      await tester.tap(find.byKey(const ValueKey('carousel_dot_2')));
      await tester.pump();
      expect(tapped, 2);
    });
  });

  group('AutoLoopCarousel', () {
    testWidgets('auto-loops continuously across cards, syncs red/silver dots via notifier, and resumes on tab switch', (tester) async {
      final reportedPages = <int>[];

      Widget buildCarousel({required bool autoScroll}) {
        return MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 200,
              child: AutoLoopCarousel(
                itemCount: 3,
                autoScroll: autoScroll,
                autoScrollInterval: const Duration(milliseconds: 200),
                animationDuration: const Duration(milliseconds: 60),
                onPageChanged: reportedPages.add,
                itemBuilder: (_, realIndex, _) => Center(
                  child: Text('HomeCard $realIndex'),
                ),
              ),
            ),
          ),
        );
      }

      await tester.pumpWidget(buildCarousel(autoScroll: true));
      expect(find.text('HomeCard 0'), findsOneWidget);

      // Advance cleanly without phase drift across 0 -> 1 -> 2 -> 0 (200ms interval, 60ms anim)
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(reportedPages, equals([1, 2, 0]));

      // Simulate switching away from Home tab (autoScroll=false)
      await tester.pumpWidget(buildCarousel(autoScroll: false));
      await tester.pumpAndSettle();
      final countWhenPaused = reportedPages.length;
      await tester.pump(const Duration(milliseconds: 600));
      expect(reportedPages.length, countWhenPaused);

      // Simulate returning to Home tab (autoScroll=true): must resume looping!
      await tester.pumpWidget(buildCarousel(autoScroll: true));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(reportedPages.length, greaterThan(countWhenPaused));

      await tester.pumpWidget(buildCarousel(autoScroll: false));
      await tester.pumpAndSettle();
    });

    testWidgets('Home carousel updates red/silver dots live via CardViewModel notifier on auto-loop and dot tap', (tester) async {
      final cards = [_makeCard(0), _makeCard(1)];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            cardViewModelProvider.overrideWith(() => _FakeCardViewModel(cards)),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) {
                  final cardState = ref.watch(cardViewModelProvider);
                  return Column(
                    children: [
                      SizedBox(
                        height: 180,
                        child: AutoLoopCarousel(
                          itemCount: cardState.cards.length,
                          initialIndex: cardState.currentIndex,
                          autoScroll: true,
                          autoScrollInterval: const Duration(milliseconds: 250),
                          animationDuration: const Duration(milliseconds: 60),
                          onPageChanged: (realIndex) => ref
                              .read(cardViewModelProvider.notifier)
                              .setCurrentIndex(realIndex, loadDetails: false),
                          itemBuilder: (_, realIndex, _) => Center(
                            child: Text('Card ${cardState.cards[realIndex].companyName}'),
                          ),
                        ),
                      ),
                      CarouselDotIndicator(
                        count: cardState.cards.length,
                        currentIndex: cardState.currentIndex,
                        onDotTap: (index) => ref
                            .read(cardViewModelProvider.notifier)
                            .setCurrentIndex(index, loadDetails: false),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      );

      expect(find.text('Card Company 0'), findsOneWidget);
      expect(_dotColor(tester, 0), AppColors.primaryRed);
      expect(_dotColor(tester, 1), CarouselDotIndicator.defaultSilver);

      // Auto-loop advances to Card 1 AND shifts red dot to dot 1
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.text('Card Company 1'), findsOneWidget);
      expect(_dotColor(tester, 0), CarouselDotIndicator.defaultSilver);
      expect(_dotColor(tester, 1), AppColors.primaryRed);

      // Tapping dot 0 moves back to Card 0 AND shifts red dot to dot 0
      await tester.tap(find.byKey(const ValueKey('carousel_dot_0')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.text('Card Company 0'), findsOneWidget);
      expect(_dotColor(tester, 0), AppColors.primaryRed);
      expect(_dotColor(tester, 1), CarouselDotIndicator.defaultSilver);
    });
  });

  group('Share screen (MyCardsScreen) loop and below dot indicators', () {
    testWidgets('shows below dots (red active, silver inactive), loops manually without auto-scrolling', (tester) async {
      final user = UserModel(
        id: '1069',
        firstName: 'Teena',
        lastName: 'Davis',
        email: 'teena@example.com',
        phone: '9876543210',
        countryCode: '+91',
      );
      final cards = [_makeCard(0), _makeCard(1), _makeCard(2)];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            cardViewModelProvider.overrideWith(() => _FakeCardViewModel(cards)),
            profileViewModelProvider.overrideWith(() => _FakeProfileViewModel(user)),
            messageViewModelProvider.overrideWith(_FakeMessageViewModel.new),
            themeViewModelProvider.overrideWith(_FakeThemeViewModel.new),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: MyCardsScreen(isStandalone: false),
            ),
          ),
        ),
      );
      await tester.pump();

      // Starts aligned on card 0 even when length == 3 (regression for 5000 % 3 bug)
      expect(find.text('Company 0'), findsOneWidget);
      expect(_dotColor(tester, 0), AppColors.primaryRed);
      expect(_dotColor(tester, 1), CarouselDotIndicator.defaultSilver);
      expect(_dotColor(tester, 2), CarouselDotIndicator.defaultSilver);

      // Confirm Share screen does NOT auto-loop over 4 seconds
      await tester.pump(const Duration(seconds: 4));
      expect(find.text('Company 0'), findsOneWidget);
      expect(_dotColor(tester, 0), AppColors.primaryRed);

      // Swipe backward across boundary (0 -> 2) to prove manual infinite loop
      await tester.fling(find.byType(PageView), const Offset(350, 0), 1000);
      await _settleFiniteFrames(tester);
      expect(find.text('Company 2'), findsOneWidget);
      expect(_dotColor(tester, 0), CarouselDotIndicator.defaultSilver);
      expect(_dotColor(tester, 1), CarouselDotIndicator.defaultSilver);
      expect(_dotColor(tester, 2), AppColors.primaryRed);

      // Swipe forward across boundary (2 -> 0) and then tap dot 1
      await tester.fling(find.byType(PageView), const Offset(-350, 0), 1000);
      await _settleFiniteFrames(tester);
      expect(find.text('Company 0'), findsOneWidget);
      expect(_dotColor(tester, 0), AppColors.primaryRed);

      await tester.tap(find.byKey(const ValueKey('carousel_dot_1')));
      await _settleFiniteFrames(tester);
      expect(find.text('Company 1'), findsOneWidget);
      expect(_dotColor(tester, 0), CarouselDotIndicator.defaultSilver);
      expect(_dotColor(tester, 1), AppColors.primaryRed);
      expect(_dotColor(tester, 2), CarouselDotIndicator.defaultSilver);
    });
  });
}
