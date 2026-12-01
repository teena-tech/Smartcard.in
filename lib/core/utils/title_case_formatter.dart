import 'package:flutter/services.dart';

/// Utilities for formatting human names, companies, designations, and addresses
/// in clean Title Case (including noisy ML Kit OCR outputs like `sVentures` or
/// `SACRAMENTO`).
class TitleCaseFormatter {
  TitleCaseFormatter._();

  static String toTitleCase(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return '';

    final words = trimmed.split(RegExp(r'\s+'));
    return words.map(_formatWord).join(' ');
  }

  static String _formatWord(String word) {
    if (word.isEmpty) return word;

    // Handle dotted initials/abbreviations like `c.m`, `C.M`, `dr.`, `Pvt.Ltd`
    if (word.contains('.')) {
      return word.split('.').map((part) {
        if (part.isEmpty) return '';
        if (part.length == 1) return part.toUpperCase();
        return _formatSimpleToken(part);
      }).join('.');
    }

    // Handle hyphenated names/titles like `co-founder` -> `Co-Founder`
    if (word.contains('-')) {
      return word.split('-').map(_formatSimpleToken).join('-');
    }

    return _formatSimpleToken(word);
  }

  static String _formatSimpleToken(String token) {
    if (token.isEmpty) return token;

    // Locate the first ASCII letter in the token (skipping quotes/brackets like `(Tech`)
    final match = RegExp(r'[A-Za-z]').firstMatch(token);
    if (match == null) return token;

    final idx = match.start;
    final prefix = token.substring(0, idx);
    final core = token.substring(idx);
    if (core.isEmpty) return token;

    final firstChar = core[0];
    final rest = core.substring(1);
    final startsLower = firstChar == firstChar.toLowerCase() &&
        firstChar != firstChar.toUpperCase();

    // Check if the alphabetic portion is ALL CAPS.
    final alphaOnly = core.replaceAll(RegExp(r'[^A-Za-z]'), '');
    final isAllUpper = alphaOnly.length >= 5 && alphaOnly == alphaOnly.toUpperCase();

    if (startsLower || isAllUpper) {
      return '$prefix${firstChar.toUpperCase()}${rest.toLowerCase()}';
    }

    // Already starts with an uppercase letter and is either mixed-case (e.g.
    // `TechVarna`, `SmartCard`) or a short acronym (e.g. `CEO`, `BAMS`).
    return token;
  }
}

/// Automatically capitalizes the start of every word as the user types while
/// preserving the active cursor/selection offset.
class TitleCaseTextInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    if (text.isEmpty) return newValue;

    final buffer = StringBuffer();
    bool capitalizeNext = true;

    for (int i = 0; i < text.length; i++) {
      final ch = text[i];
      if (capitalizeNext && RegExp(r'[a-z]').hasMatch(ch)) {
        buffer.write(ch.toUpperCase());
        capitalizeNext = false;
      } else {
        buffer.write(ch);
        capitalizeNext = ch == ' ' || ch == '\n' || ch == '-';
      }
    }

    final formatted = buffer.toString();
    if (formatted == text) return newValue;

    return TextEditingValue(
      text: formatted,
      selection: newValue.selection,
      composing: newValue.composing,
    );
  }
}
