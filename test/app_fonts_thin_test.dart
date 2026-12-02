import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:smartcard_flutter/core/constants/app_colors.dart';
import 'package:smartcard_flutter/core/constants/app_fonts.dart';
import 'package:smartcard_flutter/core/constants/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('AppFonts normal typography', () {
    test('AppFonts.poppins and textTheme preserve requested font weights', () {
      final boldStyle = AppFonts.poppins(fontWeight: FontWeight.bold);
      final mediumStyle = AppFonts.poppins(fontWeight: FontWeight.w500);
      final normalStyle = AppFonts.poppins(fontWeight: FontWeight.w400);
      final defaultStyle = AppFonts.poppins();

      expect(boldStyle.fontWeight, FontWeight.bold);
      expect(mediumStyle.fontWeight, FontWeight.w500);
      expect(normalStyle.fontWeight, FontWeight.w400);
      expect(defaultStyle.fontWeight, isNull);

      final theme = AppTheme.getTheme(AppThemeMode.light);
      expect(theme.appBarTheme.titleTextStyle?.fontWeight, FontWeight.bold);
    });
  });
}
