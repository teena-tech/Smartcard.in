import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/core/di/app_di.dart';
import 'package:smartcard_flutter/core/widgets/whatsapp_logo_icon.dart';
import 'package:smartcard_flutter/features/manage_cards_screen/presentation/view/widgets/manage_cards_edit_sheet.dart';
import 'package:smartcard_flutter/features/smart_card_list_screen/data/models/card_model.dart';

class _FakeCardViewModel extends CardViewModel {
  final CardProfileDetails _details;
  _FakeCardViewModel(this._details);

  @override
  CardState build() => CardState(selectedCardDetails: _details);

  @override
  CardProfileDetails? get selectedCardDetails => _details;
}

class _FakeThemeViewModel extends ThemeViewModel {
  @override
  ThemeState build() => const ThemeState();
}

void main() {
  testWidgets('Contact Details sheet displays crisp WhatsAppLogoIcon on WhatsApp number field', (tester) async {
    final details = CardProfileDetails(
      companyEmails: ['test@example.com'],
      contactNumbers: ['9876543210'],
      whatsappNumbers: [''],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          cardViewModelProvider.overrideWith(() => _FakeCardViewModel(details)),
          themeViewModelProvider.overrideWith(_FakeThemeViewModel.new),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SectionEditSheet(
              sectionId: 'section-company-contact',
              cropImageCallback: (_, _) async => null,
              resolveImgUrlCallback: (p, _, _) => p ?? '',
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('WhatsApp number'), findsOneWidget);
    expect(find.byType(WhatsAppLogoIcon), findsOneWidget);
  });

  testWidgets('Social Media & Websites Add button uses red background and silver text', (tester) async {
    final details = CardProfileDetails();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          cardViewModelProvider.overrideWith(() => _FakeCardViewModel(details)),
          themeViewModelProvider.overrideWith(_FakeThemeViewModel.new),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SectionEditSheet(
              sectionId: 'section-social',
              cropImageCallback: (_, _) async => null,
              resolveImgUrlCallback: (p, _, _) => p ?? '',
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final addTextFinder = find.text('Add');
    expect(addTextFinder, findsOneWidget);

    final addText = tester.widget<Text>(addTextFinder);
    expect(addText.style?.color, const Color(0xFFDADDE2));

    final addButtonFinder = find.ancestor(
      of: addTextFinder,
      matching: find.byType(ElevatedButton),
    );
    expect(addButtonFinder, findsOneWidget);

    final addButton = tester.widget<ElevatedButton>(addButtonFinder);
    expect(
      addButton.style?.backgroundColor?.resolve(<WidgetState>{}),
      AppColors.primaryRed,
    );

    await tester.enterText(find.byType(TextField).first, 'https://instagram.com/smartcard');
    await tester.tap(addButtonFinder);
    await tester.pump();
    expect(find.text('Instagram'), findsOneWidget);
  });
}
