class AiLanguageOption {
  final String code;
  final String englishName;
  final String nativeName;
  final String shortChip;
  final String greeting;
  final List<String> samplePrompts;

  const AiLanguageOption({
    required this.code,
    required this.englishName,
    required this.nativeName,
    required this.shortChip,
    required this.greeting,
    required this.samplePrompts,
  });

  factory AiLanguageOption.fromJson(Map<String, dynamic> json) {
    final code = (json['code'] ?? 'en-IN').toString();
    final fallback = byCode(code);
    final rawPrompts = json['sample_prompts'];
    final parsedPrompts = rawPrompts is List
        ? rawPrompts.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList()
        : <String>[];

    return AiLanguageOption(
      code: code,
      englishName: (json['english_name'] ?? fallback.englishName).toString(),
      nativeName: (json['native_name'] ?? fallback.nativeName).toString(),
      shortChip: (json['short_chip'] ?? fallback.shortChip).toString(),
      greeting: (json['greeting'] ?? fallback.greeting).toString(),
      samplePrompts: parsedPrompts.isNotEmpty ? parsedPrompts : fallback.samplePrompts,
    );
  }

  static const List<AiLanguageOption> defaults = [
    AiLanguageOption(
      code: 'en-IN',
      englishName: 'English (India)',
      nativeName: 'English',
      shortChip: 'EN',
      greeting: "Hello! I'm Bheem, your SmartCard AI assistant. How can I help with your schedule, contacts, or SmartCard?",
      samplePrompts: [
        'Schedule a client meeting tomorrow at 10 AM for 30 minutes',
        'Add flexible todo: review Q3 budget this afternoon',
        'Give me my daily briefing',
      ],
    ),
    AiLanguageOption(
      code: 'ta-IN',
      englishName: 'Tamil',
      nativeName: 'தமிழ்',
      shortChip: 'தமிழ்',
      greeting: 'வணக்கம்! நான் பீம் (Bheem), உங்கள் SmartCard AI உதவியாளர். இன்று உங்கள் சந்திப்புகள், பணிகள் அல்லது SmartCard-க்கு எப்படி உதவலாம்?',
      samplePrompts: [
        'நாளை காலை 10 மணிக்கு கிளையன்ட் மீட்டிங் செட் பண்ணு',
        'இன்று மாலை ஜான்-க்கு கால் பண்ண நினைவூட்டு',
        'இன்றைய அட்டவணை சுருக்கம் சொல்',
      ],
    ),
    AiLanguageOption(
      code: 'ml-IN',
      englishName: 'Malayalam',
      nativeName: 'മലയാളം',
      shortChip: 'മലയാളം',
      greeting: 'നമസ്കാരം! ഞാൻ ഭീം (Bheem), നിങ്ങളുടെ SmartCard AI അസിസ്റ്റന്റ്. ഇന്നത്തെ മീറ്റിംഗുകളിലും ടാസ്ക്കുകളിലും എങ്ങനെ സഹായിക്കാം?',
      samplePrompts: [
        'നാളെ രാവിലെ 10 മണിക്ക് ക്ലയന്റ് മീറ്റിംഗ് ഷെഡ്യൂൾ ചെയ്യൂ',
        'ടാസ്ക് ചേർക്കൂ: ബിൽ അടയ്ക്കണം',
        'ഇന്നത്തെ ബ്രീഫിംഗ് വായിക്കൂ',
      ],
    ),
    AiLanguageOption(
      code: 'hi-IN',
      englishName: 'Hindi',
      nativeName: 'हिन्दी',
      shortChip: 'हिन्दी',
      greeting: 'नमस्ते! मैं भीम (Bheem), आपका SmartCard AI सहायक हूँ। आज आपके शेड्यूल, कॉन्टैक्ट्स या स्मार्टकार्ड में कैसे मदद करूँ?',
      samplePrompts: [
        'आज शाम 4 बजे क्लाइंट मीटिंग शेड्यूल करो',
        'टू-डू जोड़ो: बिजली का बिल भरना है',
        'मेरा आज का डेली ब्रीफिंग सुनाओ',
      ],
    ),
    AiLanguageOption(
      code: 'te-IN',
      englishName: 'Telugu',
      nativeName: 'తెలుగు',
      shortChip: 'తెలుగు',
      greeting: 'నమస్కారం! నేను భీమ్ (Bheem), మీ SmartCard AI అసిస్టెంట్. ఈరోజు మీ షెడ్యూల్ లేదా SmartCard పనులలో ఎలా సహాయం చేయగలను?',
      samplePrompts: [
        'రేపు ఉదయం 11 గంటలకు ప్రాజెక్ట్ మీటింగ్ పెట్టు',
        'టాస్క్ జోడించు: క్లయింట్‌కు కాల్ చేయాలి',
        'నా రోజువారీ బ్రీఫింగ్ చెప్పు',
      ],
    ),
    AiLanguageOption(
      code: 'kn-IN',
      englishName: 'Kannada',
      nativeName: 'ಕನ್ನಡ',
      shortChip: 'ಕನ್ನಡ',
      greeting: 'ನಮಸ್ಕಾರ! ನಾನು ಭೀಮ್ (Bheem), ನಿಮ್ಮ SmartCard AI ಸಹಾಯಕ. ಇಂದು ನಿಮ್ಮ ಕೆಲಸಗಳು ಮತ್ತು ಮೀಟಿಂಗ್‌ಗಳಲ್ಲಿ ಹೇಗೆ ಸಹಾಯ ಮಾಡಲಿ?',
      samplePrompts: [
        'ಇಂದು ಮಧ್ಯಾಹ್ನ 3 ಗಂಟೆಗೆ ಟೀಮ್ ಮೀಟಿಂಗ್ ಸೇರಿಸು',
        'ಕೆಲಸ ಸೇರಿಸು: ರಿಪೋರ್ಟ್ ಪರಿಶೀಲಿಸಬೇಕು',
        'ನನ್ನ ಇಂದಿನ ವೇಳಾಪಟ್ಟಿ ಹೇಳು',
      ],
    ),
    AiLanguageOption(
      code: 'bn-IN',
      englishName: 'Bengali',
      nativeName: 'বাংলা',
      shortChip: 'বাংলা',
      greeting: 'নমস্কার! আমি ভীম (Bheem), আপনার SmartCard AI সহকারী। আজ আপনার কাজ বা মিটিং নিয়ে কীভাবে সাহায্য করতে পারি?',
      samplePrompts: [
        'আজ বিকেল ৪টায় ক্লায়েন্ট কল সেট করো',
        'কাজ যোগ করো: রিপোর্ট পাঠাতে হবে',
        'আমার আজকের ব্রিফিং শোনাও',
      ],
    ),
    AiLanguageOption(
      code: 'mr-IN',
      englishName: 'Marathi',
      nativeName: 'मराठी',
      shortChip: 'मराठी',
      greeting: 'नमस्कार! मी भीम (Bheem), तुमचा SmartCard AI सहाय्यक. आज तुमच्या वेळापत्रकात आणि कामांमध्ये कशी मदत करू शकतो?',
      samplePrompts: [
        'आज दुपारी ३ वाजता टीम मीटिंग ठरवा',
        'काम जोडा: प्रेझेंटेशन पूर्ण करायचे आहे',
        'माझे आजचे ब्रीफिंग सांगा',
      ],
    ),
    AiLanguageOption(
      code: 'gu-IN',
      englishName: 'Gujarati',
      nativeName: 'ગુજરાતી',
      shortChip: 'ગુજરાતી',
      greeting: 'નમસ્તે! હું ભીમ (Bheem), તમારો SmartCard AI સહાયક. આજે તમારા કામ અને મીટિંગ્સમાં કેવી રીતે મદદ કરી શકું?',
      samplePrompts: [
        'આજે સાંજે 5 વાગ્યે મીટિંગ સેટ કરો',
        'કામ ઉમેરો: ઇન્વોઇસ મોકલવાનું છે',
        'મારું આજનું બ્રીફિંગ સંભળાવો',
      ],
    ),
    AiLanguageOption(
      code: 'pa-IN',
      englishName: 'Punjabi',
      nativeName: 'ਪੰਜਾਬੀ',
      shortChip: 'ਪੰਜਾਬੀ',
      greeting: 'ਸਤ ਸ੍ਰੀ ਅਕਾਲ! ਮੈਂ ਭੀਮ (Bheem), ਤੁਹਾਡਾ SmartCard AI ਸਹਾਇਕ। ਅੱਜ ਤੁਹਾਡੇ ਕੰਮਾਂ ਅਤੇ ਮੀਟਿੰਗਾਂ ਵਿੱਚ ਕਿਵੇਂ ਮદਦ ਕਰ ਸਕਦਾ ਹਾਂ?',
      samplePrompts: [
        'ਅੱਜ ਸ਼ਾਮ 4 ਵਜੇ ਮੀਟਿੰਗ ਸੈੱਟ ਕਰੋ',
        'ਕੰਮ ਜੋੜੋ: ਰਿਪੋਰਟ ਭੇਜਣੀ ਹੈ',
        'ਮੇਰੀ ਅੱਜ ਦੀ ਬ੍ਰੀਫਿੰਗ ਸੁਣਾਓ',
      ],
    ),
  ];

  static AiLanguageOption byCode(String code) {
    return defaults.firstWhere(
      (l) => l.code.toLowerCase() == code.toLowerCase(),
      orElse: () => defaults.first,
    );
  }
}
