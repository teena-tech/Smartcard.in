class AiLanguageOption {
  final String code;
  final String englishName;
  final String nativeName;
  final String greeting;

  const AiLanguageOption({
    required this.code,
    required this.englishName,
    required this.nativeName,
    required this.greeting,
  });

  factory AiLanguageOption.fromJson(Map<String, dynamic> json) {
    return AiLanguageOption(
      code: (json['code'] ?? 'en-IN').toString(),
      englishName: (json['english_name'] ?? 'English (India)').toString(),
      nativeName: (json['native_name'] ?? 'English (India)').toString(),
      greeting: (json['greeting'] ?? 'Hi! How can I help you today?').toString(),
    );
  }

  static const List<AiLanguageOption> defaults = [
    AiLanguageOption(
      code: 'en-IN',
      englishName: 'English (India)',
      nativeName: 'English',
      greeting: 'Hi! How can I help with your schedule, contacts, or SmartCard today?',
    ),
    AiLanguageOption(
      code: 'ta-IN',
      englishName: 'Tamil',
      nativeName: 'தமிழ்',
      greeting: 'வணக்கம்! இன்று உங்கள் வேலைகள் அல்லது SmartCard-க்கு எப்படி உதவலாம்?',
    ),
    AiLanguageOption(
      code: 'ml-IN',
      englishName: 'Malayalam',
      nativeName: 'മലയാളം',
      greeting: 'നമസ്കാരം! ഇന്നത്തെ നിങ്ങളുടെ മീറ്റിംഗുകളിലും ടാസ്ക്കുകളിലും എങ്ങനെ സഹായിക്കാം?',
    ),
    AiLanguageOption(
      code: 'hi-IN',
      englishName: 'Hindi',
      nativeName: 'हिन्दी',
      greeting: 'नमस्ते! आज आपके शेड्यूल या स्मार्टकार्ड में मैं कैसे मदद कर सकता हूँ?',
    ),
    AiLanguageOption(
      code: 'te-IN',
      englishName: 'Telugu',
      nativeName: 'తెలుగు',
      greeting: 'నమస్కారం! ఈరోజు మీ షెడ్యూల్ లేదా SmartCard పనులలో నేను ఎలా సహాయం చేయగలను?',
    ),
    AiLanguageOption(
      code: 'kn-IN',
      englishName: 'Kannada',
      nativeName: 'ಕನ್ನಡ',
      greeting: 'ನಮಸ್ಕಾರ! ಇಂದು ನಿಮ್ಮ ಕೆಲಸಗಳಲ್ಲಿ ನಾನು ಹೇಗೆ ಸಹಾಯ ಮಾಡಲಿ?',
    ),
    AiLanguageOption(
      code: 'bn-IN',
      englishName: 'Bengali',
      nativeName: 'বাংলা',
      greeting: 'নমস্কার! আজ আপনার কাজ বা মিটিং নিয়ে আমি কীভাবে সাহায্য করতে পারি?',
    ),
    AiLanguageOption(
      code: 'mr-IN',
      englishName: 'Marathi',
      nativeName: 'मराठी',
      greeting: 'नमस्कार! आज तुमच्या वेळापत्रकात मी कशी मदत करू शकतो?',
    ),
    AiLanguageOption(
      code: 'gu-IN',
      englishName: 'Gujarati',
      nativeName: 'ગુજરાતી',
      greeting: 'નમસ્તે! આજે તમારા કામ અને મીટિંગ્સમાં હું કેવી રીતે મદદ કરી શકું?',
    ),
    AiLanguageOption(
      code: 'pa-IN',
      englishName: 'Punjabi',
      nativeName: 'ਪੰਜਾਬੀ',
      greeting: 'ਸਤ ਸ੍ਰੀ ਅਕਾਲ! ਅੱਜ ਤੁਹਾਡੇ ਕੰਮਾਂ ਵਿੱਚ ਮੈਂ ਕਿਵੇਂ ਮਦਦ ਕਰ ਸਕਦਾ ਹਾਂ?',
    ),
  ];

  static AiLanguageOption byCode(String code) {
    return defaults.firstWhere(
      (l) => l.code.toLowerCase() == code.toLowerCase(),
      orElse: () => defaults.first,
    );
  }
}
