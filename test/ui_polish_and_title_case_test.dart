import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartcard_flutter/core/di/app_di.dart';
import 'package:smartcard_flutter/core/utils/title_case_formatter.dart';
import 'package:smartcard_flutter/core/widgets/master_app_bar.dart';
import 'package:smartcard_flutter/core/widgets/master_bottom_nav.dart';
import 'package:smartcard_flutter/features/profile_screen/data/models/user_model.dart';

class _FakeAuthVm extends AuthViewModel {
  final UserModel _user;
  _FakeAuthVm(this._user);

  @override
  AuthUiState build() =>
      AuthUiState(currentUser: _user, status: AuthStatus.authenticated);
}

class _FakeProfileVm extends ProfileViewModel {
  final UserModel _user;
  _FakeProfileVm(this._user);

  @override
  ProfileUiState build() =>
      ProfileUiState(user: _user, status: ProfileStatus.loaded);

  @override
  Future<void> loadProfile(String userId) async {}
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('TitleCaseFormatter', () {
    test('normalizes lowercase and OCR-glitched names/companies to Title Case', () {
      expect(TitleCaseFormatter.toTitleCase('sVentures'), 'Sventures');
      expect(TitleCaseFormatter.toTitleCase('annanika szakjniksz'), 'Annanika Szakjniksz');
      expect(TitleCaseFormatter.toTitleCase('SACRAMENTO VENTURES'), 'Sacramento Ventures');
      expect(TitleCaseFormatter.toTitleCase('c.m verghese'), 'C.M Verghese');
      expect(TitleCaseFormatter.toTitleCase('C.M Verghese'), 'C.M Verghese');
      expect(TitleCaseFormatter.toTitleCase('TechVarna Solutions Pvt Ltd'),
          'TechVarna Solutions Pvt Ltd');
      expect(TitleCaseFormatter.toTitleCase('co-founder'), 'Co-Founder');
    });

    test('TitleCaseTextInputFormatter capitalizes word starts while typing', () {
      final formatter = TitleCaseTextInputFormatter();
      final result = formatter.formatEditUpdate(
        const TextEditingValue(text: 'sakr'),
        const TextEditingValue(
          text: 'sacramento ventures',
          selection: TextSelection.collapsed(offset: 19),
        ),
      );
      expect(result.text, 'Sacramento Ventures');
    });
  });

  group('MasterAppBar overlap prevention', () {
    testWidgets('title and wide Advanced action button never overlap on narrow screens',
        (tester) async {
      final user = UserModel(id: '1069', firstName: 'Test', lastName: 'User');
      tester.view.physicalSize = const Size(360, 760);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authViewModelProvider.overrideWith(() => _FakeAuthVm(user)),
            profileViewModelProvider.overrideWith(() => _FakeProfileVm(user)),
          ],
          child: MaterialApp(
            home: Scaffold(
              appBar: MasterAppBar(
                titleText: 'Contact Preview',
                showBackButton: true,
                extraActions: [
                  TextButton.icon(
                    key: const ValueKey('advanced_btn'),
                    onPressed: () {},
                    icon: const Icon(Icons.tune_rounded, size: 15, color: Colors.white),
                    label: const Text('Advanced', style: TextStyle(color: Colors.white)),
                  ),
                ],
              ),
              body: const SizedBox.shrink(),
            ),
          ),
        ),
      );
      await tester.pump();

      final titleBox = tester.getRect(find.text('Contact Preview'));
      final advBox = tester.getRect(find.byKey(const ValueKey('advanced_btn')));
      expect(titleBox.right <= advBox.left, isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  group('MasterBottomNav sliding U-cradle', () {
    testWidgets('renders all 4 tabs and animates cleanly across indices without overflow',
        (tester) async {
      int tapped = 0;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              extendBody: true,
              body: const SizedBox.expand(),
              bottomNavigationBar: MasterBottomNav(
                currentIndex: 1,
                onTap: (i) => tapped = i,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Contacts'), findsOneWidget);
      expect(find.text('Scan'), findsOneWidget);
      expect(find.text('Share'), findsOneWidget);

      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();
      expect(tapped, 3);
      expect(tester.takeException(), isNull);
    });
  });
}
